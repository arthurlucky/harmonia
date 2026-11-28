import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/json_cache.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import '../sources/lyrics_client.dart';

/// Fetches and caches lyrics for songs.
class LyricsRepository {
  LyricsRepository(this._client, this._cache);

  final LyricsClient _client;
  final JsonCache? _cache;

  Future<Lyrics?> fetch(Song song, {String? customHost}) async {
    final String cacheKey = 'lyrics:${song.id}';

    if (_cache != null) {
      final Map<String, Object?>? cached = await _cache!.read(
        cacheKey,
        ttl: const Duration(days: 7),
      );
      if (cached != null) {
        return _fromCached(cached, song);
      }
    }

    final Lyrics? lyrics = await _client.fetch(
      song.title,
      song.artist,
      album: song.album,
      duration: song.duration,
      customHost: customHost,
    );

    if (lyrics != null && _cache != null) {
      await _cache!.write(
        cacheKey,
        _toCached(lyrics),
        ttl: const Duration(days: 7),
      );
    }

    return lyrics;
  }

  static Map<String, Object?> _toCached(Lyrics l) => <String, Object?>{
    'source': l.source.name,
    'title': l.title ?? '',
    'artist': l.artist ?? '',
    'language': l.language ?? '',
    'lines': <Object?>[
      for (final LyricLine line in l.lines)
        <String, Object?>{
          's': line.start.inMilliseconds,
          'e': line.end.inMilliseconds,
          't': line.text,
          'w': <Object?>[
            for (final LyricWord w in line.words)
              <String, Object?>{
                's': w.start.inMilliseconds,
                'e': w.end.inMilliseconds,
                't': w.text,
              }
          ],
        }
    ],
  };

  static Lyrics? _fromCached(Map<String, Object?> m, Song fallback) {
    try {
      final String source = m['source'] as String? ?? '';
      final LyricsSource src = LyricsSource.values
          .firstWhere((s) => s.name == source, orElse: () => LyricsSource.lrcLib);

      final Object? rawLines = m['lines'];
      if (rawLines is! List) return null;

      final List<LyricLine> lines = <LyricLine>[];
      for (final Object? lineData in rawLines) {
        if (lineData is! Map) continue;
        final Map<String, Object?> line = lineData.cast<String, Object?>();
        final int s = (line['s'] as int?) ?? 0;
        final int e = (line['e'] as int?) ?? 0;
        final String t = (line['t'] as String?) ?? '';
        final Object? rawWords = line['w'];
        final List<LyricWord> words = <LyricWord>[];
        if (rawWords is List) {
          for (final Object? wordData in rawWords) {
            if (wordData is! Map) continue;
            final Map<String, Object?> w = wordData.cast<String, Object?>();
            final int ws = (w['s'] as int?) ?? 0;
            final int we = (w['e'] as int?) ?? 0;
            final String wt = (w['t'] as String?) ?? '';
            words.add(LyricWord(
              start: Duration(milliseconds: ws),
              end: Duration(milliseconds: we),
              text: wt,
            ));
          }
        }
        lines.add(LyricLine(
          start: Duration(milliseconds: s),
          end: Duration(milliseconds: e),
          text: t,
          words: words.isNotEmpty ? List<LyricWord>.unmodifiable(words) : const [],
        ));
      }

      if (lines.isEmpty) return null;

      return Lyrics(
        lines: List<LyricLine>.unmodifiable(lines),
        source: src,
        title: m['title'] as String? ?? fallback.title,
        artist: m['artist'] as String? ?? fallback.artist,
        language: m['language'] as String?,
      );
    } on Object {
      return null;
    }
  }
}

final Provider<LyricsClient> lyricsClientProvider = Provider<LyricsClient>(
  (ref) => LyricsClient(),
);

final FutureProvider<JsonCache?> lyricsCacheProvider =
    FutureProvider<JsonCache?>(
      (ref) => JsonCache.open(folder: 'lyrics_cache'),
    );

final FutureProvider<LyricsRepository> lyricsRepositoryProvider =
    FutureProvider<LyricsRepository>(
      (ref) async {
        final LyricsClient client = ref.watch(lyricsClientProvider);
        final JsonCache? cache = await ref.watch(lyricsCacheProvider.future);
        return LyricsRepository(client, cache);
      },
    );

final FutureProvider.family<Lyrics?, Song> lyricsProvider =
    FutureProvider.family<Lyrics?, Song>(
      (ref, Song song) async {
        final LyricsRepository repo =
            await ref.watch(lyricsRepositoryProvider.future);
        return repo.fetch(song);
      },
    );
