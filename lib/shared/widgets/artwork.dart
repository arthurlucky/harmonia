import 'package:flutter/material.dart';

import '../../app/ios_icons.dart';

/// Square cover art with a deterministic gradient fallback.
class Artwork extends StatelessWidget {
  const Artwork({
    required this.seed,
    this.imageUrl,
    this.size = 52,
    this.radius = 10,
    this.icon = AppIcons.note,
    super.key,
  });

  /// Anything stable per track/album; usually the video id.
  final String seed;
  final String? imageUrl;
  final double size;
  final double radius;
  final IconData icon;

  static const List<List<Color>> _palettes = <List<Color>>[
    <Color>[Color(0xFF3B2A5E), Color(0xFF8C6BFF)],
    <Color>[Color(0xFF4A2C2A), Color(0xFFE9B872)],
    <Color>[Color(0xFF1F3A3D), Color(0xFF57C3B4)],
    <Color>[Color(0xFF3A1F35), Color(0xFFD96B9B)],
    <Color>[Color(0xFF26324A), Color(0xFF5B8DEF)],
    <Color>[Color(0xFF3D3520), Color(0xFFC9A227)],
  ];

  List<Color> get _colors => _palettes[seed.hashCode.abs() % _palettes.length];

  @override
  Widget build(BuildContext context) {
    final Widget fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _colors,
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          color: Colors.white.withValues(alpha: 0.85),
          size: size * 0.4,
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: imageUrl == null
            ? fallback
            : Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
