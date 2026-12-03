import 'dart:math' as math;

import '../models/media.dart';
import '../models/song.dart';
import '../repositories/music_repository.dart';
import 'playlist_csv.dart';

/// Live numbers while an import runs.
class ImportProgress {
  const ImportProgress({
    required this.total,
    required this.processed,
    required this.matched,
  });

  final int total;
  final int processed;
  final int matched;

  int get missing => processed - matched;
  double get fraction => total == 0 ? 1 : processed / total;
}

/// What an import produced.
class ImportOutcome {
  const ImportOutcome({
    required this.songs,
    required this.unmatched,
    required this.cancelled,
  });

  /// Matched songs, in the same order as the file.
  final List<Song> songs;

  /// Rows that could not be matched to a catalogue song.
  final List<ImportRow> unmatched;
  final bool cancelled;
}

/// Matches CSV rows against the YouTube Music catalogue.
class PlaylistImporter {
  PlaylistImporter(this._music, {this.concurrency = 3});

  final MusicRepository _music;
  final int concurrency;

  /// Minimum [score] (0–100) for a search result to be accepted.
  static const int acceptScore = 65;

  Future<ImportOutcome> run(
    List<ImportRow> rows, {
    void Function(ImportProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final List<Song?> results = List<Song?>.filled(rows.length, null);
    int cursor = 0;
    int processed = 0;
    int matched = 0;
    bool cancelled = false;

    Future<void> worker() async {
      while (true) {
        if (isCancelled?.call() ?? false) {
          cancelled = true;
          return;
        }
        final int i = cursor++;
        if (i >= rows.length) return;
        final Song? song = await matchRow(rows[i]);
        results[i] = song;
        processed++;
        if (song != null) matched++;
        onProgress?.call(
          ImportProgress(
            total: rows.length,
            processed: processed,
            matched: matched,
          ),
        );
      }
    }

    await Future.wait(
      List<Future<void>>.generate(
        concurrency.clamp(1, 8).toInt(),
        (_) => worker(),
      ),
    );

    final List<Song> songs = <Song>[];
    final List<ImportRow> unmatched = <ImportRow>[];
    for (int i = 0; i < rows.length; i++) {
      final Song? song = results[i];
      if (song != null) {
        songs.add(song);
      } else if (!cancelled || i < cursor) {
        // Rows never reached because of cancellation are not "missing".
        unmatched.add(rows[i]);
      }
    }
    return ImportOutcome(
      songs: songs,
      unmatched: unmatched,
      cancelled: cancelled,
    );
  }

  /// Resolves one row to a song, or null when nothing matches well enough.
  Future<Song?> matchRow(ImportRow row) async {
    final String? id = row.videoId;
    if (id != null) {
      return Song(
        id: id,
        title: row.title.isEmpty ? 'Video $id' : row.title,
        artist: row.artist,
        album: row.album.isEmpty ? null : row.album,
        thumbnailUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
        duration: Duration(milliseconds: row.durationMs),
      );
    }

    final List<String> queries = <String>[
      if (row.artist.isNotEmpty) '${row.title} ${row.artist}' else row.title,
      if (row.artist.isNotEmpty) row.title,
    ];
    for (final String query in queries) {
      final List<Song> candidates = await _search(query);
      final Song? best = pickBest(row, candidates);
      if (best != null) return best;
    }
    return null;
  }

  Future<List<Song>> _search(String query) async {
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final List<MediaShelf> shelves = await _music.search(
          query,
          MediaKind.song,
        );
        return flattenSongs(shelves);
      } on Object {
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
    }
    return const <Song>[];
  }

  /// The best-scoring candidate that clears [acceptScore], or null.
  static Song? pickBest(ImportRow row, List<Song> candidates) {
    Song? best;
    int bestScore = 0;
    for (final Song candidate in candidates) {
      final int value = score(row, candidate);
      if (value > bestScore) {
        best = candidate;
        bestScore = value;
      }
    }
    return bestScore >= acceptScore ? best : null;
  }

  /// How well [candidate] fits [row], 0–100.
  ///
  /// Titles and artists are compared as sets of words (so word order, extra
  /// "feat." credits and punctuation do not matter), and unrelated titles
  /// score 0 outright. This is stricter than the lyrics matcher, which only
  /// looks at string length and would accept unrelated songs. A wrong song in
  /// an imported playlist is worse than a missing one.
  ///
  /// * Title: 55 points, or 60 when the file has no duration.
  /// * Artist: 35 points, or 40 without a duration. A file without an artist
  ///   column is not penalised.
  /// * Duration: 10 points when both sides know it.
  static int score(ImportRow row, Song candidate) {
    final Set<String> wantedTitle = _titleWords(row.title);
    final Set<String> foundTitle = _titleWords(candidate.title);
    if (wantedTitle.isEmpty || foundTitle.isEmpty) return 0;
    final double title = _dice(wantedTitle, foundTitle);
    if (title < 0.5) return 0;

    final Set<String> wantedArtist = _words(row.artist, artist: true);
    final Set<String> foundArtist = _words(candidate.artist, artist: true);
    double artist = 1;
    if (wantedArtist.isNotEmpty) {
      if (foundArtist.isEmpty) {
        artist = 0.3;
      } else {
        final int shared = wantedArtist.intersection(foundArtist).length;
        artist = math.max(
          shared / wantedArtist.length,
          shared / foundArtist.length,
        );
      }
    }

    final bool knowsDuration =
        row.durationMs > 0 && candidate.duration > Duration.zero;
    double duration = 0;
    if (knowsDuration) {
      final int delta =
          (row.durationMs - candidate.duration.inMilliseconds).abs();
      duration = delta < 3000
          ? 1
          : delta < 8000
          ? 0.6
          : delta < 20000
          ? 0.25
          : 0;
    }

    final double total = knowsDuration
        ? title * 55 + artist * 35 + duration * 10
        : title * 60 + artist * 40;
    return total.round();
  }

  static final RegExp _brackets = RegExp(r'\([^)]*\)|\[[^\]]*\]');
  static final RegExp _versionSuffix = RegExp(
    r'\s-\s(?:\d{4}\s)?(?:remaster(?:ed)?|live|version|edit|mono|stereo|radio|'
    r'single|deluxe|acoustic|remix)\b.*$',
    caseSensitive: false,
  );
  static final RegExp _punctuation = RegExp(r'[^\p{L}\p{N}\s]', unicode: true);
  static final RegExp _spaces = RegExp(r'\s+');
  static const Set<String> _artistNoise = <String>{
    'the',
    'feat',
    'ft',
    'featuring',
    'and',
    'with',
    'x',
    'vs',
  };

  /// Lower-cased words of [text], keeping letters and digits of any script.
  static Set<String> _words(String text, {bool artist = false}) {
    final String cleaned = text
        .toLowerCase()
        .replaceAll(_punctuation, ' ')
        .replaceAll(_spaces, ' ')
        .trim();
    if (cleaned.isEmpty) return <String>{};
    final Iterable<String> words = cleaned.split(' ');
    return (artist
            ? words.where((String w) => !_artistNoise.contains(w))
            : words)
        .toSet();
  }

  /// Title words without "(feat. …)", "[Official Video]" or "- Remastered".
  static Set<String> _titleWords(String title) {
    final String trimmed = title
        .replaceAll(_brackets, ' ')
        .replaceAll(_versionSuffix, '');
    final Set<String> words = _words(trimmed);
    return words.isEmpty ? _words(title) : words;
  }

  static double _dice(Set<String> a, Set<String> b) {
    final int shared = a.intersection(b).length;
    return 2 * shared / (a.length + b.length);
  }
}
