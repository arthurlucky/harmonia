import '../models/lyrics.dart';

/// Parsers for the two lyric formats Harmonia understands.
///
/// * LyricsPlus / BiniLyrics: a JSON list of word segments grouped by
///   `element.key`, with `isLineEnding` marking the last word of a line.
/// * LRCLIB: standard LRC with `[mm:ss.xx]` timestamps.
abstract final class LyricsParser {
  /// Parses the LyricsPlus `{type, lyrics, metadata}` payload.
  ///
  /// Returns null when the payload has no usable lines.
  static Lyrics? fromLyricsPlus(
    Map<String, Object?> json, {
    String? fallbackTitle,
    String? fallbackArtist,
  }) {
    final Object? raw = json['lyrics'];
    if (raw is! List) return null;

    final List<String> order = <String>[];
    final Map<String, List<Map<String, Object?>>> groups =
        <String, List<Map<String, Object?>>>{};

    for (final Object? entry in raw) {
      if (entry is! Map) continue;
      final Map<String, Object?> segment = entry.cast<String, Object?>();
      final Object? element = segment['element'];
      final String key = element is Map
          ? (element['key']?.toString() ?? '')
          : '';
      final String text = segment['text']?.toString() ?? '';
      final int time = _int(segment['time']);
      if (text.isEmpty || time < 0) continue;
      final String groupKey = key.isEmpty ? '#$time' : key;
      groups.putIfAbsent(groupKey, () {
        order.add(groupKey);
        return <Map<String, Object?>>[];
      }).add(segment);
    }

    final List<LyricLine> lines = <LyricLine>[];
    for (final String key in order) {
      final List<Map<String, Object?>> segments = groups[key]!;
      final List<LyricWord> words = <LyricWord>[];
      final StringBuffer text = StringBuffer();
      final Object? firstElement = segments.first['element'];
      final String agentId = firstElement is Map
          ? (firstElement['singer']?.toString() ?? '')
          : '';
      for (int i = 0; i < segments.length; i++) {
        final Map<String, Object?> segment = segments[i];
        final String piece = segment['text']?.toString() ?? '';
        final int start = _int(segment['time']);
        int duration = _int(segment['duration']);
        if (duration <= 0 && i + 1 < segments.length) {
          duration = _int(segments[i + 1]['time']) - start;
        }
        if (duration <= 0) duration = 500;
        words.add(
          LyricWord(
            start: Duration(milliseconds: start),
            end: Duration(milliseconds: start + duration),
            text: piece,
          ),
        );
        text.write(piece);
      }
      final String label = _tidy(text.toString());
      if (label.isEmpty) continue;
      lines.add(
        LyricLine(
          start: words.first.start,
          end: words.last.end,
          text: label,
          words: List<LyricWord>.unmodifiable(words),
          agent: agentId.isEmpty ? null : agentId,
        ),
      );
    }

    if (lines.isEmpty) return null;
    lines.sort(
      (LyricLine a, LyricLine b) => a.start.compareTo(b.start),
    );

    final Object? metadata = json['metadata'];
    final Map<String, Object?> meta = metadata is Map
        ? metadata.cast<String, Object?>()
        : const <String, Object?>{};

    return Lyrics(
      lines: List<LyricLine>.unmodifiable(lines),
      source: LyricsSource.lyricsPlus,
      title: meta['title']?.toString() ?? fallbackTitle,
      artist: meta['artist']?.toString() ?? fallbackArtist,
      language: meta['language']?.toString(),
    );
  }

