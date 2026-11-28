import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/lyrics.dart';
import '../models/song.dart';
import 'lyrics_match.dart';
import 'lyrics_parser.dart';

/// Lyrics provider using LyricsPlus (via BiniLyrics) + LRCLIB fallback.
class LyricsClient {
  LyricsClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final http.Client _http;

  static const List<String> _lyricsPlursMirrors = <String>[
    'https://lyricsplus.prjktla.my.id',
    'https://lyricsplus.binimum.org',
    'https://lyricsplus.prjktla.workers.dev',
  ];

  static const String _lrcLibHost = 'https://lrclib.net';
  static const Duration _timeout = Duration(seconds: 15);

  /// Fetches lyrics for a song, trying LyricsPlus first, then LRCLIB.
  /// Returns null if no lyrics found.
  Future<Lyrics?> fetch(Song song, {String? customHost}) async {
    final String host = customHost ?? _lyricsPlursMirrors.first;

    // Try LyricsPlus
    Lyrics? result = await _fetchLyricsPlus(song, host);
    if (result != null) return result;

    // Fallback to LRCLIB
    result = await _fetchLrcLib(song);
    return result;
  }

  Future<Lyrics?> _fetchLyricsPlus(Song song, String host) async {
    try {
      // Search for the song
      final Uri searchUri = Uri.parse('$host/v1/songlist/search')
          .replace(queryParameters: {'q': '${song.title} ${song.artist}'});

      final http.Response searchResp = await _http
          .get(searchUri, headers: _headers())
          .timeout(_timeout);

      if (searchResp.statusCode != 200) return null;

      final dynamic json = _parseJson(searchResp.body);
      if (json is! Map || json['results'] is! List) return null;

      final List<dynamic> results = json['results'] as List<dynamic>;
      if (results.isEmpty) return null;

      // Pick best match
      int bestScore = 0;
      Map<String, dynamic>? bestMatch;

      for (final dynamic item in results) {
        if (item is! Map) continue;
        final int durationMs = (item['durationMs'] as num?)?.toInt() ?? 0;
        final String title = item['title']?.toString() ?? '';
        final String artist = item['artist']?.toString() ?? '';

        final int score = LyricsMatch.scoreCandidate(
          targetTitle: song.title,
          targetArtist: song.artist,
          targetDuration: song.duration,
          candidateTitle: title,
          candidateArtist: artist,
          candidateDurationMs: durationMs,
        );

        if (score > bestScore && score > 50) {
          bestScore = score;
          bestMatch = item as Map<String, dynamic>;
        }
      }

      if (bestMatch == null) return null;

      final String matchTitle = bestMatch['title']?.toString() ?? song.title;
      final String matchArtist = bestMatch['artist']?.toString() ?? song.artist;
      final String matchAlbum = bestMatch['album']?.toString() ?? '';
      final int matchDurationMs =
          (bestMatch['durationMs'] as num?)?.toInt() ?? song.duration.inMilliseconds;

      // Fetch lyrics
      final Uri lyricsUri = Uri.parse('$host/v1/lyrics/get').replace(
        queryParameters: <String, String>{
          'title': matchTitle,
          'artist': matchArtist,
          'album': matchAlbum,
          'duration': '${matchDurationMs ~/ 1000}',
        },
      );

      final http.Response lyricsResp = await _http
          .get(lyricsUri, headers: _headers())
          .timeout(_timeout);

      if (lyricsResp.statusCode != 200) return null;

      final dynamic lyricsJson = _parseJson(lyricsResp.body);
      if (lyricsJson is! Map) return null;

      return LyricsParser.fromLyricsPlus(
        lyricsJson as Map<String, Object?>,
        fallbackTitle: song.title,
        fallbackArtist: song.artist,
      );
    } catch (_) {
      return null;
    }
  }

  Future<Lyrics?> _fetchLrcLib(Song song) async {
    try {
      final Uri uri = Uri.parse('$_lrcLibHost/api/get').replace(
        queryParameters: <String, String>{
          'track_name': song.title,
          'artist_name': song.artist,
          'duration': '${song.duration.inMilliseconds ~/ 1000}',
        },
      );

      final http.Response resp = await _http
          .get(uri, headers: _headers())
          .timeout(_timeout);

      if (resp.statusCode != 200) return null;

      final dynamic json = _parseJson(resp.body);
      if (json is! Map) return null;

      final String lrc = json['syncedLyrics']?.toString() ?? '';
      if (lrc.isEmpty) return null;

      return LyricsParser.fromLrc(
        lrc,
        title: song.title,
        artist: song.artist,
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, String> _headers() => <String, String>{
        'User-Agent':
            'Harmonia/0.4 (+https://github.com/arthurlucky/harmonia)',
      };

  static dynamic _parseJson(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }
}
