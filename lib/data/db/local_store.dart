import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast/sembast_memory.dart';

import '../models/playlist.dart';
import '../models/song.dart';

/// On-device storage for the library.
///
/// Backed by sembast: reactive queries, no code generation. Every collection is
/// exposed as a stream so the UI can stay in sync with writes.
class LocalStore {
  LocalStore(this._db);

  final Database _db;

  static final StoreRef<String, Map<String, Object?>> _liked =
      StoreRef<String, Map<String, Object?>>('liked_songs');
  static final StoreRef<int, Map<String, Object?>> _history =
      StoreRef<int, Map<String, Object?>>('play_history');
  static final StoreRef<int, Map<String, Object?>> _playlists =
      StoreRef<int, Map<String, Object?>>('playlists');
  static final StoreRef<int, Map<String, Object?>> _playlistItems =
      StoreRef<int, Map<String, Object?>>('playlist_items');
  static final StoreRef<String, Map<String, Object?>> _search =
      StoreRef<String, Map<String, Object?>>('search_history');
  static final StoreRef<String, Map<String, Object?>> _prefs =
      StoreRef<String, Map<String, Object?>>('preferences');
  static final StoreRef<String, Map<String, Object?>> _customLyrics =
      StoreRef<String, Map<String, Object?>>('custom_lyrics');

  /// Opens (or creates) the database inside the app documents directory.
  static Future<LocalStore> open({String fileName = 'harmonia.db'}) async {
    final directory = await getApplicationDocumentsDirectory();
    await directory.create(recursive: true);
    final Database db = await databaseFactoryIo.openDatabase(
      p.join(directory.path, fileName),
    );
    return LocalStore(db);
  }

  static int _memoryInstances = 0;

  /// In-memory database, used by tests.
  ///
  /// Each call gets its own database name, because the in-memory factory
  /// returns the same instance for the same name.
  static Future<LocalStore> memory() async {
    _memoryInstances++;
    return LocalStore(
      await databaseFactoryMemory.openDatabase(
        'harmonia_test_$_memoryInstances.db',
      ),
    );
  }

  Future<void> close() => _db.close();

  // ----------------------------------------------------------------- liked

  Stream<List<Song>> watchLikedSongs() {
    final QueryRef<String, Map<String, Object?>> query = _liked.query(
      finder: Finder(
        sortOrders: <SortOrder>[SortOrder('likedAt', false)],
      ),
    );
    return query.onSnapshots(_db).map(
      (snapshots) => snapshots
          .map((record) => Song.fromMap(record.value))
          .toList(growable: false),
    );
  }

  Stream<Set<String>> watchLikedIds() {
    return watchLikedSongs().map(
      (songs) => songs.map((song) => song.id).toSet(),
    );
  }

  Future<bool> isLiked(String videoId) => _liked.record(videoId).exists(_db);

  /// One-shot read of every liked song, newest first (used by CSV export).
  Future<List<Song>> likedSongsOnce() async {
    final List<RecordSnapshot<String, Map<String, Object?>>> snapshots =
        await _liked.query(
          finder: Finder(sortOrders: <SortOrder>[SortOrder('likedAt', false)]),
        ).getSnapshots(_db);
    return snapshots
        .map((RecordSnapshot<String, Map<String, Object?>> r) => Song.fromMap(r.value))
        .toList(growable: false);
  }

