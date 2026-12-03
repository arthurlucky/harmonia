import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'liquid_glass.dart';

/// One destination in the [GlassTabBar].
class GlassTabItem {
  const GlassTabItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// A floating glass tab bar with a draggable "lens" bubble, like iOS 26.
///
/// * Tap a tab and the bubble springs to it.
/// * Press and drag the bubble: it grows, follows the finger, and the page
///   switches live each time it passes a tab (with a haptic tick). On release
///   it settles on the nearest tab, carrying the flick velocity.
/// * Tabs near the bubble are tinted and enlarged in proportion to how close
///   it is, so the highlight flows between tabs instead of jumping.
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({
    required this.items,
    required this.currentIndex,
    required this.onSelected,
    super.key,
  });

  final List<GlassTabItem> items;
  final int currentIndex;

  /// Called when a tab becomes selected, and again when the already selected
  /// tab is tapped (so the host can pop that tab back to its root).
  final ValueChanged<int> onSelected;

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar>
    with SingleTickerProviderStateMixin {
  static const double _height = 66;
  static const double _inset = 6;
  static const SpringDescription _spring = SpringDescription(
    mass: 1,
    stiffness: 320,
    damping: 25,
  );

  /// Fractional tab index of the bubble (1.5 = halfway between tabs 1 and 2).
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.currentIndex.toDouble(),
  );

  bool _dragging = false;
  bool _pressed = false;
  late int _lastNotified = widget.currentIndex;

  int get _count => widget.items.length;

  @override
  void didUpdateWidget(GlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.currentIndex != widget.currentIndex) {
      _lastNotified = widget.currentIndex;
      _springTo(widget.currentIndex.toDouble());
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  void _springTo(double target, {double velocity = 0}) {
    _position.animateWith(
      SpringSimulation(_spring, _position.value, target, velocity),
    );
  }

  int _indexAt(double dx, double itemWidth) {
    return ((dx - _inset) / itemWidth).floor().clamp(0, _count - 1).toInt();
  }

  void _select(int index) {
    if (index != widget.currentIndex) HapticFeedback.selectionClick();
    _lastNotified = index;
    widget.onSelected(index);
    _springTo(index.toDouble());
  }

  void _dragStart() {
    _position.stop();
    setState(() {
      _dragging = true;
      _pressed = true;
    });
  }

  void _dragUpdate(double deltaX, double itemWidth) {
    final double next = (_position.value + deltaX / itemWidth)
        .clamp(-0.2, _count - 1 + 0.2)
        .toDouble();
    _position.value = next;
    final int nearest = next.round().clamp(0, _count - 1).toInt();
    if (nearest != _lastNotified) {
      // Live page switching while the bubble is still being dragged.
      _lastNotified = nearest;
      HapticFeedback.selectionClick();
      widget.onSelected(nearest);
    }
  }

  void _dragEnd(double velocityX, double itemWidth) {
    final double velocity = velocityX / itemWidth;
    final int target = (_position.value + velocity * 0.12)
        .round()
        .clamp(0, _count - 1)
        .toInt();
    setState(() {
      _dragging = false;
      _pressed = false;
    });
    if (target != _lastNotified) {
      _lastNotified = target;
      HapticFeedback.selectionClick();
      widget.onSelected(target);
    }
    _springTo(target.toDouble(), velocity: velocity);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        // LiquidGlassContainer's 1.5 px border deflates its child by 3 px.
        final double itemWidth = (width - _inset * 2 - 3) / _count;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (TapDownDetails details) =>
              setState(() => _pressed = true),
          onTapCancel: () {
            if (!_dragging) setState(() => _pressed = false);
          },
          onTapUp: (TapUpDetails details) {
            setState(() => _pressed = false);
            _select(_indexAt(details.localPosition.dx, itemWidth));
          },
          onHorizontalDragStart: (DragStartDetails details) => _dragStart(),
          onHorizontalDragUpdate: (DragUpdateDetails details) =>
              _dragUpdate(details.delta.dx, itemWidth),
          onHorizontalDragEnd: (DragEndDetails details) =>
              _dragEnd(details.velocity.pixelsPerSecond.dx, itemWidth),
          onHorizontalDragCancel: () => _dragEnd(0, itemWidth),
          child: SizedBox(
            height: _height,
            child: LiquidGlassContainer(
              borderRadius: _height / 2,
              blur: 30,
              opacity: 0.10,
              padding: EdgeInsets.zero,
              child: AnimatedBuilder(
                animation: _position,
                builder: (BuildContext context, Widget? child) {
                  final double pos = _position.value;
                  return Stack(
                    children: <Widget>[
                      Positioned(
                        left: _inset + pos * itemWidth,
                        top: _inset - 2,
                        width: itemWidth,
                        height: _height - (_inset - 2) * 2,
                        child: _Bubble(pressed: _pressed),
                      ),
                      Positioned.fill(
                        left: _inset,
                        right: _inset,
                        child: Row(
                          children: <Widget>[
                            for (int i = 0; i < _count; i++)
                              SizedBox(
                                width: itemWidth,
                                child: _TabItemView(
                                  item: widget.items[i],
                                  closeness: (1 - (pos - i).abs())
                                      .clamp(0.0, 1.0)
                                      .toDouble(),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The glass lens. It swells while pressed, like iOS 26's tab selection.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.pressed});

  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: pressed ? 1.14 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Colors.white.withValues(alpha: pressed ? 0.30 : 0.22),
              Colors.white.withValues(alpha: pressed ? 0.12 : 0.07),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: pressed ? 0.45 : 0.3),
          ),
          boxShadow: pressed
              ? <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : const <BoxShadow>[],
        ),
      ),
    );
  }
}

class _TabItemView extends StatelessWidget {
  const _TabItemView({required this.item, required this.closeness});

  final GlassTabItem item;

  /// 1 when the bubble is exactly on this tab, 0 when it is a tab away.
  final double closeness;

  @override
  Widget build(BuildContext context) {
    final Color color = Color.lerp(
      const Color(0xFF9C97A8),
      Colors.white,
      closeness,
    )!;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Transform.scale(
          scale: 1 + 0.12 * closeness,
          child: Icon(
            closeness > 0.5 ? item.selectedIcon : item.icon,
            size: 24,
            color: color,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          item.label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 11,
            fontWeight: closeness > 0.5 ? FontWeight.w800 : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
