import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants.dart';
import '../features/player/now_playing_mode.dart';
import '../platform/system_bridge.dart';
import 'motion.dart';
import 'router.dart';
import 'theme.dart';

class HarmoniaApp extends ConsumerStatefulWidget {
  const HarmoniaApp({super.key});

  @override
  ConsumerState<HarmoniaApp> createState() => _HarmoniaAppState();
}

class _HarmoniaAppState extends ConsumerState<HarmoniaApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The app may have been launched by the Dynamic Island's lyrics button.
    WidgetsBinding.instance.addPostFrameCallback(
      (Duration _) => unawaited(_handleLaunchAction()),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_handleLaunchAction());
    }
  }

  Future<void> _handleLaunchAction() async {
    final String? action = await SystemBridge.instance.consumeLaunchAction();
    if (!mounted || action != 'lyrics') return;
    ref.read(nowPlayingLyricsModeProvider.notifier).show();
    final GoRouter router = ref.read(routerProvider);
    // Avoid stacking a second Now Playing page on top of an open one.
    final String current = router.routerDelegate.currentConfiguration.uri.path;
    if (current != '/now-playing') unawaited(router.push<void>('/now-playing'));
  }

  @override
  Widget build(BuildContext context) {
    final GoRouter router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      theme: buildHarmoniaTheme(),
      scrollBehavior: const IosScrollBehavior(),
      routerConfig: router,
    );
  }
}