  Future<void> setLiked(Song song, {required bool liked}) async {
    final RecordRef<String, Map<String, Object?>> record = _liked.record(
      song.id,
    );
    if (!liked) {
      await record.delete(_db);
      return;
    }
    await record.put(_db, <String, Object?>{
      ...song.toMap(),
      'likedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  // --------------------------------------------------------------- history

  Stream<List<Song>> watchRecentlyPlayed({int limit = 20}) {
    final QueryRef<int, Map<String, Object?>> query = _history.query(
      finder: Finder(
        sortOrders: <SortOrder>[SortOrder('playedAt', false)],
        limit: limit,
      ),
    );
    return query.onSnapshots(_db).map(
      (snapshots) => snapshots
          .map((record) => Song.fromMap(record.value))
          .toList(growable: false),
    );
  }

  Future<void> recordPlay(Song song) async {
    await _history.add(_db, <String, Object?>{
      ...song.toMap(),
      'playedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> clearHistory() => _history.delete(_db);

  // ------------------------------------------------------------- playlists

  Stream<List<PlaylistSummary>> watchPlaylists() {
    final QueryRef<int, Map<String, Object?>> query = _playlists.query(
      finder: Finder(
        sortOrders: <SortOrder>[SortOrder('createdAt', false)],
      ),
    );
    return query.onSnapshots(_db).asyncMap((snapshots) async {
      final List<PlaylistSummary> result = <PlaylistSummary>[];
      for (final record in snapshots) {
        final int count = await _playlistItems.count(
          _db,
          filter: Filter.equals('playlistId', record.key),
        );
        result.add(
          PlaylistSummary(
            id: record.key,
            name: record.value['name'] as String? ?? 'Playlist',
            trackCount: count,
            createdAt:
                DateTime.tryParse(
                  record.value['createdAt'] as String? ?? '',
                ) ??
                DateTime.fromMillisecondsSinceEpoch(0),
          ),
        );
      }
      return result;
    });
  }

  Future<int> createPlaylist(String name) {
    return _playlists.add(_db, <String, Object?>{
      'name': name.trim(),
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> deletePlaylist(int id) async {
    final List<RecordSnapshot<int, Map<String, Object?>>> items =
        await _playlistItems.find(
          _db,
          finder: Finder(filter: Filter.equals('playlistId', id)),
        );
    for (final RecordSnapshot<int, Map<String, Object?>> item in items) {
      await _playlistItems.record(item.key).delete(_db);
    }
    await _playlists.record(id).delete(_db);
  }

  Stream<List<Song>> watchPlaylistSongs(int playlistId) {
    final QueryRef<int, Map<String, Object?>> query = _playlistItems.query(
      finder: Finder(
        filter: Filter.equals('playlistId', playlistId),
        sortOrders: <SortOrder>[SortOrder('position')],
      ),
    );
    return query.onSnapshots(_db).map(
      (snapshots) => snapshots
          .map((record) => Song.fromMap(record.value))
          .toList(growable: false),
    );
  }

  /// One-shot read of a playlist's tracks in order.
  Future<List<Song>> playlistSongsOnce(int playlistId) async {
    final List<RecordSnapshot<int, Map<String, Object?>>> snapshots =
        await _playlistItems.find(
          _db,
          finder: Finder(
            filter: Filter.equals('playlistId', playlistId),
            sortOrders: <SortOrder>[SortOrder('position')],
          ),
        );
    return snapshots
        .map((RecordSnapshot<int, Map<String, Object?>> r) => Song.fromMap(r.value))
        .toList(growable: false);
  }

  Future<void> renamePlaylist(int id, String name) async {
    final String trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await _playlists.record(id).update(_db, <String, Object?>{'name': trimmed});
  }

  /// Creates a playlist and fills it in a single transaction, so an import of
  /// hundreds of tracks produces one stream update instead of hundreds.
  Future<int> importPlaylist(String name, List<Song> songs) {
    return _db.transaction((Transaction txn) async {
      final int id = await _playlists.add(txn, <String, Object?>{
        'name': name.trim().isEmpty ? 'Playlist impor' : name.trim(),
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
      int position = 0;
      final Set<String> seen = <String>{};
      for (final Song song in songs) {
        if (!seen.add(song.id)) continue;
        await _playlistItems.add(txn, <String, Object?>{
          ...song.toMap(),
          'playlistId': id,
          'position': position++,
        });
      }
      return id;
    });
  }

  /// Appends [songs] to an existing playlist, skipping tracks already in it.
  Future<int> addAllToPlaylist(int playlistId, List<Song> songs) async {
    final List<Song> existing = await playlistSongsOnce(playlistId);
    final Set<String> seen = existing.map((Song s) => s.id).toSet();
    int position = existing.length;
    int added = 0;
    for (final Song song in songs) {
      if (!seen.add(song.id)) continue;
      await _playlistItems.add(_db, <String, Object?>{
        ...song.toMap(),
        'playlistId': playlistId,
        'position': position++,
      });
      added++;
    }
    return added;
  }

  Future<void> addToPlaylist(int playlistId, Song song) async {
    final int count =
        (await _playlistItems.find(
          _db,
          finder: Finder(filter: Filter.equals('playlistId', playlistId)),
        )).length;
    await _playlistItems.add(_db, <String, Object?>{
      ...song.toMap(),
      'playlistId': playlistId,
      'position': count,
    });
  }

  // -------------------------------------------------------- search history

  Stream<List<String>> watchSearchHistory({int limit = 8}) {
    final QueryRef<String, Map<String, Object?>> query = _search.query(
      finder: Finder(
        sortOrders: <SortOrder>[SortOrder('searchedAt', false)],
        limit: limit,
      ),
    );
    return query.onSnapshots(_db).map(
      (snapshots) => snapshots
          .map((record) => record.key)
          .toList(growable: false),
    );
  }

  Future<void> addSearchQuery(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) return;
    await _search.record(trimmed).put(_db, <String, Object?>{
      'searchedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> removeSearchQuery(String query) {
    return _search.record(query).delete(_db);
  }

  Future<void> clearSearchHistory() => _search.delete(_db);

  // ----------------------------------------------------------- custom lyrics

  /// The user's own lyrics for [videoId] (LRC or plain text), if any.
  Future<String?> readCustomLyrics(String videoId) async {
    final Map<String, Object?>? value = await _customLyrics
        .record(videoId)
        .get(_db);
    return value?['text'] as String?;
  }

  Future<void> writeCustomLyrics(String videoId, String text) {
    return _customLyrics.record(videoId).put(_db, <String, Object?>{
      'text': text,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> deleteCustomLyrics(String videoId) =>
      _customLyrics.record(videoId).delete(_db);

  // ------------------------------------------------------------- preferences

  Stream<Map<String, Object?>> watchSettings() {
    return _prefs.record('app').onSnapshot(_db).map((snapshot) {
      if (snapshot == null) return <String, Object?>{};
      return (snapshot.value).cast<String, Object?>();
    });
  }

  Future<Map<String, Object?>> readSettings() async {
    final snapshot = await _prefs.record('app').get(_db);
    if (snapshot == null) return <String, Object?>{};
    return (snapshot.cast<String, Object?>());
  }

  Future<void> writeSetting(Map<String, Object?> values) =>
      _prefs.record('app').put(_db, values);
}
