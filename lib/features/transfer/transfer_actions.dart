import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/playlist.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/transfer/playlist_csv.dart';
import '../../platform/system_bridge.dart';

/// A file name that is safe on Android's file picker.
String safeFileName(String name) {
  final String cleaned = name
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '_')
      .replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.isEmpty ? 'playlist' : cleaned;
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Writes one playlist (or the liked songs when [playlistId] is null) to a CSV
/// file chosen by the user.
Future<void> exportPlaylistCsv(
  BuildContext context,
  WidgetRef ref, {
  required String name,
  int? playlistId,
}) async {
  final LibraryRepository repo = ref.read(libraryRepositoryProvider);
  final List<Song> songs = playlistId == null
      ? await repo.likedSongsOnce()
      : await repo.playlistSongsOnce(playlistId);
  if (!context.mounted) return;
  if (songs.isEmpty) {
    _snack(context, '"$name" masih kosong, tidak ada yang diekspor.');
    return;
  }
  final String csv = PlaylistCsv.export(songs, playlistName: name);
  final bool saved = await SystemBridge.instance.saveTextFile(
    '${safeFileName(name)}.csv',
    csv,
  );
  if (!context.mounted) return;
  _snack(
    context,
    saved ? '${songs.length} lagu diekspor ke CSV.' : 'Ekspor dibatalkan.',
  );
}

/// Writes the liked songs and every playlist into a single CSV, told apart by
/// the `Playlist Name` column.
Future<void> exportEverythingCsv(BuildContext context, WidgetRef ref) async {
  final LibraryRepository repo = ref.read(libraryRepositoryProvider);
  final Map<String, List<Song>> all = <String, List<Song>>{};

  final List<Song> liked = await repo.likedSongsOnce();
  if (liked.isNotEmpty) all['Lagu disukai'] = liked;

  final List<PlaylistSummary> playlists =
      ref.read(playlistsProvider).value ?? const <PlaylistSummary>[];
  for (final PlaylistSummary playlist in playlists) {
    final List<Song> songs = await repo.playlistSongsOnce(playlist.id);
    if (songs.isNotEmpty) all[playlist.name] = songs;
  }
  if (!context.mounted) return;
  if (all.isEmpty) {
    _snack(context, 'Belum ada lagu untuk diekspor.');
    return;
  }
  final int total = all.values.fold<int>(
    0,
    (int sum, List<Song> list) => sum + list.length,
  );
  final bool saved = await SystemBridge.instance.saveTextFile(
    'harmonia-pustaka.csv',
    PlaylistCsv.exportMany(all),
  );
  if (!context.mounted) return;
  _snack(
    context,
    saved
        ? '$total lagu dari ${all.length} daftar diekspor.'
        : 'Ekspor dibatalkan.',
  );
}
