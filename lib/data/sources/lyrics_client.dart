import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/lyrics.dart';
import 'lyrics_parser.dart';

/// Fetches synced lyrics from LyricsPlus (via BiniLyrics) or LRCLIB fallback.
///
/// LyricsPlus requires exact title/artist/duration matching. LRCLIB is more
/// forgiving but typically less precise.
class LyricsClient {
  LyricsClient({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final http.Client _http;

  static const List<String> _lyricsPlustMirrors = <String>[
    'https://lyricsplus.prjktla.my.id',
  ];

  static const String _lrcLibHost = 'https://lrclib.net';

  static const String _userAgent =
      'Harmonia/0.4.0 (https://github.com/arthurlucky/harmonia)';

  /// Fetches lyrics for a track. Returns null if no lyrics found.
  ///
  /// Tries LyricsPlus first (high-precision syllable-level sync), then LRCLIB
  /// (lower-precision line-level). Both are optional fallbacks.
  Future<Lyrics?> fetch(
    String title,
    String artist, {
    String? album,
    Duration? duration,
    String? customHost,
  }) async {
    final String query = '$title $artist'.trim();
    if (query.isEmpty) return null;

    final String? lp = await _lyricsPlus(
      title,
      artist,
      album: album,
      duration: duration,
      host: customHost,
    );
    if (lp != null) {
      final Object? decoded = jsonDecode(lp);
      if (decoded is Map<String, Object?>) {
        return LyricsParser.fromLyricsPlus(
          decoded,
          fallbackTitle: title,
          fallbackArtist: artist,
        );
      }
    }

    return _lrcLib(title, artist, album: album, duration: duration);
  }

  Future<String?> _lyricsPlus(
    String title,
    String artist, {
    String? album,
    Duration? duration,
    String? host,
  }) async {
    final List<String> hosts = host != null
        ? <String>[host, ..._lyricsPlustMirrors]
        : _lyricsPlustMirrors;

    for (final String base in hosts) {
      try {
        final Uri uri = Uri.parse('$base/v1/lyrics/get').replace(
          queryParameters: <String, String>{
            'title': title,
            'artist': artist,
            if (album?.isNotEmpty ?? false) 'album': album!,
            if (duration != null)
              'duration': (duration.inSeconds).toString(),
          },
        );

        final http.Response response = await _http
            .get(uri, headers: <String, String>{'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 12));

        if (response.statusCode == 200) {
          return response.body;
        }
      } on Object {
        continue;
      }
    }

    return null;
  }

  Future<Lyrics?> _lrcLib(
    String title,
    String artist, {
    String? album,
    Duration? duration,
  }) async {
    try {
      final Uri uri = Uri.parse('$_lrcLibHost/api/get').replace(
        queryParameters: <String, String>{
          'track_name': title,
          'artist_name': artist,
          if (album?.isNotEmpty ?? false) 'album_name': album!,
          if (duration != null)
            'duration': (duration.inSeconds).toString(),
        },
      );

      final http.Response response = await _http
          .get(uri, headers: <String, String>{'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final Object? decoded = jsonDecode(response.body);
        if (decoded is Map<String, Object?>) {
          final Object? lrc = decoded['syncedLyrics'];
          if (lrc is String && lrc.isNotEmpty) {
            return LyricsParser.fromLrc(
              lrc,
              title: title,
              artist: artist,
            );
          }
        }
      }
    } on Object {
      return null;
    }

    return null;
  }

  void close() => _http.close();
}
