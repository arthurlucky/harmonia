import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/player/mini_player.dart';
import 'glass_tab_bar.dart';
import 'ios_icons.dart';

/// Persistent chrome: the active tab, the mini player and the glass tab bar.
///
/// The bottom bar floats over the page content, and the body is allowed to
/// extend behind it so the blur has something to work with.
class AppShell extends StatelessWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const List<GlassTabItem> _items = <GlassTabItem>[
    GlassTabItem(
      label: 'Beranda',
      icon: AppIcons.home,
      selectedIcon: AppIcons.homeFill,
    ),
    GlassTabItem(
      label: 'Cari',
      icon: AppIcons.search,
      selectedIcon: AppIcons.search,
    ),
    GlassTabItem(
      label: 'Pustaka',
      icon: AppIcons.library,
      selectedIcon: AppIcons.libraryFill,
    ),
    GlassTabItem(
      label: 'Kamu',
      icon: AppIcons.you,
      selectedIcon: AppIcons.youFill,
    ),
  ];

  void _onSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const MiniPlayer(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: GlassTabBar(
                items: _items,
                currentIndex: navigationShell.currentIndex,
                onSelected: _onSelected,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lays the tab branches on top of each other and cross-fades between them,
/// instead of cutting instantly. Inactive branches keep their state, but once
/// faded out they are taken off-stage so they cost nothing.
class BranchFadeContainer extends StatelessWidget {
  const BranchFadeContainer({
    required this.currentIndex,
    required this.children,
    super.key,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        for (int i = 0; i < children.length; i++)
          _BranchFade(active: i == currentIndex, child: children[i]),
      ],
    );
  }
}

class _BranchFade extends StatefulWidget {
  const _BranchFade({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_BranchFade> createState() => _BranchFadeState();
}

class _BranchFadeState extends State<_BranchFade> {
  late bool _offstage = !widget.active;

  @override
  void didUpdateWidget(_BranchFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && _offstage) setState(() => _offstage = false);
  }

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: _offstage,
      child: TickerMode(
        enabled: !_offstage,
        child: ExcludeSemantics(
          excluding: !widget.active,
          child: IgnorePointer(
            ignoring: !widget.active,
            child: AnimatedOpacity(
              opacity: widget.active ? 1 : 0,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOut,
              onEnd: () {
                if (!widget.active && mounted) {
                  setState(() => _offstage = true);
                }
              },
              child: AnimatedScale(
                scale: widget.active ? 1 : 0.985,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
