import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Translation and romanisation for each lyric line.
///
/// Both lists are aligned with the lyric lines; an entry is null when there
/// is nothing useful to show (the text is already in the target language, or
/// the request failed).
class LyricsExtras {
  const LyricsExtras({
    this.translations = const <String?>[],
    this.romanizations = const <String?>[],
  });

  final List<String?> translations;
  final List<String?> romanizations;

  static const LyricsExtras empty = LyricsExtras();

  String? translationAt(int index) =>
      index >= 0 && index < translations.length ? translations[index] : null;

  String? romanizationAt(int index) =>
      index >= 0 && index < romanizations.length ? romanizations[index] : null;
}

/// Fetches line-by-line translation and transliteration.
///
/// This uses Google Translate's public `gtx` web endpoint. It needs no API
/// key, but it is unofficial: it can change or be rate limited, so every
/// failure degrades to "no extra text" instead of breaking lyrics.
class LyricsTranslator {
  LyricsTranslator({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final http.Client _http;

  static const String _endpoint =
      'https://translate.googleapis.com/translate_a/single';
  static const Duration _timeout = Duration(seconds: 10);
  static const int _concurrency = 5;

  static final Map<String, LyricsExtras> _memo = <String, LyricsExtras>{};

  /// Processes [lines]. [cacheKey] (e.g. `videoId|id`) memoises the result.
  Future<LyricsExtras> process(
    List<String> lines, {
    required String target,
    String? cacheKey,
  }) async {
    if (lines.isEmpty) return LyricsExtras.empty;
    final String? key = cacheKey == null ? null : '$cacheKey|${lines.length}';
    if (key != null) {
      final LyricsExtras? hit = _memo[key];
      if (hit != null) return hit;
    }

    final List<String?> translations = List<String?>.filled(lines.length, null);
    final List<String?> romanizations = List<String?>.filled(lines.length, null);

    int next = 0;
    Future<void> worker() async {
      while (true) {
        final int i = next++;
        if (i >= lines.length) return;
        final ({String? translation, String? romanization}) result =
            await _one(lines[i], target);
        translations[i] = _distinct(result.translation, lines[i]);
        romanizations[i] = _distinct(result.romanization, lines[i]);
      }
    }

    await Future.wait(
      List<Future<void>>.generate(_concurrency, (_) => worker()),
    );

    final LyricsExtras extras = LyricsExtras(
      translations: translations,
      romanizations: romanizations,
    );
    final bool anything =
        translations.any((String? t) => t != null) ||
        romanizations.any((String? r) => r != null);
    if (key != null && anything) _memo[key] = extras;
    return extras;
  }

  /// Drops [candidate] when it only repeats [original].
  static String? _distinct(String? candidate, String original) {
    if (candidate == null) return null;
    final String a = candidate.trim().toLowerCase();
    if (a.isEmpty || a == original.trim().toLowerCase()) return null;
    return candidate.trim();
  }

  Future<({String? translation, String? romanization})> _one(
    String line,
    String target,
  ) async {
    try {
      // `dt` is repeated (translation + romanisation), which Uri's map form
      // cannot express, so the query string is assembled by hand.
      final String query =
          'client=gtx&sl=auto&tl=${Uri.encodeQueryComponent(target)}'
          '&dt=t&dt=rm&q=${Uri.encodeQueryComponent(line)}';
      final http.Response response = await _http
          .get(Uri.parse('$_endpoint?$query'))
          .timeout(_timeout);
      if (response.statusCode != 200) {
        return (translation: null, romanization: null);
      }
      return parse(utf8.decode(response.bodyBytes));
    } catch (_) {
      return (translation: null, romanization: null);
    }
  }

  /// Parses a `translate_a/single` response.
  ///
  /// Chunks that carry a translated string are concatenated; the chunk with a
  /// null first element holds the transliteration of the source text.
  static ({String? translation, String? romanization}) parse(String body) {
    try {
      final Object? decoded = jsonDecode(body);
      if (decoded is! List || decoded.isEmpty || decoded.first is! List) {
        return (translation: null, romanization: null);
      }
      final StringBuffer translation = StringBuffer();
      String? romanization;
      for (final Object? chunk in decoded.first as List<Object?>) {
        if (chunk is! List || chunk.isEmpty) continue;
        final Object? head = chunk.first;
        if (head is String) {
          translation.write(head);
        } else if (chunk.length > 3 && chunk[3] is String) {
          romanization = chunk[3] as String;
        }
      }
      final String text = translation.toString();
      return (
        translation: text.isEmpty ? null : text,
        romanization: romanization,
      );
    } catch (_) {
      return (translation: null, romanization: null);
    }
  }

  void close() => _http.close();
}
