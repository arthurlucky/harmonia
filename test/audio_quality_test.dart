import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/data/models/audio_quality.dart';

void main() {
  group('tierFor', () {
    test('auto follows the network, the rest are fixed', () {
      expect(tierFor(AudioQuality.auto, metered: true), QualityTier.mid);
      expect(tierFor(AudioQuality.auto, metered: false), QualityTier.high);
      expect(tierFor(AudioQuality.low, metered: false), QualityTier.low);
      expect(tierFor(AudioQuality.high, metered: true), QualityTier.high);
    });
  });

  group('pickByTier', () {
    int kbps(int value) => value;

    test('low takes the smallest, high the largest', () {
      const List<int> rates = <int>[160, 48, 128];

      expect(pickByTier<int>(rates, kbps, QualityTier.low), 48);
      expect(pickByTier<int>(rates, kbps, QualityTier.high), 160);
    });

    test('mid takes the best rendition at or under 132 kbps', () {
      const List<int> rates = <int>[48, 128, 160];

      expect(pickByTier<int>(rates, kbps, QualityTier.mid), 128);
    });

    test('mid falls back to the smallest when everything is larger', () {
      expect(pickByTier<int>(<int>[160, 256], kbps, QualityTier.mid), 160);
    });

    test('unknown bitrates are only used when nothing is known', () {
      expect(pickByTier<int>(<int>[0, 128], kbps, QualityTier.low), 128);
      expect(pickByTier<int>(<int>[0, 0], kbps, QualityTier.high), 0);
    });

    test('an empty list yields null', () {
      expect(pickByTier<int>(<int>[], kbps, QualityTier.high), isNull);
    });
  });

  group('AudioQuality.parse', () {
    test('reads stored names and defaults to auto', () {
      expect(AudioQuality.parse('high'), AudioQuality.high);
      expect(AudioQuality.parse('low'), AudioQuality.low);
      expect(AudioQuality.parse('nope'), AudioQuality.auto);
      expect(AudioQuality.parse(null), AudioQuality.auto);
    });
  });
}
