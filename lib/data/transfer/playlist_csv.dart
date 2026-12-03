import '../models/song.dart';

/// One track read from a CSV file, before it is matched to a catalogue song.
class ImportRow {
  const ImportRow({
    required this.title,
    required this.artist,
    this.album = '',
    this.durationMs = 0,
    this.videoId,
    this.playlist = '',
  });

  final String title;
  final String artist;
  final String album;
  final int durationMs;

  /// Present when the file already identifies the exact YouTube video, which
  /// skips the catalogue search.
  final String? videoId;

  /// Playlist the row belongs to, for files holding several playlists.
  final String playlist;

  String get label => artist.isEmpty ? title : '$title — $artist';
}

/// The result of reading a CSV file.
class CsvImportData {
  const CsvImportData({
    required this.rows,
    required this.detectedColumns,
    required this.headerFound,
  });

  final List<ImportRow> rows;

  /// Human-readable names of the columns that were recognised.
  final List<String> detectedColumns;
  final bool headerFound;

  /// Distinct playlist names, in file order. Empty when the file has no
  /// playlist column.
  List<String> get playlists {
    final List<String> names = <String>[];
    for (final ImportRow row in rows) {
      if (row.playlist.isEmpty || names.contains(row.playlist)) continue;
      names.add(row.playlist);
    }
    return names;
  }
}

/// Reads and writes playlists as CSV.
///
/// Export uses Exportify-style column names plus `Video ID` and `URL`, so a
/// file written here re-imports with exact matches. Import recognises the
/// column names used by Spotify (Exportify), TuneMyMusic, Soundiiz, Apple
/// Music exports, and YouTube Music / Google Takeout files.
abstract final class PlaylistCsv {
  static const List<String> header = <String>[
    'Track Name',
    'Artist Name(s)',
    'Album Name',
    'Duration (ms)',
    'Video ID',
    'URL',
    'Playlist Name',
  ];

  // ---------------------------------------------------------------- export

  /// A single playlist as CSV text, with a UTF-8 BOM so Excel reads accents.
  static String export(List<Song> songs, {String playlistName = ''}) {
    return exportMany(<String, List<Song>>{playlistName: songs});
  }

  /// Several playlists in one file, told apart by the `Playlist Name` column.
  static String exportMany(Map<String, List<Song>> playlists) {
    final StringBuffer out = StringBuffer('\uFEFF');
    out.write('${header.map(_escape).join(',')}\r\n');
    playlists.forEach((String name, List<Song> songs) {
      for (final Song song in songs) {
        out.write(
          <String>[
            song.title,
            song.artist,
            song.album ?? '',
            '${song.duration.inMilliseconds}',
            song.id,
            'https://music.youtube.com/watch?v=${song.id}',
            name,
          ].map(_escape).join(','),
        );
        out.write('\r\n');
      }
    });
    return out.toString();
  }

  static String _escape(String field) {
    final bool needsQuotes =
        field.contains(',') ||
        field.contains('"') ||
        field.contains('\n') ||
        field.contains('\r');
    if (!needsQuotes) return field;
    return '"${field.replaceAll('"', '""')}"';
  }

  // ---------------------------------------------------------------- import

  /// Reads [text] into rows, working out the columns from the header line.
  static CsvImportData parse(String text) {
    final List<List<String>> table = parseTable(text);
    if (table.isEmpty) {
      return const CsvImportData(
        rows: <ImportRow>[],
        detectedColumns: <String>[],
        headerFound: false,
      );
    }

    final List<String> head = table.first.map(_normalise).toList();
    final Map<_Col, int> columns = _mapColumns(head);
    final bool headerFound =
        columns.containsKey(_Col.title) || columns.containsKey(_Col.videoId) ||
        columns.containsKey(_Col.url);

    final List<List<String>> body = headerFound ? table.sublist(1) : table;
    if (!headerFound) {
      columns
        ..clear()
        ..[_Col.title] = 0;
      if (table.first.length > 1) columns[_Col.artist] = 1;
    }

    String cell(List<String> row, _Col col) {
      final int? index = columns[col];
      if (index == null || index >= row.length) return '';
      return row[index].trim();
    }

    final List<ImportRow> rows = <ImportRow>[];
    for (final List<String> row in body) {
      String? videoId;
      final String idCell = cell(row, _Col.videoId);
      if (_idPattern.hasMatch(idCell)) {
        videoId = idCell;
      } else {
        videoId = videoIdFromUrl(cell(row, _Col.url)) ?? videoIdFromUrl(idCell);
      }

      final String title = cell(row, _Col.title);
      if (title.isEmpty && videoId == null) continue;

      int durationMs = int.tryParse(cell(row, _Col.durationMs)) ?? 0;
      if (durationMs == 0) {
        durationMs = _parseDuration(cell(row, _Col.duration));
      }

      rows.add(
        ImportRow(
          title: title,
          artist: cell(row, _Col.artist),
          album: cell(row, _Col.album),
          durationMs: durationMs,
          videoId: videoId,
          playlist: cell(row, _Col.playlist),
        ),
      );
    }

    return CsvImportData(
      rows: rows,
      detectedColumns: <String>[
        for (final MapEntry<_Col, int> entry in columns.entries)
          _Col.label(entry.key),
      ],
      headerFound: headerFound,
    );
  }

