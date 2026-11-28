import 'dart:math' as math;

import 'package:flutter/material.dart';

void main() {
  runApp(const HarmoniaApp());
}

class HarmoniaApp extends StatelessWidget {
  const HarmoniaApp({super.key});

  static const Color ink = Color(0xFF0B0B10);
  static const Color accent = Color(0xFFE9B872);
  static const Color violet = Color(0xFF8C6BFF);

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: violet,
      brightness: Brightness.dark,
    ).copyWith(primary: accent, surface: ink);

    return MaterialApp(
      title: 'Harmonia',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: ink,
        fontFamily: 'Roboto',
      ),
      home: const SplashPage(),
    );
  }
}

/// First screen of the M0 milestone: proves the CI pipeline produces a
/// working APK before the real music features land.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.35),
            radius: 1.1,
            colors: <Color>[Color(0xFF231A3A), HarmoniaApp.ink],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const _RippleMark(size: 148),
                const SizedBox(height: 36),
                Text(
                  'HARMONIA',
                  style: text.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w300,
                    letterSpacing: 10,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'music, uninterrupted',
                  style: text.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.55),
                    letterSpacing: 2.4,
                  ),
                ),
                const SizedBox(height: 48),
                const _StatusChip(label: 'M0 · build pipeline'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        color: Colors.white.withValues(alpha: 0.04),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: HarmoniaApp.accent,
          fontSize: 11,
          letterSpacing: 1.6,
        ),
      ),
    );
  }
}

/// Concentric ripples with a play triangle in the middle.
class _RippleMark extends StatelessWidget {
  const _RippleMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RipplePainter(),
        child: Center(
          child: Container(
            width: size * 0.34,
            height: size * 0.34,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[HarmoniaApp.accent, HarmoniaApp.violet],
              ),
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              color: HarmoniaApp.ink,
              size: size * 0.22,
            ),
          ),
        ),
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double maxRadius = size.shortestSide / 2;

    for (int i = 0; i < 4; i++) {
      final double t = i / 4;
      final double radius = maxRadius * (0.42 + t * 0.56);
      final Paint paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.22 - t * 0.05);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi * 0.72,
        math.pi * 0.44,
        false,
        paint,
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        math.pi * 0.28,
        math.pi * 0.44,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
