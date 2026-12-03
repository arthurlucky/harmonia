import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/app/app.dart';
import 'package:harmonia/app/glass_tab_bar.dart';
import 'package:harmonia/app/ios_icons.dart';
import 'package:harmonia/data/db/local_store.dart';
import 'package:harmonia/data/db/store_provider.dart';
import 'package:harmonia/data/models/media.dart';
import 'package:harmonia/data/models/playlist.dart';
import 'package:harmonia/data/models/song.dart';
import 'package:harmonia/data/repositories/music_repository.dart';
import 'package:harmonia/features/player/fake_playback_engine.dart';
import 'package:harmonia/features/player/playback_controller.dart';

const Timeout _shortTimeout = Timeout(Duration(seconds: 45));

const Song _testSong = Song(
  id: 'test-song',
  title: 'Test Song',
  artist: 'Test Artist',
  duration: Duration(minutes: 3),
);

const Song _secondSong = Song(
  id: 'second-song',
  title: 'Second Song',
  artist: 'Test Artist',
  duration: Duration(minutes: 4),
);

/// Deterministic stand-in for the network catalogue.
class _FakeMusicRepository implements MusicRepository {
  const _FakeMusicRepository();

  static const List<Song> _songs = <Song>[_testSong, _secondSong];

  @override
  Future<List<MediaShelf>> home() async {
    return const <MediaShelf>[MediaShelf(title: 'Quick picks', songs: _songs)];
  }

  @override
  Future<List<MediaShelf>> search(String query, MediaKind filter) async {
    if (filter == MediaKind.song) {
      return const <MediaShelf>[MediaShelf(title: 'Lagu', songs: _songs)];
    }
    return const <MediaShelf>[
      MediaShelf(
        title: 'Rekomendasi album',
        cards: <MediaCard>[
          MediaCard(
            id: 'MPREb_test',
            title: 'Test Album',
            kind: MediaKind.album,
            subtitle: 'Test Artist',
          ),
        ],
      ),
    ];
  }

  @override
  Future<BrowsePageData> browse(String browseId) async {
    return const BrowsePageData(
      id: 'MPREb_test',
      title: 'Test Album',
      subtitle: 'Test Artist · 2026',
      tracks: _songs,
    );
  }
}

void main() {
  group('widget shell', () {
    late LocalStore store;
    late FakePlaybackEngine engine;

    setUp(() async {
      store = await LocalStore.memory();
      engine = FakePlaybackEngine();
    });

    tearDown(() async {
      await engine.disposeEngine();
      await store.close();
    });

    Future<void> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWith((ref) => store),
            musicRepositoryProvider.overrideWith(
              (ref) => const _FakeMusicRepository(),
            ),
            playbackEngineProvider.overrideWith((ref) => engine),
          ],
          child: const HarmoniaApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'boots into the shell with four tabs',
      (WidgetTester tester) async {
        await pumpApp(tester);

        expect(find.text('HARMONIA'), findsOneWidget);
        expect(find.byType(GlassTabBar), findsOneWidget);
        expect(find.text('Beranda'), findsWidgets);
        expect(find.text('Cari'), findsOneWidget);
        expect(find.text('Pustaka'), findsWidgets);
        expect(find.text('Kamu'), findsWidgets);
      },
      timeout: _shortTimeout,
    );

    testWidgets(
      'playing a catalogue track reveals the mini player',
      (WidgetTester tester) async {
        await pumpApp(tester);

        expect(find.byIcon(AppIcons.pause), findsNothing);

        await tester.tap(find.text('Test Song'));
        await tester.pumpAndSettle();

        expect(find.text('Test Song'), findsWidgets);
        expect(find.byIcon(AppIcons.pause), findsOneWidget);
        expect(find.byIcon(AppIcons.next), findsOneWidget);
      },
      timeout: _shortTimeout,
    );

    testWidgets(
      'tapping a tab moves the bubble and shows that page',
      (WidgetTester tester) async {
        await pumpApp(tester);

        await tester.tap(find.text('Kamu'));
        await tester.pumpAndSettle();

        // The "Kamu" page shows the listener's stats.
        expect(find.text('Disukai'), findsOneWidget);
        expect(find.text('Playlist'), findsOneWidget);
      },
      timeout: _shortTimeout,
    );

    testWidgets(
      'searching shows live results after the debounce',
      (WidgetTester tester) async {
        await pumpApp(tester);

        await tester.tap(find.text('Cari'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'test');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        expect(find.text('Test Song'), findsWidgets);
        expect(find.text('Second Song'), findsWidgets);
      },
      timeout: _shortTimeout,
    );

    testWidgets(
      'opening an album from search shows its tracks',
      (WidgetTester tester) async {
        await pumpApp(tester);

        await tester.tap(find.text('Cari'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'test');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ChoiceChip, 'Album'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Test Album'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Test Album'));
        await tester.pumpAndSettle();

        expect(find.text('Putar semua'), findsOneWidget);
        expect(find.text('Test Artist · 2026'), findsOneWidget);
        expect(find.text('Second Song'), findsWidgets);
      },
      timeout: _shortTimeout,
    );
  });

  group('local store', () {
    late LocalStore store;

    setUp(() async {
      store = await LocalStore.memory();
    });

    tearDown(() async {
      await store.close();
    });

    test(
      'likes are persisted and streamed back',
      () async {
        expect(await store.isLiked(_testSong.id), isFalse);

        await store.setLiked(_testSong, liked: true);
        expect(await store.isLiked(_testSong.id), isTrue);

        final List<Song> liked = await store.watchLikedSongs().first;
        expect(liked.map((Song song) => song.id), contains(_testSong.id));

        await store.setLiked(_testSong, liked: false);
        expect(await store.isLiked(_testSong.id), isFalse);
      },
      timeout: _shortTimeout,
    );

    test(
      'play history keeps the most recent entries first',
      () async {
        await store.recordPlay(_testSong);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await store.recordPlay(_testSong.copyWith(id: 'second'));

        final List<Song> recent = await store.watchRecentlyPlayed().first;
        expect(recent.length, 2);
        expect(recent.first.id, 'second');

        await store.clearHistory();
        expect(await store.watchRecentlyPlayed().first, isEmpty);
      },
      timeout: _shortTimeout,
    );

    test(
      'playlists count their tracks',
      () async {
        final int id = await store.createPlaylist('Road trip');
        await store.addToPlaylist(id, _testSong);

        final List<PlaylistSummary> playlists = await store
            .watchPlaylists()
            .first;
        expect(playlists.single.name, 'Road trip');
        expect(playlists.single.trackCount, 1);

        final List<Song> tracks = await store.watchPlaylistSongs(id).first;
        expect(tracks.single.id, _testSong.id);
      },
      timeout: _shortTimeout,
    );

    test(
      'search history is de-duplicated and clearable',
      () async {
        await store.addSearchQuery('tulus');
        await store.addSearchQuery('tulus');
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await store.addSearchQuery('sheila on 7');

        expect(await store.watchSearchHistory().first, <String>[
          'sheila on 7',
          'tulus',
        ]);

        await store.removeSearchQuery('tulus');
        expect(await store.watchSearchHistory().first, <String>['sheila on 7']);

        await store.clearSearchHistory();
        expect(await store.watchSearchHistory().first, isEmpty);
      },
      timeout: _shortTimeout,
    );
  });
}
