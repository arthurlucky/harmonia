import 'dart:ui';

import 'package:flutter/material.dart';

/// Liquid Glass effect — frosted glass dengan blur & opacity.
/// 
/// Inspirasi dari iOS 26 design language.
class LiquidGlassContainer extends StatelessWidget {
  const LiquidGlassContainer({
    super.key,
    required this.child,
    this.blur = 20,
    this.opacity = 0.15,
    this.borderRadius = 20,
    this.padding = const EdgeInsets.all(16),
    this.border,
  });

  /// Child widget yang akan dibungkus dengan glass effect.
  final Widget child;

  /// Blur sigma (semakin tinggi semakin blur).
  final double blur;

  /// Opacity layer (transparan).
  final double opacity;

  /// Border radius.
  final double borderRadius;

  /// Padding dalam container.
  final EdgeInsets padding;

  /// Border dekoratif (optional).
  final Border? border;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(borderRadius),
            border: border ??
                Border.all(
                  color: Colors.white.withValues(alpha: 0.2),
                  width: 1.5,
                ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Liquid Glass button dengan efek frosted.
class LiquidGlassButton extends StatefulWidget {
  const LiquidGlassButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.blur = 15,
    this.opacity = 0.1,
  });

  final VoidCallback onPressed;
  final Widget child;
  final double blur;
  final double opacity;

  @override
  State<LiquidGlassButton> createState() => _LiquidGlassButtonState();
}

class _LiquidGlassButtonState extends State<LiquidGlassButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onPressed();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: Transform.scale(
        scale: _isPressed ? 0.95 : 1.0,
        child: LiquidGlassContainer(
          blur: widget.blur,
          opacity: _isPressed ? widget.opacity * 1.5 : widget.opacity,
          borderRadius: 12,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Liquid Glass card — untuk daftar item, album, playlist, dll.
class LiquidGlassCard extends StatelessWidget {
  const LiquidGlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.blur = 25,
    this.opacity = 0.12,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double blur;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: LiquidGlassContainer(
        blur: blur,
        opacity: opacity,
        borderRadius: 16,
        padding: const EdgeInsets.all(12),
        child: child,
      ),
    );
  }
}

/// Liquid Glass app bar — header dengan glass effect.
class LiquidGlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const LiquidGlassAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions,
    this.blur = 30,
    this.opacity = 0.15,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget>? actions;
  final double blur;
  final double opacity;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: opacity),
            border: Border(
              bottom: BorderSide(
                color: Colors.white.withValues(alpha: 0.1),
                width: 0.5,
              ),
            ),
          ),
          child: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            title: title,
            leading: leading,
            actions: actions,
          ),
        ),
      ),
    );
  }
}

/// Ambient background — gradient container dengan warna yang adaptif.
/// Biasanya digunakan sebagai background screen dengan overlay untuk Now Playing.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({
    super.key,
    required this.child,
    this.colors = const <Color>[Color(0xFF0B0B10), Color(0xFF1A1A2E)],
  });

  final Widget child;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: const <double>[0, 0.6],
        ),
      ),
      child: child,
    );
  }
}

/// Liquid Glass sheet — modal dengan glass effect (untuk bottom sheet, dialog, dll).
class LiquidGlassSheet extends StatelessWidget {
  const LiquidGlassSheet({
    super.key,
    required this.child,
    this.blur = 30,
    this.opacity = 0.2,
  });

  final Widget child;
  final double blur;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: opacity),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: 0.15),
                width: 1,
              ),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
