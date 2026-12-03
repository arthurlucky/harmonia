import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ios_icons.dart';
import '../../app/theme.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/audio_quality.dart';
import '../../data/models/playlist.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../platform/system_bridge.dart';
import '../../shared/widgets/artwork.dart';
import '../../shared/widgets/ios_widgets.dart';
import 'playback_controller.dart';
import 'playback_options_sheet.dart';

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// A shareable link for [song].
String songLink(Song song) => 'https://music.youtube.com/watch?v=${song.id}';

/// Shares the song through the system share sheet.
Future<void> shareSong(Song song) => SystemBridge.instance.shareText(
  '${song.title} — ${song.artist}\n${songLink(song)}',
  subject: song.title,
);

/// Lets the user file [song] into a playlist, or start a new one.
Future<void> showAddToPlaylistSheet(
  BuildContext context,
  WidgetRef ref,
  Song song,
) {
  return showHarmoniaSheet<void>(
    context,
    builder: (BuildContext context) => _AddToPlaylistSheet(song: song),
  );
}

class _AddToPlaylistSheet extends ConsumerWidget {
  const _AddToPlaylistSheet({required this.song});

  final Song song;

  Future<void> _addTo(
    BuildContext context,
    WidgetRef ref,
    PlaylistSummary playlist,
  ) async {
    await ref.read(libraryRepositoryProvider).addToPlaylist(playlist.id, song);
    if (!context.mounted) return;
    Navigator.of(context).pop();
    _snack(context, 'Ditambahkan ke ${playlist.name}');
  }

  Future<void> _createAndAdd(BuildContext context, WidgetRef ref) async {
    final String? name = await showNameDialog(
      context,
      title: 'Playlist baru',
      confirmLabel: 'Buat',
    );
    if (name == null || name.trim().isEmpty) return;
    final LibraryRepository repo = ref.read(libraryRepositoryProvider);
    final int id = await repo.createPlaylist(name);
    await repo.addToPlaylist(id, song);
    if (!context.mounted) return;
    Navigator.of(context).pop();
    _snack(context, 'Ditambahkan ke ${name.trim()}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<PlaylistSummary> playlists =
        ref.watch(playlistsProvider).value ?? const <PlaylistSummary>[];
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetGrabber(),
              const Text(
                'Tambah ke playlist',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              IosGroup(
                children: <Widget>[
                  IosRow(
                    title: 'Playlist baru',
                    leading: const Icon(AppIcons.addCircle, size: 22),
                    onTap: () => unawaited(_createAndAdd(context, ref)),
                  ),
                  for (final PlaylistSummary playlist in playlists)
                    IosRow(
                      title: playlist.name,
                      subtitle: '${playlist.trackCount} lagu',
                      leading: const Icon(AppIcons.library, size: 22),
                      onTap: () => unawaited(_addTo(context, ref, playlist)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "⋯" menu on Now Playing.
Future<void> showNowPlayingMenu(
  BuildContext context,
  WidgetRef ref,
  Song song,
) {
  return showHarmoniaSheet<void>(
    context,
    builder: (BuildContext sheetContext) => _NowPlayingMenu(song: song),
  );
}

class _NowPlayingMenu extends ConsumerWidget {
  const _NowPlayingMenu({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AudioQuality quality = ref.watch(
      appSettingsProvider.select(
        (AsyncValue<AppSettings> a) => a.value?.audioQuality ?? AudioQuality.auto,
      ),
    );
    final PlaybackController controller = ref.read(
      playbackControllerProvider.notifier,
    );
    final NavigatorState navigator = Navigator.of(context);

    void closeThen(VoidCallback action) {
      navigator.pop();
      action();
    }

    return Container(
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetGrabber(),
              Row(
                children: <Widget>[
                  Artwork(
                    seed: song.id,
                    imageUrl: song.thumbnailUrl,
                    size: 54,
                    radius: 12,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            color: HarmoniaColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              IosGroup(
                children: <Widget>[
                  IosRow(
                    title: 'Tambah ke playlist',
                    leading: const Icon(AppIcons.playlistAdd, size: 22),
                    onTap: () => closeThen(
                      () => unawaited(showAddToPlaylistSheet(context, ref, song)),
                    ),
                  ),
                  IosRow(
                    title: 'Bagikan',
                    leading: const Icon(AppIcons.share, size: 22),
                    onTap: () => closeThen(() => unawaited(shareSong(song))),
                  ),
                  IosRow(
                    title: 'Salin tautan',
                    leading: const Icon(AppIcons.copy, size: 22),
                    onTap: () {
                      unawaited(
                        Clipboard.setData(ClipboardData(text: songLink(song))),
                      );
                      navigator.pop();
                      _snack(context, 'Tautan disalin.');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              IosGroup(
                children: <Widget>[
                  IosValueRow(
                    title: 'Kualitas, kecepatan & timer',
                    subtitle: 'Kualitas audio: ${quality.label}',
                    value: '',
                    icon: AppIcons.tune,
                    onTap: () => closeThen(
                      () => unawaited(showPlaybackOptionsSheet(context)),
                    ),
                  ),
                  IosRow(
                    title: 'Hentikan pemutaran',
                    destructive: true,
                    leading: const Icon(
                      AppIcons.close,
                      size: 20,
                      color: Color(0xFFFF6B6B),
                    ),
                    onTap: () => closeThen(controller.stop),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Long-press menu for a song in any list: queue it, file it, share it.
Future<void> showSongActionsSheet(
  BuildContext context,
  WidgetRef ref,
  Song song,
) {
  return showHarmoniaSheet<void>(
    context,
    builder: (BuildContext sheetContext) => _SongActionsSheet(song: song),
  );
}

class _SongActionsSheet extends ConsumerWidget {
  const _SongActionsSheet({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackController controller = ref.read(
      playbackControllerProvider.notifier,
    );
    final NavigatorState navigator = Navigator.of(context);

    void done(String message) {
      navigator.pop();
      _snack(context, message);
    }

    return Container(
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetGrabber(),
              Row(
                children: <Widget>[
                  Artwork(
                    seed: song.id,
                    imageUrl: song.thumbnailUrl,
                    size: 54,
                    radius: 12,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            color: HarmoniaColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              IosGroup(
                children: <Widget>[
                  IosRow(
                    title: 'Putar berikutnya',
                    leading: const Icon(AppIcons.next, size: 20),
                    onTap: () {
                      controller.enqueue(song, next: true);
                      done('Akan diputar berikutnya.');
                    },
                  ),
                  IosRow(
                    title: 'Tambah ke antrean',
                    leading: const Icon(AppIcons.queue, size: 20),
                    onTap: () {
                      controller.enqueue(song);
                      done('Ditambahkan ke antrean.');
                    },
                  ),
                  IosRow(
                    title: 'Tambah ke playlist',
                    leading: const Icon(AppIcons.playlistAdd, size: 20),
                    onTap: () {
                      navigator.pop();
                      unawaited(showAddToPlaylistSheet(context, ref, song));
                    },
                  ),
                  IosRow(
                    title: 'Bagikan',
                    leading: const Icon(AppIcons.share, size: 20),
                    onTap: () {
                      navigator.pop();
                      unawaited(shareSong(song));
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
