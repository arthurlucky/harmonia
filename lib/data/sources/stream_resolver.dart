import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

import '../models/audio_quality.dart';

/// Raised when no playable audio URL can be produced for a track.
class StreamUnavailable implements Exception {
  const StreamUnavailable(
    this.message, {
    this.retryable = true,
    this.details,
  });

  /// A short, user-facing explanation.
  final String message;

  /// Whether trying again later has a realistic chance of succeeding.
  final bool retryable;

  /// Technical details for logs; never shown to the user.
  final String? details;

  @override
  String toString() => details == null ? message : '$message ($details)';
}

/// A playable audio URL plus the metadata the player needs.
class ResolvedStream {
  const ResolvedStream({
    required this.uri,
    required this.expiresAt,
    required this.throttled,
    required this.source,
    this.headers = const <String, String>{},
    this.mimeType,
    this.itag,
  });

  /// The URL handed to `just_audio`.
  final Uri uri;

  /// When YouTube's signature on [uri] expires.
  final DateTime expiresAt;

  /// Whether YouTube is likely to throttle this URL (`ratebypass` missing).
  final bool throttled;

  /// Which extractor produced the URL, for diagnostics.
  final String source;

  /// Headers the URL was minted for. YouTube rejects or throttles requests
  /// whose `User-Agent` does not match the client that produced the URL.
  final Map<String, String> headers;

  /// Container MIME type, e.g. `audio/mp4` or `audio/webm`.
  final String? mimeType;

  /// YouTube itag of the selected rendition, when known.
  final int? itag;

  /// True while the URL still has comfortable headroom before it expires.
  bool get isFresh =>
      expiresAt.isAfter(DateTime.now().add(const Duration(minutes: 2)));
}

/// Resolves a YouTube video id into a playable audio URL.
///
/// The primary backend is NewPipe Extractor, running inside the Android host
/// through a method channel. NewPipe performs the signature and `n`-parameter
/// deciphering that raw InnerTube requests cannot do without a JavaScript
/// runtime, and it reports which client minted the URL so the player can send
/// the matching `User-Agent`. That combination is what keeps playback from
/// stalling or returning 403 after the first megabyte.
///
/// Two Dart-only backends remain as safety nets for devices where the native
/// extractor is unavailable (for example widget tests or a future non-Android
/// build):
///
/// 1. `youtube_explode_dart` with the music-friendly InnerTube clients
///    (`ANDROID_MUSIC`, `ANDROID_VR`, `IOS`).
/// 2. A hand-rolled SDK-less `ANDROID` `player` request.
///
/// Successful URLs are cached until shortly before they expire, and the next
/// track in the queue can be prefetched in the background.
class StreamResolver {
  StreamResolver({http.Client? httpClient, yt.YoutubeExplode? youtube})
    : _http = httpClient ?? http.Client(),
      _youtube = youtube ?? yt.YoutubeExplode();

  final http.Client _http;
  final yt.YoutubeExplode _youtube;
  final Map<String, ResolvedStream> _cache = <String, ResolvedStream>{};

  static const MethodChannel _native = MethodChannel(
    'com.arthurlucky.harmonia/streams',
  );

  static const Duration _attemptTimeout = Duration(seconds: 20);
  static const Duration _nativeTimeout = Duration(seconds: 40);
  static const int _cacheLimit = 96;

  static const String _playerEndpoint =
      'https://www.youtube.com/youtubei/v1/player?prettyPrint=false';
  static const String _clientVersion = '20.10.38';
  static const String _userAgent =
      'com.google.android.youtube/$_clientVersion (Linux; U; Android 11) gzip';

  static final List<_ExplodeAttempt> _explodeAttempts = <_ExplodeAttempt>[
    const _ExplodeAttempt(
      'ANDROID_MUSIC',
      <yt.YoutubeApiClient>[yt.YoutubeApiClient.androidMusic],
      <String, String>{
        'User-Agent':
            'com.google.android.apps.youtube.music/7.16.53 (Linux; U; Android 11) gzip',
      },
    ),
    const _ExplodeAttempt(
      'ANDROID_VR',
      <yt.YoutubeApiClient>[yt.YoutubeApiClient.androidVr],
      <String, String>{
        'User-Agent':
            'com.google.android.apps.youtube.vr.oculus/1.56.21 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
      },
    ),
    _ExplodeAttempt(
      'IOS',
      <yt.YoutubeApiClient>[yt.YoutubeApiClient.ios],
      const <String, String>{
        'User-Agent':
            'com.google.ios.youtube/19.29.1 (iPhone16,2; U; CPU iOS 17_5_1 like Mac OS X;)',
      },
    ),
  ];

