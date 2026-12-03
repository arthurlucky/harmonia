import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A background gradient (top → bottom) and an accent colour derived from a
/// song's artwork. Used by Now Playing and the lyrics view.
class SongGradient {
  const SongGradient({
    required this.colors,
    required this.accent,
    required this.neutral,
  });

  /// Three colours, lightest at the top and near-black at the bottom.
  final List<Color> colors;

  /// A bright tone of the artwork colour for small highlights.
  final Color accent;

  /// True for black-and-white / very desaturated artwork, which gets a
  /// neutral grey gradient instead of a tinted one.
  final bool neutral;

  /// The gradient used before a palette is known.
  static const SongGradient fallback = SongGradient(
    colors: <Color>[Color(0xFF2A2833), Color(0xFF1A1920), Color(0xFF0B0B10)],
    accent: Color(0xFFE9B872),
    neutral: true,
  );

  /// Deterministic tinted gradient from any stable string (the song id), used
  /// when the artwork cannot be loaded.
  factory SongGradient.fromSeed(String seed) {
    final double hue = (seed.hashCode.abs() % 360).toDouble();
    return SongGradient._tinted(hue, 0.55);
  }

  factory SongGradient._tinted(
    double hue,
    double saturation, {
    double? secondaryHue,
  }) {
    final double s = saturation.clamp(0.0, 1.0).toDouble();
    Color top = _hsl(hue, s.clamp(0.35, 0.8).toDouble(), 0.30);
    if (secondaryHue != null) {
      top = Color.lerp(
        top,
        _hsl(secondaryHue, s.clamp(0.3, 0.7).toDouble(), 0.28),
        0.3,
      )!;
    }
    return SongGradient(
      colors: <Color>[
        top,
        _hsl(hue, (s * 0.9).clamp(0.25, 0.65).toDouble(), 0.17),
        _hsl(hue, (s * 0.6).clamp(0.15, 0.45).toDouble(), 0.07),
      ],
      accent: _hsl(hue, s.clamp(0.4, 0.9).toDouble(), 0.72),
      neutral: false,
    );
  }

  factory SongGradient._grey(double luminance) {
    final double top = 0.18 + 0.16 * luminance.clamp(0.0, 1.0).toDouble();
    return SongGradient(
      colors: <Color>[_gray(top), _gray(top * 0.64), _gray(0.07)],
      accent: const Color(0xFFE8E8EE),
      neutral: true,
    );
  }

  /// Builds a gradient from raw RGBA pixels (4 bytes per pixel).
  ///
  /// Pixels are grouped into 4096 colour buckets; each bucket is scored by
  /// how many pixels it holds and how colourful it is, with near-black and
  /// near-white buckets penalised so they do not dominate. Overall low
  /// saturation switches to the neutral grey gradient.
  static SongGradient? fromPixels(Uint8List rgba) {
    final Map<int, _Bucket> buckets = <int, _Bucket>{};
    double saturationSum = 0;
    double luminanceSum = 0;
    int counted = 0;

    for (int i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] < 128) continue;
      final int r = rgba[i];
      final int g = rgba[i + 1];
      final int b = rgba[i + 2];
      final int mx = math.max(r, math.max(g, b));
      final int mn = math.min(r, math.min(g, b));
      saturationSum += mx == 0 ? 0 : (mx - mn) / mx;
      luminanceSum += (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
      counted++;
      final int key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
      (buckets[key] ??= _Bucket()).add(r, g, b);
    }
    if (counted == 0) return null;

    if (saturationSum / counted < 0.14) {
      return SongGradient._grey(luminanceSum / counted);
    }

    _Scored? best;
    final List<_Scored> scored = <_Scored>[];
    for (final _Bucket bucket in buckets.values) {
      final Color color = bucket.mean;
      final HSLColor hsl = HSLColor.fromColor(color);
      final double v = bucket.value;
      double weight = bucket.count * (0.3 + 1.6 * hsl.saturation);
      if (v < 0.12) {
        weight *= 0.15;
      } else if (v > 0.95 && hsl.saturation < 0.1) {
        weight *= 0.3;
      }
      final _Scored entry = _Scored(hsl, weight);
      scored.add(entry);
      if (best == null || entry.weight > best.weight) best = entry;
    }
    if (best == null) return null;

