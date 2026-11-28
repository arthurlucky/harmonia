import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/local_store.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import '../repositories/settings_repository.dart';
import '../sources/lyrics_client.dart';

/// Manages lyrics fetching, parsing, and disk caching.
class LyricsRepository {
  LyricsRepository({
    required this.client,
    required this.store,
  });

  final LyricsClient client;
  final LocalStore store;

  static const Duration _cacheTtl = Duration(days: 7);
  static const String _cachePrefix = 'lyrics:';

  /// Fetches lyrics for a song, checking cache first.
  Future<Lyrics?> fetchLyrics(Song song, {String? lyricsHost}) async {
    final String cacheKey = _cachePrefix + song.id;

    // Check cache
    final Map<String, Object?>? cached = await _readCache(cacheKey);
    if (cached != null) {
      return _fromCached(cached, song);
    }

    // Fetch fresh
    final Lyrics? fresh = await client.fetch(song, customHost: lyricsHost);
    if (fresh != null) {
      await _writeCache(cacheKey, fresh);
    }

    return fresh;
  }

  Future<Map<String, Object?>?> _readCache(String key) async {
    // For now, cache is in-memory via JsonCache if available.
    // This is a placeholder; in production, use JsonCache or sembast.
    // For M4, we'll keep lyrics in memory per session.
    return null;
  }

  Future<void> _writeCache(String key, Lyrics lyrics) async {
    // Placeholder for disk cache via JsonCache or sembast.
  }

  Lyrics? _fromCached(Map<String, Object?> map, Song song) {
    try {
      final String source = map['source']?.toString() ?? 'lyricsPlus';
      final List<dynamic> lines = map['lines'] as List<dynamic>? ?? <dynamic>[];

      final List<LyricLine> parsed = <LyricLine>[];
      for (final dynamic line in lines) {
        if (line is! Map) continue;
        final Map<String, dynamic> lineMap = line as Map<String, dynamic>;

        final int start = lineMap['s'] as int? ?? 0;
        final int end = lineMap['e'] as int? ?? 0;
        final String text = lineMap['t'] as String? ?? '';
        final List<dynamic> words = lineMap['w'] as List<dynamic>? ?? <dynamic>[];

        final List<LyricWord> wordList = <LyricWord>[];
        for (final dynamic w in words) {
          if (w is! Map) continue;
          final Map<String, dynamic> wm = w as Map<String, dynamic>;
          wordList.add(
            LyricWord(
              start: Duration(milliseconds: wm['s'] as int? ?? 0),
              end: Duration(milliseconds: wm['e'] as int? ?? 0),
              text: wm['t'] as String? ?? '',
            ),
          );
        }

        parsed.add(
          LyricLine(
            start: Duration(milliseconds: start),
            end: Duration(milliseconds: end),
            text: text,
            words: wordList,
          ),
        );
      }

      return Lyrics(
        lines: parsed,
        source: source == 'lrcLib' ? LyricsSource.lrcLib : LyricsSource.lyricsPlus,
        title: map['title']?.toString(),
        artist: map['artist']?.toString(),
        language: map['language']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?> _toCached(Lyrics lyrics) {
    return <String, Object?>{
      'source': lyrics.source.name,
      'title': lyrics.title,
      'artist': lyrics.artist,
      'language': lyrics.language,
      'lines': lyrics.lines
          .map((LyricLine line) => <String, Object?>{
                's': line.start.inMilliseconds,
                'e': line.end.inMilliseconds,
                't': line.text,
                'w': line.words
                    .map((LyricWord w) => <String, Object?>{
                          's': w.start.inMilliseconds,
                          'e': w.end.inMilliseconds,
                          't': w.text,
                        })
                    .toList(),
              })
          .toList(),
    };
  }
}

final lyricsRepositoryProvider = Provider((ref) {
  final store = ref.watch(localStoreProvider);
  final client = LyricsClient();
  return LyricsRepository(client: client, store: store);
});

/// Fetches lyrics for a song. Family keyed by song ID.
final lyricsProvider = FutureProvider.family<Lyrics?, Song>((ref, song) async {
  final repo = ref.watch(lyricsRepositoryProvider);
  final settings = ref.watch(appSettingsProvider);

  final String? host = settings.maybeWhen(
    data: (s) => s.lyricsHost.isEmpty ? null : s.lyricsHost,
    orElse: () => null,
  );

  return repo.fetchLyrics(song, lyricsHost: host);
});
