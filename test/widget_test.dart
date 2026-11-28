import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/app/app.dart';
import 'package:harmonia/data/db/local_store.dart';
import 'package:harmonia/data/db/store_provider.dart';
import 'package:harmonia/data/models/playlist.dart';
import 'package:harmonia/data/models/song.dart';

const Timeout _shortTimeout = Timeout(Duration(seconds: 45));

const Song _testSong = Song(
  id: 'test-song',
  title: 'Test Song',
  artist: 'Test Artist',
  duration: Duration(minutes: 3),
);

void main() {
  group('widget shell', () {
    late LocalStore store;

    setUp(() async {
      store = await LocalStore.memory();
    });

    tearDown(() async {
      await store.close();
    });

    Future<void> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [localStoreProvider.overrideWith((ref) => store)],
          child: const HarmoniaApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'boots into the shell with three tabs',
      (WidgetTester tester) async {
        await pumpApp(tester);

        expect(find.text('HARMONIA'), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Cari'), findsOneWidget);
        expect(find.text('Library'), findsWidgets);
      },
      timeout: _shortTimeout,
    );

    testWidgets(
      'playing a demo track reveals the mini player',
      (WidgetTester tester) async {
        await pumpApp(tester);

        expect(find.byIcon(Icons.close_rounded), findsNothing);

        await tester.tap(find.text('Golden Hour'));
        await tester.pumpAndSettle();

        // The track appears in the mini player as well as in the demo list.
        expect(find.text('Golden Hour'), findsWidgets);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
        expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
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