    // A second, clearly different hue adds depth to the top of the gradient.
    double? secondary;
    double secondaryWeight = 0;
    for (final _Scored entry in scored) {
      if (entry.weight <= secondaryWeight) continue;
      if (_hueDistance(entry.hsl.hue, best.hsl.hue) < 50) continue;
      secondary = entry.hsl.hue;
      secondaryWeight = entry.weight;
    }
    if (secondaryWeight < best.weight * 0.2) secondary = null;

    return SongGradient._tinted(
      best.hsl.hue,
      best.hsl.saturation,
      secondaryHue: secondary,
    );
  }

  static double _hueDistance(double a, double b) {
    final double d = (a - b).abs() % 360;
    return d > 180 ? 360 - d : d;
  }

  static Color _hsl(double h, double s, double l) =>
      HSLColor.fromAHSL(1, h % 360, s, l).toColor();

  static Color _gray(double level) {
    final int v = (level.clamp(0.0, 1.0).toDouble() * 255).round();
    return Color.fromARGB(255, v, v, v);
  }
}

class _Bucket {
  int count = 0;
  int _r = 0;
  int _g = 0;
  int _b = 0;

  void add(int r, int g, int b) {
    count++;
    _r += r;
    _g += g;
    _b += b;
  }

  Color get mean =>
      Color.fromARGB(255, _r ~/ count, _g ~/ count, _b ~/ count);

  double get value =>
      math.max(_r, math.max(_g, _b)) / count / 255;
}

class _Scored {
  const _Scored(this.hsl, this.weight);

  final HSLColor hsl;
  final double weight;
}

/// Loads artwork and turns it into a [SongGradient].
abstract final class PaletteExtractor {
  static final Map<String, SongGradient> _cache = <String, SongGradient>{};
  static const int _cacheLimit = 64;
  static const int _sampleSize = 40;

  /// Never throws: any failure falls back to a seed-based gradient.
  static Future<SongGradient> load(String? url, String seed) async {
    if (url == null || url.isEmpty) return SongGradient.fromSeed(seed);
    final SongGradient? hit = _cache[url];
    if (hit != null) return hit;

    SongGradient result;
    try {
      final ui.Image image = await _decode(url);
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      image.dispose();
      final SongGradient? computed = data == null
          ? null
          : SongGradient.fromPixels(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            );
      result = computed ?? SongGradient.fromSeed(seed);
    } on Object {
      result = SongGradient.fromSeed(seed);
    }

    if (_cache.length >= _cacheLimit) _cache.remove(_cache.keys.first);
    _cache[url] = result;
    return result;
  }

  static Future<ui.Image> _decode(String url) {
    final ImageProvider provider = ResizeImage(
      NetworkImage(url),
      width: _sampleSize,
      height: _sampleSize,
    );
    final Completer<ui.Image> completer = Completer<ui.Image>();
    final ImageStream stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        if (!completer.isCompleted) completer.complete(info.image.clone());
        stream.removeListener(listener);
      },
      onError: (Object error, StackTrace? stackTrace) {
        if (!completer.isCompleted) completer.completeError(error);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future.timeout(const Duration(seconds: 8));
  }
}

/// One artwork to extract a gradient from.
class GradientRequest {
  const GradientRequest({required this.seed, this.url});

  final String seed;
  final String? url;

  @override
  bool operator ==(Object other) =>
      other is GradientRequest && other.seed == seed && other.url == url;

  @override
  int get hashCode => Object.hash(seed, url);
}

final songGradientProvider =
    FutureProvider.family<SongGradient, GradientRequest>(
      (ref, GradientRequest request) =>
          PaletteExtractor.load(request.url, request.seed),
    );