  /// Parses standard LRC (`[00:13.24] Perjalanan membawamu`).
  ///
  /// Handles multiple timestamps per line and ignores metadata tags such as
  /// `[ar:…]`. Untimed lines are returned as plain text with a zero start.
  static Lyrics? fromLrc(
    String raw, {
    String? title,
    String? artist,
    LyricsSource source = LyricsSource.lrcLib,
  }) {
    final RegExp stamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
    final List<LyricLine> lines = <LyricLine>[];

    for (final String sourceLine in raw.split('\n')) {
      final Iterable<RegExpMatch> matches = stamp.allMatches(sourceLine);
      if (matches.isEmpty) continue;
      final String text = _tidy(
        sourceLine.replaceAll(stamp, ''),
      );
      if (text.isEmpty) continue;

      for (final RegExpMatch match in matches) {
        final int minutes = int.tryParse(match.group(1) ?? '') ?? 0;
        final int seconds = int.tryParse(match.group(2) ?? '') ?? 0;
        final String fraction = match.group(3) ?? '';
        final int millis = fraction.isEmpty
            ? 0
            : (fraction.length == 1
                  ? int.parse(fraction) * 100
                  : (fraction.length == 2
                        ? int.parse(fraction) * 10
                        : int.parse(fraction)));
        lines.add(
          LyricLine(
            start: Duration(
              minutes: minutes,
              seconds: seconds,
              milliseconds: millis,
            ),
            end: Duration.zero,
            text: text,
          ),
        );
      }
    }

    if (lines.isEmpty) return null;
    lines.sort(
      (LyricLine a, LyricLine b) => a.start.compareTo(b.start),
    );

    final List<LyricLine> withEnds = <LyricLine>[];
    for (int i = 0; i < lines.length; i++) {
      final LyricLine line = lines[i];
      withEnds.add(
        LyricLine(
          start: line.start,
          end: i + 1 < lines.length
              ? lines[i + 1].start
              : line.start + const Duration(seconds: 6),
          text: line.text,
        ),
      );
    }

    return Lyrics(
      lines: List<LyricLine>.unmodifiable(withEnds),
      source: source,
      title: title,
      artist: artist,
    );
  }

  /// Untimed lyrics: one line per non-empty row, all with a zero start, so
  /// `Lyrics.isSynced` is false and the UI shows them as static text.
  static Lyrics? fromPlain(
    String raw, {
    String? title,
    String? artist,
    LyricsSource source = LyricsSource.lrcLib,
  }) {
    final List<LyricLine> lines = <LyricLine>[];
    for (final String row in raw.split('\n')) {
      final String text = _tidy(row);
      if (text.isEmpty) continue;
      lines.add(
        LyricLine(start: Duration.zero, end: Duration.zero, text: text),
      );
    }
    if (lines.isEmpty) return null;
    return Lyrics(
      lines: List<LyricLine>.unmodifiable(lines),
      source: source,
      title: title,
      artist: artist,
    );
  }

  /// Parses text a user typed or pasted: LRC when it carries `[mm:ss]`
  /// timestamps, plain lyrics otherwise.
  static Lyrics? parseUserText(String raw, {String? title, String? artist}) {
    final RegExp stamp = RegExp(r'\[\d{1,3}:\d{2}(?:[.:]\d{1,3})?\]');
    if (stamp.hasMatch(raw)) {
      return fromLrc(
        raw,
        title: title,
        artist: artist,
        source: LyricsSource.custom,
      );
    }
    return fromPlain(
      raw,
      title: title,
      artist: artist,
      source: LyricsSource.custom,
    );
  }

  /// Serialises lyrics back to editable text: LRC for synced lyrics, one
  /// line per row otherwise.
  static String toLrc(Lyrics lyrics) {
    final StringBuffer out = StringBuffer();
    final bool synced = lyrics.isSynced;
    for (final LyricLine line in lyrics.lines) {
      if (synced) {
        out.write('[${_stamp(line.start)}]');
      }
      out.writeln(line.text);
    }
    return out.toString().trimRight();
  }

  static String _stamp(Duration value) {
    final int minutes = value.inMinutes;
    final int seconds = value.inSeconds % 60;
    final int centis = (value.inMilliseconds % 1000) ~/ 10;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}.'
        '${centis.toString().padLeft(2, '0')}';
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value) ?? -1;
    return -1;
  }

  /// Collapses duplicate spaces while keeping the words themselves intact.
  static String _tidy(String input) {
    String text = input.replaceAll('\r', '').trim();
    while (text.contains('  ')) {
      text = text.replaceAll('  ', ' ');
    }
    return text;
  }
}