  /// Resolves [videoId] into a playable URL, retrying transient failures once.
  Future<Uri> resolve(String videoId) async =>
      (await resolveStream(videoId)).uri;

  /// Like [resolve], but keeps the extra metadata.
  Future<ResolvedStream> resolveStream(
    String videoId, {
    bool bypassCache = false,
    bool skipNative = false,
    AudioQuality quality = AudioQuality.auto,
  }) async {
    final QualityTier tier = tierFor(quality, metered: await _isMetered());
    final String key = _key(videoId, tier);
    if (!bypassCache) {
      final ResolvedStream? cached = _cache[key];
      if (cached != null && cached.isFresh) return cached;
    }

    StreamUnavailable? lastError;
    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        final ResolvedStream stream = await _resolveOnce(
          videoId,
          tier,
          skipNative: skipNative,
        );
        _remember(key, stream);
        return stream;
      } on StreamUnavailable catch (error) {
        lastError = error;
        if (!error.retryable) break;
      } on Object catch (error) {
        lastError = StreamUnavailable(_describe(error));
      }
      if (attempt == 1) {
        await Future<void>.delayed(const Duration(milliseconds: 450));
      }
    }
    throw lastError ?? const StreamUnavailable('Gagal memuat audio.');
  }

  /// Warms the cache for a track without blocking playback.
  Future<void> prefetch(
    String videoId, {
    AudioQuality quality = AudioQuality.auto,
  }) async {
    try {
      // resolveStream() returns straight from the cache when it is fresh.
      await resolveStream(videoId, quality: quality);
    } on Object {
      // Prefetch is best-effort; failures are retried on real playback.
    }
  }

  /// Drops cached stream metadata for a single [videoId].
  Future<void> invalidate(String videoId) async {
    _cache.removeWhere((String key, ResolvedStream _) => key.startsWith('$videoId|'));
    try {
      await _native.invokeMethod<void>('invalidate', <String, Object?>{
        'videoId': videoId,
      });
    } on Object {
      // The native host is optional (tests / other platforms).
    }
  }

  /// Drops every cached URL, e.g. after a network change.
  Future<void> clearCache() async {
    _cache.clear();
    try {
      await _native.invokeMethod<void>('clearCache');
    } on Object {
      // The native host is optional (tests / other platforms).
    }
  }

  void close() {
    _http.close();
    _youtube.close();
  }

  // ------------------------------------------------------------- extraction

  static String _key(String videoId, QualityTier tier) =>
      '$videoId|${tier.name}';

  /// Whether the active network is metered (mobile data). Defaults to false
  /// when the native host is unavailable.
  Future<bool> _isMetered() async {
    try {
      return await _native.invokeMethod<bool>('isMetered') ?? false;
    } on Object {
      return false;
    }
  }

  Future<ResolvedStream> _resolveOnce(
    String videoId,
    QualityTier tier, {
    bool skipNative = false,
  }) async {
    final List<String> problems = <String>[];

    if (!skipNative) {
      try {
        final ResolvedStream? native = await _viaNative(videoId, tier);
        if (native != null) return native;
        problems.add('newpipe: tidak ada audio');
      } on MissingPluginException {
        // Not running on the Android host (tests, other platforms).
      } on PlatformException catch (error) {
        final String detail = error.details == null
            ? ''
            : ' [${error.details}]';
        problems.add('newpipe: ${error.message ?? error.code}$detail');
      } on Object catch (error) {
        problems.add('newpipe: ${_short(error)}');
      }
    }

    for (final _ExplodeAttempt attempt in _explodeAttempts) {
      try {
        final ResolvedStream? stream = await _viaExplode(
          videoId,
          attempt,
          tier,
        );
        if (stream != null) return stream;
        problems.add('${attempt.label}: tidak ada audio');
      } on Object catch (error) {
        problems.add('${attempt.label}: ${_short(error)}');
      }
    }

    try {
      return await _viaInnerTube(videoId, tier);
    } on StreamUnavailable catch (error) {
      problems.add('player: ${error.message}');
    } on Object catch (error) {
      problems.add('player: ${_short(error)}');
    }

    throw StreamUnavailable(
      'Lagu ini tidak bisa diputar saat ini. Coba lagi atau pilih lagu lain.',
      details: problems.join(' | '),
    );
  }

  Future<ResolvedStream?> _viaNative(String videoId, QualityTier tier) async {
    final Map<Object?, Object?>? raw = await _native
        .invokeMapMethod<Object?, Object?>('resolveAudio', <String, Object?>{
          'videoId': videoId,
          'quality': tier.name,
        })
        .timeout(_nativeTimeout);

    if (raw == null) return null;
    final String? url = raw['url'] as String?;
    if (url == null || url.isEmpty) return null;

    final Map<String, String> headers = <String, String>{};
    final Object? rawHeaders = raw['headers'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((Object? key, Object? value) {
        if (key is String && value is String) headers[key] = value;
      });
    }

    final int? expiresAtMs = (raw['expiresAt'] as num?)?.toInt();
    final Uri uri = Uri.parse(url);
    return ResolvedStream(
      uri: uri,
      expiresAt: expiresAtMs == null
          ? DateTime.now().add(const Duration(minutes: 30))
          : DateTime.fromMillisecondsSinceEpoch(expiresAtMs),
      // NewPipe deciphers the n-parameter, so its URLs are not throttled even
      // when the ratebypass marker is absent.
      throttled: false,
      source: raw['source'] as String? ?? 'newpipe',
      headers: headers,
      mimeType: raw['mimeType'] as String?,
      itag: (raw['itag'] as num?)?.toInt(),
    );
  }

  Future<ResolvedStream?> _viaExplode(
    String videoId,
    _ExplodeAttempt attempt,
    QualityTier tier,
  ) async {
    final yt.StreamManifest manifest = await _youtube.videos.streamsClient
        .getManifest(
          videoId,
          ytClients: attempt.clients,
          requireWatchPage: false,
        )
        .timeout(_attemptTimeout);

    final List<yt.AudioStreamInfo> audio = manifest.audio.toList();
    if (audio.isEmpty) return null;

    // Prefer unthrottled, audio-only streams; then pick the bitrate that
    // matches the requested quality tier among those.
    int rank(yt.AudioStreamInfo s) =>
        _throttleRank(s) * 2 + _audioOnlyRank(s);
    final int bestRank = audio.map(rank).reduce((int a, int b) => a < b ? a : b);
    final List<yt.AudioStreamInfo> pool = audio
        .where((yt.AudioStreamInfo s) => rank(s) == bestRank)
        .toList();
    final yt.AudioStreamInfo best =
        pickByTier<yt.AudioStreamInfo>(
          pool,
          (yt.AudioStreamInfo s) => s.bitrate.bitsPerSecond ~/ 1000,
          tier,
        ) ??
        pool.first;
    return ResolvedStream(
      uri: best.url,
      expiresAt: _expiryFrom(best.url),
      throttled: best.isThrottled,
      source: 'explode:${attempt.label}',
      headers: attempt.headers,
    );
  }

  static int _throttleRank(yt.AudioStreamInfo stream) =>
      stream.isThrottled ? 1 : 0;

  static int _audioOnlyRank(yt.AudioStreamInfo stream) =>
      stream is yt.AudioOnlyStreamInfo ? 0 : 1;

  Future<ResolvedStream> _viaInnerTube(String videoId, QualityTier tier) async {
    final Map<String, Object?> body = <String, Object?>{
      'context': <String, Object?>{
        'client': <String, Object?>{
          'clientName': 'ANDROID',
          'clientVersion': _clientVersion,
          'userAgent': _userAgent,
          'hl': 'en',
          'timeZone': 'UTC',
          'utcOffsetMinutes': 0,
          'osName': 'Android',
          'osVersion': '11',
        },
      },
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
    };

    final http.Response response = await _http
        .post(
          Uri.parse(_playerEndpoint),
          headers: <String, String>{
            'Content-Type': 'application/json',
            'User-Agent': _userAgent,
            'X-YouTube-Client-Name': '3',
            'X-YouTube-Client-Version': _clientVersion,
          },
          body: jsonEncode(body),
        )
        .timeout(_attemptTimeout);

    if (response.statusCode != 200) {
      throw StreamUnavailable(
        'YouTube menolak permintaan audio.',
        details: 'HTTP ${response.statusCode}',
      );
    }

    final Object? decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) {
      throw const StreamUnavailable('Respons audio tidak dikenali.');
    }
    final Map<String, Object?> json = decoded.cast<String, Object?>();

    final Object? status = (json['playabilityStatus'] as Map?)?['status'];
    if (status != 'OK') {
      final String reason =
          ((json['playabilityStatus'] as Map?)?['reason'] as String?) ??
          'Lagu ini tidak bisa diputar.';
      throw StreamUnavailable(reason, retryable: false);
    }

    final Object? rawStreaming = json['streamingData'];
    final Map<String, Object?>? streaming = rawStreaming is Map
        ? rawStreaming.cast<String, Object?>()
        : null;
    if (streaming == null) {
      throw const StreamUnavailable('Tidak ada data streaming untuk lagu ini.');
    }

    final List<Map<String, Object?>> candidates = <Map<String, Object?>>[
      ..._formats(streaming['adaptiveFormats']),
      ..._formats(streaming['formats']),
    ];

    final List<Map<String, Object?>> audio = candidates
        .where((Map<String, Object?> format) {
          final String mime = format['mimeType'] as String? ?? '';
          return mime.startsWith('audio/') && format['url'] != null;
        })
        .toList();

    if (audio.isEmpty) {
      throw const StreamUnavailable(
        'YouTube tidak mengirim sumber audio untuk lagu ini.',
      );
    }

    final Map<String, Object?> best =
        pickByTier<Map<String, Object?>>(
          audio,
          (Map<String, Object?> format) =>
              (((format['bitrate'] as num?) ?? 0) / 1000).round(),
          tier,
        ) ??
        audio.first;
    final Uri uri = Uri.parse(best['url']! as String);
    return ResolvedStream(
      uri: uri,
      expiresAt: _expiryFrom(uri),
      throttled: uri.queryParameters['ratebypass'] != 'yes',
      source: 'player:ANDROID',
      headers: const <String, String>{'User-Agent': _userAgent},
      mimeType: best['mimeType'] as String?,
      itag: (best['itag'] as num?)?.toInt(),
    );
  }

  // ---------------------------------------------------------------- helpers

  static List<Map<String, Object?>> _formats(Object? node) {
    if (node is! List) return const <Map<String, Object?>>[];
    return node.whereType<Map>().map((Map map) {
      return map.cast<String, Object?>();
    }).toList();
  }

  static DateTime _expiryFrom(Uri uri) {
    final String? expire = uri.queryParameters['expire'];
    final int? seconds = expire == null ? null : int.tryParse(expire);
    if (seconds == null || seconds <= 0) {
      return DateTime.now().add(const Duration(minutes: 30));
    }
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }

  void _remember(String videoId, ResolvedStream stream) {
    _cache[videoId] = stream;
    if (_cache.length <= _cacheLimit) return;
    _cache.remove(_cache.keys.first);
  }

  static String _describe(Object error) {
    if (error is StreamUnavailable) return error.message;
    if (error is TimeoutException) return 'Waktu permintaan habis.';
    return 'Gagal menghubungi YouTube.';
  }

  static String _short(Object error) {
    final String text = error.toString().replaceAll('\n', ' ');
    return text.length <= 110 ? text : '${text.substring(0, 107)}...';
  }
}

class _ExplodeAttempt {
  const _ExplodeAttempt(this.label, this.clients, this.headers);

  final String label;
  final List<yt.YoutubeApiClient> clients;
  final Map<String, String> headers;
}
