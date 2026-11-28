import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';
import '../models/playlist.dart';
import '../models/song.dart';

/// Thin, typed facade over [AppDatabase] for the UI layer.
class LibraryRepository {
  const LibraryRepository(this._db);

  final AppDatabase _db;

  Stream<List<Song>> watchLikedSongs() => _db.watchLikedSongs();

  Stream<Set<String>> watchLikedIds() => _db.watchLikedIds();

  Future<bool> isLiked(String videoId) => _db.isLiked(videoId);

  Future<void> setLiked(Song song, {required bool liked}) =>
      _db.setLiked(song, liked: liked);

  Stream<List<Song>> watchRecentlyPlayed({int limit = 20}) =>
      _db.watchRecentlyPlayed(limit: limit);

  Future<void> recordPlay(Song song) => _db.recordPlay(song);

  Future<void> clearHistory() => _db.clearHistory();

  Stream<List<PlaylistSummary>> watchPlaylists() => _db.watchPlaylists();

  Future<int> createPlaylist(String name) => _db.createPlaylist(name);

  Future<void> deletePlaylist(int id) => _db.deletePlaylist(id);

  Stream<List<Song>> watchPlaylistSongs(int playlistId) =>
      _db.watchPlaylistSongs(playlistId);

  Future<void> addToPlaylist(int playlistId, Song song) =>
      _db.addToPlaylist(playlistId, song);

  Stream<List<String>> watchSearchHistory({int limit = 8}) =>
      _db.watchSearchHistory(limit: limit);

  Future<void> addSearchQuery(String query) => _db.addSearchQuery(query);

  Future<void> removeSearchQuery(String query) => _db.removeSearchQuery(query);

  Future<void> clearSearchHistory() => _db.clearSearchHistory();
}

final Provider<LibraryRepository> libraryRepositoryProvider =
    Provider<LibraryRepository>(
      (ref) => LibraryRepository(ref.watch(appDatabaseProvider)),
    );

// ---------------------------------------------------------------- streams

final StreamProvider<List<Song>> likedSongsProvider =
    StreamProvider<List<Song>>(
      (ref) => ref.watch(libraryRepositoryProvider).watchLikedSongs(),
    );

final StreamProvider<Set<String>> likedIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchLikedIds(),
);

final StreamProvider<List<Song>> recentlyPlayedProvider =
    StreamProvider<List<Song>>(
      (ref) => ref.watch(libraryRepositoryProvider).watchRecentlyPlayed(),
    );

final StreamProvider<List<PlaylistSummary>> playlistsProvider =
    StreamProvider<List<PlaylistSummary>>(
      (ref) => ref.watch(libraryRepositoryProvider).watchPlaylists(),
    );

final StreamProvider<List<String>> searchHistoryProvider =
    StreamProvider<List<String>>(
      (ref) => ref.watch(libraryRepositoryProvider).watchSearchHistory(),
    );
