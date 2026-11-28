import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../models/playlist.dart';
import '../models/song.dart';

part 'app_database.g.dart';

/// Songs the user hearted. One row per video id.
class LikedSongs extends Table {
  TextColumn get videoId => text()();
  TextColumn get title => text()();
  TextColumn get artist => text()();
  TextColumn get album => text().nullable()();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  DateTimeColumn get likedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {videoId};
}

/// Append-only listening history, newest first.
class PlayHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get videoId => text()();
  TextColumn get title => text()();
  TextColumn get artist => text()();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  DateTimeColumn get playedAt => dateTime().withDefault(currentDateAndTime)();
}

/// User-created playlists that live only on this device.
class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class PlaylistItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get playlistId =>
      integer().references(Playlists, #id, onDelete: KeyAction.cascade)();
  TextColumn get videoId => text()();
  TextColumn get title => text()();
  TextColumn get artist => text()();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  IntColumn get position => integer().withDefault(const Constant(0))();
}

class SearchHistory extends Table {
  TextColumn get query => text()();
  DateTimeColumn get searchedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {query};
}

@DriftDatabase(
  tables: <Type>[
    LikedSongs,
    PlayHistory,
    Playlists,
    PlaylistItems,
    SearchHistory,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'harmonia'));

  /// Custom executor, used by tests with an in-memory database.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // ----------------------------------------------------------------- liked

  Stream<List<Song>> watchLikedSongs() {
    final query = select(likedSongs)
      ..orderBy([(t) => OrderingTerm.desc(t.likedAt)]);
    return query.watch().map(
      (rows) => rows.map(_songFromLikedRow).toList(growable: false),
    );
  }

  Stream<Set<String>> watchLikedIds() {
    return watchLikedSongs().map(
      (songs) => songs.map((song) => song.id).toSet(),
    );
  }

  Future<bool> isLiked(String videoId) async {
    final row =
        await (select(likedSongs)
              ..where((t) => t.videoId.equals(videoId))
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  Future<void> setLiked(Song song, {required bool liked}) async {
    if (!liked) {
      await (delete(
        likedSongs,
      )..where((t) => t.videoId.equals(song.id))).go();
      return;
    }
    await into(likedSongs).insertOnConflictUpdate(
      LikedSongsCompanion.insert(
        videoId: song.id,
        title: song.title,
        artist: song.artist,
        album: Value(song.album),
        thumbnailUrl: Value(song.thumbnailUrl),
        durationMs: Value(song.duration.inMilliseconds),
        likedAt: Value(DateTime.now()),
      ),
    );
  }

  // --------------------------------------------------------------- history

  Stream<List<Song>> watchRecentlyPlayed({int limit = 20}) {
    final query = select(playHistory)
      ..orderBy([(t) => OrderingTerm.desc(t.playedAt)])
      ..limit(limit);
    return query.watch().map(
      (rows) => rows.map(_songFromHistoryRow).toList(growable: false),
    );
  }

  Future<void> recordPlay(Song song) async {
    await into(playHistory).insert(
      PlayHistoryCompanion.insert(
        videoId: song.id,
        title: song.title,
        artist: song.artist,
        thumbnailUrl: Value(song.thumbnailUrl),
        durationMs: Value(song.duration.inMilliseconds),
        playedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> clearHistory() => delete(playHistory).go();

  // ------------------------------------------------------------- playlists

  Stream<List<PlaylistSummary>> watchPlaylists() {
    return select(playlists).watch().asyncMap((rows) async {
      final List<PlaylistSummary> result = <PlaylistSummary>[];
      for (final row in rows) {
        final items =
            await (select(
              playlistItems,
            )..where((t) => t.playlistId.equals(row.id))).get();
        result.add(
          PlaylistSummary(
            id: row.id,
            name: row.name,
            trackCount: items.length,
            createdAt: row.createdAt,
          ),
        );
      }
      return result;
    });
  }

  Future<int> createPlaylist(String name) {
    return into(playlists).insert(PlaylistsCompanion.insert(name: name.trim()));
  }

  Future<void> deletePlaylist(int id) {
    return (delete(playlists)..where((t) => t.id.equals(id))).go();
  }

  Stream<List<Song>> watchPlaylistSongs(int playlistId) {
    final query = select(playlistItems)
      ..where((t) => t.playlistId.equals(playlistId))
      ..orderBy([(t) => OrderingTerm.asc(t.position)]);
    return query.watch().map(
      (rows) => rows.map(_songFromPlaylistRow).toList(growable: false),
    );
  }

  Future<void> addToPlaylist(int playlistId, Song song) async {
    final existing =
        await (select(
          playlistItems,
        )..where((t) => t.playlistId.equals(playlistId))).get();
    await into(playlistItems).insert(
      PlaylistItemsCompanion.insert(
        playlistId: playlistId,
        videoId: song.id,
        title: song.title,
        artist: song.artist,
        thumbnailUrl: Value(song.thumbnailUrl),
        durationMs: Value(song.duration.inMilliseconds),
        position: Value(existing.length),
      ),
    );
  }

  // -------------------------------------------------------- search history

  Stream<List<String>> watchSearchHistory({int limit = 8}) {
    final query = select(searchHistory)
      ..orderBy([(t) => OrderingTerm.desc(t.searchedAt)])
      ..limit(limit);
    return query.watch().map(
      (rows) => rows.map((row) => row.query).toList(growable: false),
    );
  }

  Future<void> addSearchQuery(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) return;
    await into(searchHistory).insertOnConflictUpdate(
      SearchHistoryCompanion.insert(
        query: trimmed,
        searchedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> removeSearchQuery(String query) {
    return (delete(searchHistory)..where((t) => t.query.equals(query))).go();
  }

  Future<void> clearSearchHistory() => delete(searchHistory).go();

  // --------------------------------------------------------------- mapping

  Song _songFromLikedRow(LikedSong row) => Song(
    id: row.videoId,
    title: row.title,
    artist: row.artist,
    album: row.album,
    thumbnailUrl: row.thumbnailUrl,
    duration: Duration(milliseconds: row.durationMs),
  );

  Song _songFromHistoryRow(PlayHistoryData row) => Song(
    id: row.videoId,
    title: row.title,
    artist: row.artist,
    thumbnailUrl: row.thumbnailUrl,
    duration: Duration(milliseconds: row.durationMs),
  );

  Song _songFromPlaylistRow(PlaylistItem row) => Song(
    id: row.videoId,
    title: row.title,
    artist: row.artist,
    thumbnailUrl: row.thumbnailUrl,
    duration: Duration(milliseconds: row.durationMs),
  );
}
