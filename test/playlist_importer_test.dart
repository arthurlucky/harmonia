import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/data/models/media.dart';
import 'package:harmonia/data/models/song.dart';
import 'package:harmonia/data/repositories/music_repository.dart';
import 'package:harmonia/data/transfer/playlist_csv.dart';
import 'package:harmonia/data/transfer/playlist_importer.dart';

const Song _exact = Song(
  id: 'exactmatch1',
  title: 'Blinding Lights',
  artist: 'The Weeknd',
  duration: Duration(minutes: 3, seconds: 20),
);
const Song _cover = Song(
  id: 'coverversio',
  title: 'Blinding Lights (Piano Cover)',
  artist: 'Someone Else',
  duration: Duration(minutes: 2, seconds: 10),
);
const Song _unrelated = Song(
  id: 'unrelated11',
  title: 'Completely Different',
  artist: 'Nobody',
  duration: Duration(minutes: 5),
);

/// Answers every search with a fixed song list and counts the calls.
class _StubMusic implements MusicRepository {
  _StubMusic(this._songs);

  final List<Song> _songs;
  int searches = 0;

  @override
  Future<List<MediaShelf>> home() async => const <MediaShelf>[];

  @override
  Future<List<MediaShelf>> search(String query, MediaKind filter) async {
    searches++;
    return <MediaShelf>[MediaShelf(title: 'Lagu', songs: _songs)];
  }

  @override
  Future<BrowsePageData> browse(String browseId) =>
      throw UnimplementedError();
}

void main() {
  group('PlaylistImporter.pickBest', () {
    test('prefers the exact title and artist', () {
      const ImportRow row = ImportRow(
        title: 'Blinding Lights',
        artist: 'The Weeknd',
        durationMs: 200000,
      );

      final Song? best = PlaylistImporter.pickBest(row, const <Song>[
        _cover,
        _exact,
        _unrelated,
      ]);

      expect(best?.id, _exact.id);
    });

    test('rejects results that are not close enough', () {
      const ImportRow row = ImportRow(
        title: 'Blinding Lights',
        artist: 'The Weeknd',
      );

      expect(
        PlaylistImporter.pickBest(row, const <Song>[_unrelated]),
        isNull,
      );
    });

    test('does not penalise a missing artist column', () {
      const ImportRow row = ImportRow(title: 'Blinding Lights', artist: '');

      final Song? best = PlaylistImporter.pickBest(row, const <Song>[_exact]);

      expect(best?.id, _exact.id);
    });
  });

  group('PlaylistImporter.run', () {
    test('rows with a video id skip the search', () async {
      final _StubMusic music = _StubMusic(const <Song>[_exact]);
      final PlaylistImporter importer = PlaylistImporter(music);

      final ImportOutcome outcome = await importer.run(const <ImportRow>[
        ImportRow(title: 'Known', artist: 'Band', videoId: 'dQw4w9WgXcQ'),
      ]);

      expect(music.searches, 0);
      expect(outcome.songs.single.id, 'dQw4w9WgXcQ');
      expect(outcome.unmatched, isEmpty);
    });

    test('matches by search and reports what it could not find', () async {
      final PlaylistImporter importer = PlaylistImporter(
        _StubMusic(const <Song>[_exact]),
      );
      final List<ImportProgress> progress = <ImportProgress>[];

      final ImportOutcome outcome = await importer.run(
        const <ImportRow>[
          ImportRow(title: 'Blinding Lights', artist: 'The Weeknd'),
          ImportRow(title: 'Zzzz Unknown Song', artist: 'Ghost Band'),
        ],
        onProgress: progress.add,
      );

      expect(outcome.songs.map((Song s) => s.id), <String>[_exact.id]);
      expect(outcome.unmatched.single.title, 'Zzzz Unknown Song');
      expect(progress.last.processed, 2);
      expect(progress.last.matched, 1);
      expect(progress.last.fraction, 1);
    });

    test('stops early when cancelled', () async {
      final PlaylistImporter importer = PlaylistImporter(
        _StubMusic(const <Song>[_exact]),
        concurrency: 1,
      );

      final ImportOutcome outcome = await importer.run(
        const <ImportRow>[
          ImportRow(title: 'Blinding Lights', artist: 'The Weeknd'),
          ImportRow(title: 'Blinding Lights', artist: 'The Weeknd'),
        ],
        isCancelled: () => true,
      );

      expect(outcome.cancelled, isTrue);
      expect(outcome.songs, isEmpty);
      expect(outcome.unmatched, isEmpty);
    });
  });
}
