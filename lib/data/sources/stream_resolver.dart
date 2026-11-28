import 'dart:convert';

import 'package:http/http.dart' as http;

/// Resolves a YouTube video id into a playable audio URL.
///
/// The web (InnerTube) player for music returns `UNPLAYABLE` for anonymous
/// sessions, but the Android client without an `androidSdkVersion` still hands
/// out plain progressive URLs — no signature deciphering and no JS runtime.
/// We verified this against `music.youtube.com` tracks; see the M3 notes.
class StreamResolver {
  StreamResolver({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final http.Client _http;
  final Map<String, _ResolvedStream> _cache = <String, _ResolvedStream>{};

  static const String _endpoint =
      'https://www.youtube.com/youtubei/v1/player?prettyPrint=false';
  static const String _clientVersion = '20.10.38';
  static const String _userAgent =
      'com.google.android.youtube/$_clientVersion '
      '(Linux; U; Android 11) gzip';

  Future<Uri> resolve(String videoId) async {
    final _ResolvedStream? cached = _cache[videoId];
    if (cached != null &&
        cached.expiresAt.isAfter(
          DateTime.now().add(const Duration(minutes: 3)),
        )) {
      return cached.uri;
    }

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

    final http.Response response = await _http.post(
      Uri.parse(_endpoint),
      headers: <String, String>{
        'Content-Type': 'application/json',
        'User-Agent': _userAgent,
        'X-YouTube-Client-Name': '3',
        'X-YouTube-Client-Version': _clientVersion,
      },
      body: jsonEncode(body),
    );

    if (response.statusCode != 200) {
      throw StreamUnavailable(
        'YouTube menolak permintaan audio (HTTP ${response.statusCode}).',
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
      throw StreamUnavailable(reason);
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

    audio.sort(
      (Map<String, Object?> a, Map<String, Object?> b) =>
          ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0),
    );

    final Uri uri = Uri.parse(audio.first['url']! as String);
    final String? expire = uri.queryParameters['expire'];
    final DateTime expiresAt = expire == null
        ? DateTime.now().add(const Duration(minutes: 30))
        : DateTime.fromMillisecondsSinceEpoch(
            (int.tryParse(expire) ?? 0) * 1000,
          );

    _cache[videoId] = _ResolvedStream(uri: uri, expiresAt: expiresAt);
    if (_cache.length > 64) {
      _cache.remove(_cache.keys.first);
    }
    return uri;
  }

  List<Map<String, Object?>> _formats(Object? node) {
    if (node is! List) return const <Map<String, Object?>>[];
    return node.whereType<Map>().map((Map map) {
      return map.cast<String, Object?>();
    }).toList();
  }

  void close() => _http.close();
}

class _ResolvedStream {
  const _ResolvedStream({required this.uri, required this.expiresAt});

  final Uri uri;
  final DateTime expiresAt;
}

class StreamUnavailable implements Exception {
  const StreamUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}
