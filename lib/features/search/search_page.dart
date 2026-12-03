import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/liquid_glass.dart';
import '../../app/theme.dart';
import '../../data/models/media.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/music_repository.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/shelf_view.dart';
import '../player/playback_controller.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  static const List<(MediaKind, String)> _filters = <(MediaKind, String)>[
    (MediaKind.song, 'Lagu'),
    (MediaKind.album, 'Album'),
    (MediaKind.artist, 'Artis'),
    (MediaKind.playlist, 'Playlist'),
  ];

  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  MediaKind _filter = MediaKind.song;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _query = value.trim());
    });
  }

  void _submit(String value) {
    _debounce?.cancel();
    final String query = value.trim();
    if (query.isEmpty) {
      setState(() => _query = '');
      return;
    }
    unawaited(ref.read(libraryRepositoryProvider).addSearchQuery(query));
    setState(() => _query = query);
  }

  void _useHistory(String query) {
    _controller.text = query;
    _submit(query);
  }

  @override
  Widget build(BuildContext context) {
    final List<String> history =
        ref.watch(searchHistoryProvider).value ?? const <String>[];

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 150),
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Text(
              'Cari',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LiquidGlassContainer(
              borderRadius: 16,
              blur: 18,
              opacity: 0.06,
              padding: EdgeInsets.zero,
              child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: _submit,
              style: const TextStyle(fontSize: 14.5),
              decoration: InputDecoration(
                hintText: 'Lagu, artis, album…',
                hintStyle: const TextStyle(
                  color: HarmoniaColors.textMuted,
                  fontSize: 14,
                ),
                prefixIcon: const Icon(
                  AppIcons.search,
                  color: HarmoniaColors.textMuted,
                  size: 21,
                ),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Bersihkan',
                        onPressed: () {
                          _controller.clear();
                          _submit('');
                        },
                        icon: const Icon(
                          AppIcons.close,
                          size: 18,
                          color: HarmoniaColors.textMuted,
                        ),
                      ),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.04),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
              ),
            ),
          ),
          if (_query.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Row(
                children: <Widget>[
                  for (final (MediaKind kind, String label) in _filters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        selected: _filter == kind,
                        onSelected: (bool selected) {
                          if (!selected) return;
                          setState(() => _filter = kind);
                        },
                        showCheckmark: false,
                        backgroundColor: HarmoniaColors.surfaceHigh,
                        selectedColor: HarmoniaColors.accent,
                        side: BorderSide.none,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: _filter == kind
                              ? HarmoniaColors.ink
                              : Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (_query.isEmpty) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 12, 8),
              child: Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Pencarian terakhir',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (history.isNotEmpty)
                    TextButton(
                      onPressed: () => unawaited(
                        ref.read(libraryRepositoryProvider).clearSearchHistory(),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: HarmoniaColors.textMuted,
                      ),
                      child: const Text('Hapus semua'),
                    ),
                ],
              ),
            ),
            if (history.isEmpty)
              const EmptyState(
                compact: true,
                icon: AppIcons.searchOff,
                title: 'Mulai mencari',
                message:
                    'Cari lagu, album, artis, atau playlist dari katalog '
                    'YouTube Music.',
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final String query in history)
                      ActionChip(
                        label: Text(query),
                        avatar: const Icon(
                          AppIcons.history,
                          size: 15,
                          color: HarmoniaColors.textMuted,
                        ),
                        backgroundColor: HarmoniaColors.surfaceHigh,
                        side: BorderSide.none,
                        labelStyle: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.white,
                        ),
                        onPressed: () => _useHistory(query),
                      ),
                  ],
                ),
              ),
          ] else
            _SearchResults(
              request: SearchRequest(query: _query, filter: _filter),
            ),
        ],
      ),
    );
  }
}

class _SearchResults extends ConsumerWidget {
  const _SearchResults({required this.request});

  final SearchRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<MediaShelf>> results = ref.watch(
      searchProvider(request),
    );
    final String? currentSongId = ref
        .watch(playbackControllerProvider)
        .song
        ?.id;

    return results.when(
      loading: () => const _SearchSkeleton(),
      error: (Object error, StackTrace stackTrace) => Column(
        children: <Widget>[
          EmptyState(
            icon: AppIcons.offline,
            title: 'Pencarian gagal',
            message: '$error',
          ),
          TextButton.icon(
            onPressed: () => ref.invalidate(searchProvider(request)),
            icon: const Icon(AppIcons.refresh, size: 18),
            label: const Text('Coba lagi'),
          ),
        ],
      ),
      data: (List<MediaShelf> shelves) {
        if (shelves.isEmpty) {
          return EmptyState(
            icon: AppIcons.searchOff,
            title: 'Tidak ada hasil',
            message: 'Tidak ada hasil untuk “${request.query}”.',
          );
        }
        return Column(
          children: <Widget>[
            for (final MediaShelf shelf in shelves)
              ShelfView(
                shelf: shelf,
                gridCards: true,
                maxSongs: 20,
                currentSongId: currentSongId,
                onPlay: (List<Song> songs, int index) => ref
                    .read(playbackControllerProvider.notifier)
                    .playAll(songs, startIndex: index, label: shelf.title),
                onOpen: (MediaCard card) =>
                    context.push('/browse/${card.id}'),
              ),
          ],
        );
      },
    );
  }
}

class _SearchSkeleton extends StatelessWidget {
  const _SearchSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: _Bar(width: 100, height: 16),
        ),
        for (int i = 0; i < 5; i++)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: _Bar(width: double.infinity, height: 44),
          ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: HarmoniaColors.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
