/// User-facing audio quality choice (Settings → Kualitas musik).
enum AudioQuality {
  low,
  auto,
  high;

  /// Reads a persisted value, defaulting to [auto] for anything unknown.
  static AudioQuality parse(Object? raw) {
    for (final AudioQuality value in AudioQuality.values) {
      if (value.name == raw) return value;
    }
    return AudioQuality.auto;
  }

  String get label => switch (this) {
    AudioQuality.low => 'Rendah',
    AudioQuality.auto => 'Otomatis',
    AudioQuality.high => 'Tinggi',
  };

  String get description => switch (this) {
    AudioQuality.low => 'Hemat kuota. Sekitar 50 kbps.',
    AudioQuality.auto =>
      'Tinggi di Wi-Fi, sedang (± 128 kbps) saat memakai data seluler.',
    AudioQuality.high => 'Bitrate tertinggi yang tersedia. Boros kuota.',
  };
}

/// The concrete rendition class after resolving [AudioQuality.auto] against
/// the current network.
enum QualityTier { low, mid, high }

/// Bitrate (kbps) at or below which a stream counts as "mid" quality.
const int kMidTierMaxKbps = 132;

/// Maps the user's choice to a tier. [metered] is true on mobile data.
QualityTier tierFor(AudioQuality quality, {required bool metered}) {
  return switch (quality) {
    AudioQuality.low => QualityTier.low,
    AudioQuality.high => QualityTier.high,
    AudioQuality.auto => metered ? QualityTier.mid : QualityTier.high,
  };
}

/// Picks the rendition that best matches [tier].
///
/// [kbps] returns an item's bitrate in kbps, or a value <= 0 when unknown.
/// Items with an unknown bitrate are only used when nothing else is known.
T? pickByTier<T>(Iterable<T> items, int Function(T item) kbps, QualityTier tier) {
  final List<T> all = items.toList(growable: false);
  if (all.isEmpty) return null;
  final List<T> known = all.where((T item) => kbps(item) > 0).toList()
    ..sort((T a, T b) => kbps(a).compareTo(kbps(b)));
  if (known.isEmpty) return all.first;
  switch (tier) {
    case QualityTier.low:
      return known.first;
    case QualityTier.mid:
      for (int i = known.length - 1; i >= 0; i--) {
        if (kbps(known[i]) <= kMidTierMaxKbps) return known[i];
      }
      return known.first;
    case QualityTier.high:
      return known.last;
  }
}
