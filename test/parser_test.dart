import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/data/models/media.dart';
import 'package:harmonia/data/models/song.dart';
import 'package:harmonia/data/sources/innertube_parser.dart';

Map<String, Object?> _fixture(String name) {
  final String raw = File('test/fixtures/$name').readAsStringSync();
  return (jsonDecode(raw) as Map<Object?, Object?>).cast<String, Object?>();
}

void main() {
  group('innertube parser', () {
    test('parses a song search shelf', () {
      final List<MediaShelf> shelves = parseSearch(
        _fixture('search_songs.json'),
        MediaKind.song,
      );

      expect(shelves, isNotEmpty);
      final List<Song> songs = shelves.expand((MediaShelf s) => s.songs).toList();
      expect(songs, isNotEmpty);
      expect(songs.first.id, '5F28ye50-Kc');
      expect(songs.first.title, 'Teh Hijau');
      expect(songs.first.artist, 'Tulus');
      expect(songs.first.album, 'Teh Hijau');
      expect(songs.first.duration, const Duration(minutes: 3, seconds: 33));
      expect(songs.first.thumbnailUrl, startsWith('https://'));
    });

    test('parses an album page', () {
      final BrowsePageData page = parseBrowse(
        _fixture('browse_album.json'),
        'MPREb_7FNmIeIV9kf',
      );

      expect(page.title, 'Manusia');
      expect(page.subtitle, contains('Tulus'));
      expect(page.tracks.length, 3);
      expect(page.tracks.first.title, 'Tujuh Belas');
      expect(page.tracks.first.artist, 'Tulus');
      expect(page.tracks.first.album, 'Manusia');
      expect(page.tracks.first.duration, const Duration(minutes: 4, seconds: 15));
      expect(page.imageUrl, isNotNull);
    });

    test('parses the home feed into songs and cards', () {
      final List<MediaShelf> shelves = parseHome(_fixture('home.json'));

      expect(shelves, isNotEmpty);
      expect(shelves.first.title, 'Quick picks');
      expect(shelves.first.songs, isNotEmpty);

      final Iterable<MediaShelf> withCards = shelves.where(
        (MediaShelf shelf) => shelf.cards.isNotEmpty,
      );
      expect(withCards, isNotEmpty);
      expect(withCards.first.cards.first.id, isNotEmpty);
    });

    test('reads both plain and run-based text nodes', () {
      expect(textOf(<String, Object?>{'simpleText': 'halo'}), 'halo');
      expect(
        textOf(<String, Object?>{
          'runs': <Object?>[
            <String, Object?>{'text': 'ha'},
            <String, Object?>{'text': 'lo'},
          ],
        }),
        'halo',
      );
    });

    test('parses durations with and without hours', () {
      expect(parseDuration('3:33'), const Duration(minutes: 3, seconds: 33));
      expect(
        parseDuration('1:02:03'),
        const Duration(hours: 1, minutes: 2, seconds: 3),
      );
      expect(parseDuration('Album'), isNull);
      expect(parseDuration('2026'), isNull);
    });
  });
}