  static final RegExp _idPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _urlPattern = RegExp(
    r'(?:youtu\.be/|[?&]v=|/shorts/|/embed/)([A-Za-z0-9_-]{11})',
  );

  /// The YouTube video id inside [text] (a watch / share / music URL).
  static String? videoIdFromUrl(String text) {
    final RegExpMatch? match = _urlPattern.firstMatch(text);
    return match?.group(1);
  }

  static int _parseDuration(String raw) {
    final String value = raw.trim();
    if (value.isEmpty) return 0;
    if (value.contains(':')) {
      final List<int> parts = <int>[];
      for (final String piece in value.split(':')) {
        final int? n = int.tryParse(piece.trim());
        if (n == null) return 0;
        parts.add(n);
      }
      int seconds = 0;
      for (final int part in parts) {
        seconds = seconds * 60 + part;
      }
      return seconds * 1000;
    }
    final double? n = double.tryParse(value);
    if (n == null) return 0;
    // Spotify-style exports store milliseconds; others store seconds.
    return n > 10000 ? n.round() : (n * 1000).round();
  }

  static String _normalise(String header) => header
      .replaceAll('\uFEFF', '')
      .replaceAll('"', '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ');

  static Map<_Col, int> _mapColumns(List<String> head) {
    final Map<_Col, int> found = <_Col, int>{};
    for (final _Col col in _Col.values) {
      for (final String alias in col.aliases) {
        final int index = head.indexOf(alias);
        if (index >= 0) {
          found[col] = index;
          break;
        }
      }
    }
    return found;
  }

  // ----------------------------------------------------------- CSV parsing

  /// RFC 4180 parser: quoted fields, doubled quotes, CRLF or LF, and a
  /// delimiter guessed from the first line (comma, semicolon or tab).
  static List<List<String>> parseTable(String input) {
    String text = input;
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final String delimiter = _detectDelimiter(text);

    final List<List<String>> rows = <List<String>>[];
    List<String> row = <String>[];
    final StringBuffer field = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < text.length; i++) {
      final String c = text[i];
      if (inQuotes) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(c);
        }
      } else if (c == '"') {
        inQuotes = true;
      } else if (c == delimiter) {
        row.add(field.toString());
        field.clear();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(field.toString());
        field.clear();
        rows.add(row);
        row = <String>[];
      } else {
        field.write(c);
      }
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(row);
    }
    return rows
        .where((List<String> r) => r.any((String f) => f.trim().isNotEmpty))
        .toList();
  }

  static String _detectDelimiter(String text) {
    const List<String> candidates = <String>[',', ';', '\t'];
    final Map<String, int> counts = <String, int>{
      for (final String c in candidates) c: 0,
    };
    bool inQuotes = false;
    for (int i = 0; i < text.length; i++) {
      final String c = text[i];
      if (c == '"') {
        inQuotes = !inQuotes;
      } else if (!inQuotes) {
        if (c == '\n' || c == '\r') break;
        if (counts.containsKey(c)) counts[c] = counts[c]! + 1;
      }
    }
    String best = ',';
    int bestCount = 0;
    for (final String c in candidates) {
      if (counts[c]! > bestCount) {
        best = c;
        bestCount = counts[c]!;
      }
    }
    return best;
  }
}

/// The columns an import file can provide, with the header names each is
/// known by across music services (lower-case, in priority order).
enum _Col {
  title(<String>[
    'track name',
    'title',
    'song title',
    'song name',
    'song',
    'track title',
    'track',
    'judul',
    'nama lagu',
    'lagu',
    'name',
  ]),
  artist(<String>[
    'artist name(s)',
    'artist name',
    'artist names',
    'artist name 1',
    'artists',
    'artist',
    'performer',
    'penyanyi',
    'artis',
    'album artist name(s)',
  ]),
  album(<String>['album name', 'album title', 'album name(s)', 'album']),
  durationMs(<String>['duration (ms)', 'duration_ms', 'duration ms', 'duration(ms)']),
  duration(<String>['duration', 'length', 'durasi', 'time']),
  videoId(<String>[
    'video id',
    'videoid',
    'video_id',
    'youtube id',
    'youtube video id',
  ]),
  url(<String>[
    'url',
    'song url',
    'track url',
    'youtube url',
    'video url',
    'video link',
    'link',
  ]),
  playlist(<String>[
    'playlist name',
    'playlist title',
    'nama playlist',
    'playlist',
  ]);

  const _Col(this.aliases);

  final List<String> aliases;

  static String label(_Col col) => switch (col) {
    _Col.title => 'Judul',
    _Col.artist => 'Artis',
    _Col.album => 'Album',
    _Col.durationMs => 'Durasi',
    _Col.duration => 'Durasi',
    _Col.videoId => 'Video ID',
    _Col.url => 'URL',
    _Col.playlist => 'Playlist',
  };
}
