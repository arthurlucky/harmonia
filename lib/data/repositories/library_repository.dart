import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/local_store.dart';
import '../db/store_provider.dart';
import '../models/playlist.dart';
import '../models/song.dart';

/// Thin, typed facade over [LocalStore] for the UI layer.
class LibraryRepository {
  const LibraryRepository(this._store);

  final LocalStore _store;

  Stream<List<Song>> watchLikedSongs() => _store.watchLikedSongs();

  Stream<Set<String>> watchLikedIds() => _store.watchLikedIds();

  Future<bool> isLiked(String videoId) => _store.isLiked(videoId);

  Future<void> setLiked(Song song, {required bool liked}) =>
      _store.setLiked(song, liked: liked);

  Stream<List<Song>> watchRecentlyPlayed({int limit = 20}) =>
      _store.watchRecentlyPlayed(limit: limit);

  Future<void> recordPlay(Song song) => _store.recordPlay(song);

  Future<void> clearHistory() => _store.clearHistory();

  Stream<List<PlaylistSummary>> watchPlaylists() => _store.watchPlaylists();

  Future<int> createPlaylist(String name) => _store.createPlaylist(name);

  Future<void> deletePlaylist(int id) => _store.deletePlaylist(id);

  Stream<List<Song>> watchPlaylistSongs(int playlistId) =>
      _store.watchPlaylistSongs(playlistId);

  Future<void> addToPlaylist(int playlistId, Song song) =>
      _store.addToPlaylist(playlistId, song);

  Future<int> addAllToPlaylist(int playlistId, List<Song> songs) =>
      _store.addAllToPlaylist(playlistId, songs);

  Future<int> importPlaylist(String name, List<Song> songs) =>
      _store.importPlaylist(name, songs);

  Future<void> renamePlaylist(int id, String name) =>
      _store.renamePlaylist(id, name);

  Future<List<Song>> playlistSongsOnce(int playlistId) =>
      _store.playlistSongsOnce(playlistId);

  Future<List<Song>> likedSongsOnce() => _store.likedSongsOnce();

  Stream<List<String>> watchSearchHistory({int limit = 8}) =>
      _store.watchSearchHistory(limit: limit);

  Future<void> addSearchQuery(String query) => _store.addSearchQuery(query);

  Future<void> removeSearchQuery(String query) => _store.removeSearchQuery(query);

  Future<void> clearSearchHistory() => _store.clearSearchHistory();
}

final Provider<LibraryRepository> libraryRepositoryProvider =
    Provider<LibraryRepository>(
      (ref) => LibraryRepository(ref.watch(localStoreProvider)),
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
