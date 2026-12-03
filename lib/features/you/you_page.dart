import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/theme.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/playlist.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../shared/widgets/ios_widgets.dart';
import '../player/playback_options_sheet.dart';

const Color _kGroup = HarmoniaColors.surfaceHigh;

/// The "Kamu" tab: a snapshot of the listener's library and shortcuts to the
/// things they tune most often.
class YouPage extends ConsumerWidget {
  const YouPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int liked = (ref.watch(likedSongsProvider).value ?? const <Song>[])
        .length;
    final int playlists =
        (ref.watch(playlistsProvider).value ?? const <PlaylistSummary>[])
            .length;
    final int recent = (ref.watch(recentlyPlayedProvider).value ?? const <Song>[])
        .length;
    final AppSettings settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 160),
        children: <Widget>[
          const LargeTitle('Kamu'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFF3B2A5E), Color(0xFF1C1A23)],
                ),
              ),
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 62,
                        height: 62,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              HarmoniaColors.violet,
                              HarmoniaColors.accent,
                            ],
                          ),
                        ),
                        child: const Icon(AppIcons.person, size: 30),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Pendengar Harmonia',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Semua data tersimpan di perangkat ini',
                              style: TextStyle(
                                fontSize: 13,
                                color: Color(0xB3FFFFFF),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      _Stat(value: liked, label: 'Disukai'),
                      _Stat(value: playlists, label: 'Playlist'),
                      _Stat(value: recent, label: 'Riwayat'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const IosSectionLabel('Kualitas musik'),
          const IosGroup(
            color: _kGroup,
            margin: EdgeInsets.symmetric(horizontal: 16),
            children: <Widget>[
              Padding(
                padding: EdgeInsets.all(18),
                child: AudioQualitySelector(),
              ),
            ],
          ),
          const IosSectionLabel('Jalan pintas'),
          IosGroup(
            color: _kGroup,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            children: <Widget>[
              IosValueRow(
                title: 'Dynamic Island',
                value: settings.islandEnabled ? 'Aktif' : 'Mati',
                onTap: () => context.push('/dynamic-island'),
              ),
              IosValueRow(
                title: 'Impor & ekspor playlist',
                value: '',
                onTap: () => context.push('/transfer'),
              ),
              IosValueRow(
                title: 'Kecepatan & timer tidur',
                value: '',
                onTap: () => unawaited(showPlaybackOptionsSheet(context)),
              ),
              IosValueRow(
                title: 'Pengaturan',
                value: '',
                onTap: () => context.push('/settings'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: <Widget>[
          Text(
            '$value',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: Color(0xB3FFFFFF)),
          ),
        ],
      ),
    );
  }
}
