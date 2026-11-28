/// A single word of a karaoke line.
class LyricWord {
  const LyricWord({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;
}

/// One karaoke line, with optional per-word timings.
class LyricLine {
  const LyricLine({
    required this.start,
    required this.end,
    required this.text,
    this.words = const <LyricWord>[],
  });

  final Duration start;
  final Duration end;
  final String text;
  final List<LyricWord> words;

  bool get isWordSynced => words.length > 1;

  /// The word being sung at [position], or null outside this line.
  LyricWord? wordAt(Duration position) {
    for (final LyricWord word in words) {
      if (position >= word.start && position < word.end) return word;
    }
    return null;
  }
}

/// Where a set of lyrics came from, shown in the UI.
enum LyricsSource { lyricsPlus, lrcLib, custom }

/// Parsed lyrics ready to be rendered.
class Lyrics {
  const Lyrics({
    required this.lines,
    required this.source,
    this.title,
    this.artist,
    this.language,
  });

  final List<LyricLine> lines;
  final LyricsSource source;
  final String? title;
  final String? artist;
  final String? language;

  bool get isEmpty => lines.isEmpty;

  bool get isSynced => lines.any((LyricLine line) => line.start > Duration.zero);

  bool get isWordSynced =>
      lines.any((LyricLine line) => line.isWordSynced);

  /// Index of the line playing at [position], or -1 before the first one.
  int indexAt(Duration position) {
    if (lines.isEmpty) return -1;
    if (position < lines.first.start) return -1;
    int low = 0;
    int high = lines.length - 1;
    while (low < high) {
      final int mid = (low + high + 1) ~/ 2;
      if (lines[mid].start <= position) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }
}
