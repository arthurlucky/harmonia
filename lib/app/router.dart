import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/browse/browse_page.dart';
import '../features/home/home_page.dart';
import '../features/island/dynamic_island_page.dart';
import '../features/library/library_page.dart';
import '../features/player/now_playing_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_page.dart';
import '../features/transfer/transfer_page.dart';
import '../features/you/you_page.dart';
import 'app_shell.dart';
import 'motion.dart';

/// Route table for Harmonia.
///
/// `/`, `/search`, `/library` and `/you` are the four persistent tabs. The
/// player, settings and the other full pages are pushed on top of the shell so
/// they can cover the mini player. Pages slide in with the iOS transition;
/// Now Playing rises from the bottom like a modal sheet.
final Provider<GoRouter> routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      StatefulShellRoute(
        builder:
            (
              BuildContext context,
              GoRouterState state,
              StatefulNavigationShell navigationShell,
            ) => AppShell(navigationShell: navigationShell),
        navigatorContainerBuilder:
            (
              BuildContext context,
              StatefulNavigationShell navigationShell,
              List<Widget> children,
            ) => BranchFadeContainer(
              currentIndex: navigationShell.currentIndex,
              children: children,
            ),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/',
                name: 'home',
                builder: (BuildContext context, GoRouterState state) =>
                    const HomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/search',
                name: 'search',
                builder: (BuildContext context, GoRouterState state) =>
                    const SearchPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/library',
                name: 'library',
                builder: (BuildContext context, GoRouterState state) =>
                    const LibraryPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/you',
                name: 'you',
                builder: (BuildContext context, GoRouterState state) =>
                    const YouPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/browse/:id',
        name: 'browse',
        builder: (BuildContext context, GoRouterState state) =>
            BrowsePage(browseId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        path: '/now-playing',
        name: 'now-playing',
        pageBuilder: (BuildContext context, GoRouterState state) {
          return CustomTransitionPage<void>(
            key: state.pageKey,
            transitionDuration: const Duration(milliseconds: 460),
            reverseTransitionDuration: const Duration(milliseconds: 340),
            transitionsBuilder:
                (
                  BuildContext context,
                  Animation<double> animation,
                  Animation<double> secondaryAnimation,
                  Widget child,
                ) {
                  final Animation<double> curved = CurvedAnimation(
                    parent: animation,
                    curve: Motion.emphasized,
                    reverseCurve: Curves.easeInCubic,
                  );
                  return SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 1),
                      end: Offset.zero,
                    ).animate(curved),
                    child: child,
                  );
                },
            child: const NowPlayingPage(),
          );
        },
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        builder: (BuildContext context, GoRouterState state) =>
            const SettingsPage(),
      ),
      GoRoute(
        path: '/dynamic-island',
        name: 'dynamic-island',
        builder: (BuildContext context, GoRouterState state) =>
            const DynamicIslandPage(),
      ),
      GoRoute(
        path: '/transfer',
        name: 'transfer',
        builder: (BuildContext context, GoRouterState state) =>
            const TransferPage(),
      ),
    ],
  );
});
