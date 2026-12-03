import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/data/models/song.dart';
import 'package:harmonia/data/transfer/playlist_csv.dart';

void main() {
  group('PlaylistCsv.parse', () {
    test('reads Exportify (Spotify) columns', () {
      const String csv =
          'Track URI,Track Name,Album Name,Artist Name(s),Release Date,'
          'Duration (ms)\n'
          'spotify:track:1,Hati-Hati di Jalan,Gajah,Tulus,2022,246000\n'
          '"spotify:track:2","Song, With Comma",Alb,"A; B",2020,180000\n';

      final CsvImportData data = PlaylistCsv.parse(csv);

      expect(data.headerFound, isTrue);
      expect(data.rows, hasLength(2));
      expect(data.rows[0].title, 'Hati-Hati di Jalan');
      expect(data.rows[0].artist, 'Tulus');
      expect(data.rows[0].album, 'Gajah');
      expect(data.rows[0].durationMs, 246000);
      expect(data.rows[1].title, 'Song, With Comma');
      expect(data.rows[1].artist, 'A; B');
    });

    test('reads TuneMyMusic columns and groups by playlist', () {
      const String csv =
          'Track name,Artist name,Album,Playlist name,Type,ISRC\n'
          'Blinding Lights,The Weeknd,After Hours,Gym,Spotify,USUG11904206\n'
          'Starboy,The Weeknd,Starboy,Chill,Spotify,USUG11601892\n'
          'Save Your Tears,The Weeknd,After Hours,Gym,Spotify,USUG12000001\n';

      final CsvImportData data = PlaylistCsv.parse(csv);

      expect(data.rows, hasLength(3));
      expect(data.playlists, <String>['Gym', 'Chill']);
      expect(data.rows[0].playlist, 'Gym');
      expect(data.rows[1].playlist, 'Chill');
    });

    test('detects a semicolon delimiter and mixed duration formats', () {
      const String csv =
          'Title;Artist;Duration\nSong A;Band;3:45\nSong B;Band;215\n';

      final CsvImportData data = PlaylistCsv.parse(csv);

      expect(data.rows, hasLength(2));
      expect(data.rows[0].title, 'Song A');
      expect(data.rows[0].durationMs, 225000);
      expect(data.rows[1].durationMs, 215000);
    });

    test('takes the video id from a Video ID column or a URL', () {
      final CsvImportData byId = PlaylistCsv.parse(
        'Video ID,Title\ndQw4w9WgXcQ,Never Gonna Give You Up\n',
      );
      expect(byId.rows.single.videoId, 'dQw4w9WgXcQ');

      final CsvImportData byUrl = PlaylistCsv.parse(
        'URL,Title\n'
        'https://music.youtube.com/watch?v=dQw4w9WgXcQ&list=abc,Song\n',
      );
      expect(byUrl.rows.single.videoId, 'dQw4w9WgXcQ');
    });

    test('treats a file without a header as title, artist', () {
      final CsvImportData data = PlaylistCsv.parse(
        'Song One,Artist One\nSong Two,Artist Two\n',
      );

      expect(data.headerFound, isFalse);
      expect(data.rows, hasLength(2));
      expect(data.rows[0].title, 'Song One');
      expect(data.rows[0].artist, 'Artist One');
    });

    test('copes with a BOM and CRLF line endings', () {
      final CsvImportData data = PlaylistCsv.parse(
        '\uFEFFTitle,Artist\r\nA,B\r\nC,D\r\n',
      );

      expect(data.headerFound, isTrue);
      expect(data.rows.map((ImportRow r) => r.title), <String>['A', 'C']);
    });

    test('returns nothing for an empty file', () {
      expect(PlaylistCsv.parse('').rows, isEmpty);
      expect(PlaylistCsv.parse('\n\n').rows, isEmpty);
    });
  });

  group('PlaylistCsv.parseTable', () {
    test('keeps newlines and doubled quotes inside quoted fields', () {
      final List<List<String>> table = PlaylistCsv.parseTable(
        'a,b\n"x\ny","say ""hi"""\n',
      );

      expect(table, hasLength(2));
      expect(table[1][0], 'x\ny');
      expect(table[1][1], 'say "hi"');
    });
  });

  group('PlaylistCsv.export', () {
    test('round-trips through parse with exact ids', () {
      const Song song = Song(
        id: 'abc12345678',
        title: 'Say "Hi", ok',
        artist: 'Band',
        album: 'Album',
        duration: Duration(seconds: 200),
      );

      final String csv = PlaylistCsv.export(<Song>[song], playlistName: 'Mix');
      final CsvImportData data = PlaylistCsv.parse(csv);

      expect(csv.startsWith('\uFEFF'), isTrue);
      expect(data.rows, hasLength(1));
      final ImportRow row = data.rows.single;
      expect(row.title, 'Say "Hi", ok');
      expect(row.artist, 'Band');
      expect(row.album, 'Album');
      expect(row.durationMs, 200000);
      expect(row.videoId, 'abc12345678');
      expect(row.playlist, 'Mix');
    });

    test('exportMany tells playlists apart', () {
      const Song a = Song(
        id: 'aaaaaaaaaaa',
        title: 'A',
        artist: 'X',
        duration: Duration(seconds: 10),
      );
      const Song b = Song(
        id: 'bbbbbbbbbbb',
        title: 'B',
        artist: 'Y',
        duration: Duration(seconds: 20),
      );

      final CsvImportData data = PlaylistCsv.parse(
        PlaylistCsv.exportMany(<String, List<Song>>{
          'One': <Song>[a],
          'Two': <Song>[b],
        }),
      );

      expect(data.playlists, <String>['One', 'Two']);
      expect(data.rows.map((ImportRow r) => r.videoId), <String?>[
        'aaaaaaaaaaa',
        'bbbbbbbbbbb',
      ]);
    });
  });

  group('PlaylistCsv.videoIdFromUrl', () {
    test('understands watch, short and share links', () {
      expect(
        PlaylistCsv.videoIdFromUrl('https://youtu.be/dQw4w9WgXcQ?t=3'),
        'dQw4w9WgXcQ',
      );
      expect(
        PlaylistCsv.videoIdFromUrl('https://www.youtube.com/shorts/dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
      expect(
        PlaylistCsv.videoIdFromUrl(
          'https://music.youtube.com/watch?v=dQw4w9WgXcQ',
        ),
        'dQw4w9WgXcQ',
      );
      expect(PlaylistCsv.videoIdFromUrl('not a link'), isNull);
    });
  });
}
