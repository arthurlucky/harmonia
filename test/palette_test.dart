import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/data/sources/palette_extractor.dart';

Uint8List _solid(int r, int g, int b, {int alpha = 255, int count = 200}) {
  final Uint8List bytes = Uint8List(count * 4);
  for (int i = 0; i < count; i++) {
    bytes[i * 4] = r;
    bytes[i * 4 + 1] = g;
    bytes[i * 4 + 2] = b;
    bytes[i * 4 + 3] = alpha;
  }
  return bytes;
}

double _hueDistance(double a, double b) {
  final double d = (a - b).abs() % 360;
  return math.min(d, 360 - d);
}

void main() {
  group('SongGradient.fromPixels', () {
    test('black-and-white artwork gets a neutral grey gradient', () {
      final SongGradient? gradient = SongGradient.fromPixels(_solid(120, 120, 120));

      expect(gradient, isNotNull);
      expect(gradient!.neutral, isTrue);
      expect(gradient.colors, hasLength(3));
      // Grey means equal channels.
      final Color top = gradient.colors.first;
      expect(top.r, closeTo(top.g, 0.001));
      expect(top.g, closeTo(top.b, 0.001));
    });

    test('colourful artwork is tinted with its dominant hue', () {
      final SongGradient? gradient = SongGradient.fromPixels(_solid(30, 60, 220));

      expect(gradient, isNotNull);
      expect(gradient!.neutral, isFalse);
      final double hue = HSLColor.fromColor(gradient.colors.first).hue;
      // Blue is around 225 degrees.
      expect(_hueDistance(hue, 225), lessThan(12));
    });

    test('the gradient darkens from top to bottom', () {
      final SongGradient gradient = SongGradient.fromPixels(_solid(220, 40, 40))!;

      final double top = HSLColor.fromColor(gradient.colors[0]).lightness;
      final double middle = HSLColor.fromColor(gradient.colors[1]).lightness;
      final double bottom = HSLColor.fromColor(gradient.colors[2]).lightness;
      expect(top, greaterThan(middle));
      expect(middle, greaterThan(bottom));
    });

    test('a dominant colour beats a small splash of another', () {
      final Uint8List pixels = Uint8List.fromList(<int>[
        ..._solid(40, 200, 80, count: 180),
        ..._solid(220, 30, 30, count: 20),
      ]);

      final SongGradient gradient = SongGradient.fromPixels(pixels)!;

      final double hue = HSLColor.fromColor(gradient.colors.first).hue;
      // Green is around 135 degrees; the tint of red may nudge it slightly.
      expect(_hueDistance(hue, 135), lessThan(25));
    });

    test('transparent or empty images give no palette', () {
      expect(SongGradient.fromPixels(Uint8List(0)), isNull);
      expect(SongGradient.fromPixels(_solid(200, 10, 10, alpha: 0)), isNull);
    });
  });

  group('SongGradient.fromSeed', () {
    test('is deterministic and tinted', () {
      final SongGradient first = SongGradient.fromSeed('video-123');
      final SongGradient second = SongGradient.fromSeed('video-123');

      expect(first.neutral, isFalse);
      expect(first.colors, second.colors);
      expect(first.accent, second.accent);
    });
  });
}
