import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models/song.dart';
import '../features/browse/browse_page.dart';
import '../features/home/home_page.dart';
import '../features/library/library_page.dart';
import '../features/player/lyrics_page.dart';
import '../features/player/now_playing_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_page.dart';
import 'app_shell.dart';

/// Route table for Harmonia.
///
/// `/`, `/search` and `/library` are the three persistent tabs; the player and
/// settings are pushed on top of the shell so they can cover the mini player.
final Provider<GoRouter> routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder:
            (
              BuildContext context,
              GoRouterState state,
              StatefulNavigationShell navigationShell,
            ) => AppShell(navigationShell: navigationShell),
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
        builder: (BuildContext context, GoRouterState state) =>
            const NowPlayingPage(),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        builder: (BuildContext context, GoRouterState state) =>
            const SettingsPage(),
      ),
      GoRoute(
        path: '/lyrics',
        name: 'lyrics',
        builder: (BuildContext context, GoRouterState state) {
          final Object? song = state.extra;
          if (song == null) return const SizedBox.shrink();
          return LyricsPage(song: song as Song);
        },
      ),
    ],
  );
});
