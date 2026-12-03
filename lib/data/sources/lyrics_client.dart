import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_settings.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import 'lyrics_match.dart';
import 'lyrics_parser.dart';

/// One result of a manual lyrics search.
class LyricsCandidate {
  const LyricsCandidate({
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.lyrics,
  });

  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final Lyrics lyrics;
}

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
  Future<Lyrics?> fetch(
    Song song, {
    String? customHost,
    LyricsSourcePref source = LyricsSourcePref.auto,
  }) async {
    final String host = customHost ?? _lyricsPlursMirrors.first;

    if (source != LyricsSourcePref.lrcLib) {
      final Lyrics? result = await _fetchLyricsPlus(song, host);
      if (result != null || source == LyricsSourcePref.lyricsPlus) {
        return result;
      }
    }
    return _fetchLrcLib(song);
  }

  /// Searches LRCLIB by free text, for the "Cari" action when automatic
  /// matching picked the wrong song or found nothing.
  Future<List<LyricsCandidate>> search(String title, String artist) async {
    try {
      final Map<String, String> query = <String, String>{
        'track_name': title,
        if (artist.trim().isNotEmpty) 'artist_name': artist,
      };
      final Uri uri = Uri.parse('$_lrcLibHost/api/search')
          .replace(queryParameters: query);
      final http.Response resp = await _http
          .get(uri, headers: _headers())
          .timeout(_timeout);
      if (resp.statusCode != 200) return const <LyricsCandidate>[];
      final dynamic json = _parseJson(resp.body);
      if (json is! List) return const <LyricsCandidate>[];

      final List<LyricsCandidate> out = <LyricsCandidate>[];
      for (final dynamic item in json) {
        if (item is! Map) continue;
        final String name = item['trackName']?.toString() ?? '';
        final String by = item['artistName']?.toString() ?? '';
        final Lyrics? lyrics = _lyricsFromLrcLib(item, name, by);
        if (lyrics == null) continue;
        out.add(
          LyricsCandidate(
            title: name,
            artist: by,
            album: item['albumName']?.toString() ?? '',
            duration: Duration(
              seconds: ((item['duration'] as num?) ?? 0).round(),
            ),
            lyrics: lyrics,
          ),
        );
        if (out.length >= 12) break;
      }
      return out;
    } catch (_) {
      return const <LyricsCandidate>[];
    }
  }

  /// Synced lyrics when LRCLIB has them, otherwise its plain text.
  static Lyrics? _lyricsFromLrcLib(Map<dynamic, dynamic> json, String title, String artist) {
    final String synced = json['syncedLyrics']?.toString() ?? '';
    if (synced.isNotEmpty) {
      return LyricsParser.fromLrc(synced, title: title, artist: artist);
    }
    final String plain = json['plainLyrics']?.toString() ?? '';
    if (plain.isNotEmpty) {
      return LyricsParser.fromPlain(plain, title: title, artist: artist);
    }
    return null;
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

      return _lyricsFromLrcLib(json, song.title, song.artist);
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
