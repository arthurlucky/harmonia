/// Utilities for matching lyrics search results to songs.
abstract final class LyricsMatch {
  /// Normalizes text for fuzzy matching: lowercase, remove punctuation.
  static String normalize(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Similarity score 0–100 between two normalized strings.
  /// Uses simple substring matching and length ratio.
  static int similarity(String a, String b) {
    if (a == b) return 100;
    if (a.isEmpty || b.isEmpty) return 0;

    final int longer = a.length > b.length ? a.length : b.length;
    int matches = 0;

    // Substring bonus
    if (a.contains(b) || b.contains(a)) matches += 60;

    // Length ratio
    final int shorter = a.length < b.length ? a.length : b.length;
    matches += ((shorter * 100) ~/ longer);

    return matches > 100 ? 100 : matches;
  }

  /// Scores a lyrics candidate against target song metadata.
  /// Returns 0–100; > 50 is a likely match.
  static int scoreCandidate({
    required String targetTitle,
    required String targetArtist,
    required Duration targetDuration,
    required String candidateTitle,
    required String candidateArtist,
    required int candidateDurationMs,
  }) {
    int score = 0;

    // Title match (up to 50 points)
    final String nt = normalize(targetTitle);
    final String nc = normalize(candidateTitle);
    score += (similarity(nt, nc) * 50) ~/ 100;

    // Artist match (up to 30 points)
    final String at = normalize(targetArtist);
    final String ac = normalize(candidateArtist);
    score += (similarity(at, ac) * 30) ~/ 100;

    // Duration match (up to 20 points)
    final int targetMs = targetDuration.inMilliseconds;
    final int delta = (targetMs - candidateDurationMs).abs();
    if (delta < 3000) {
      score += 20;
    } else if (delta < 8000) {
      score += 10;
    }

    return score > 100 ? 100 : score;
  }
}
