import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ios_icons.dart';
import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models/song.dart';
import '../../shared/widgets/artwork.dart';
import '../../shared/widgets/ios_widgets.dart';
import 'playback_controller.dart';
import 'playback_engine.dart';
import 'playback_options_sheet.dart';
import 'song_options_sheet.dart';

/// Opens the queue as a full-height sheet that slides up from the bottom.
Future<void> showQueuePanel(BuildContext context) {
  return showHarmoniaSheet<void>(
    context,
    builder: (BuildContext context) => const QueuePanel(),
  );
}

enum _SortMode { shuffle, reverse, title, artist }

enum _RowAction { playNext, addToPlaylist, remove }

const double _kRowExtent = 68;
const Color _kPanelColor = Color(0xFF0B0C10);

/// The queue: numbered rows with artwork, drag handles to reorder, a lock to
/// prevent accidental drags, sorting, and a floating shuffle / close / repeat
/// bar.
class QueuePanel extends ConsumerStatefulWidget {
  const QueuePanel({super.key});

  @override
  ConsumerState<QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends ConsumerState<QueuePanel> {
  late final ScrollController _scroll;
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    final int current = ref.read(playbackControllerProvider).index;
    _scroll = ScrollController(
      initialScrollOffset: math.max(0, (current - 2) * _kRowExtent),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  PlaybackController get _controller =>
      ref.read(playbackControllerProvider.notifier);

  void _move(List<Song> queue, int oldIndex, int newIndex) {
    final List<Song> next = List<Song>.of(queue);
    final Song moved = next.removeAt(oldIndex);
    next.insert(newIndex.clamp(0, next.length).toInt(), moved);
    _controller.reorder(next);
  }

  void _sort(PlaybackState playback, _SortMode mode) {
    final List<Song> queue = List<Song>.of(playback.queue);
    switch (mode) {
      case _SortMode.shuffle:
        // Keep what is playing at the top and shuffle everything after it.
        final Song? current = playback.song;
        final List<Song> rest = List<Song>.of(queue);
        if (current != null && playback.index < rest.length) {
          rest.removeAt(playback.index);
        }
        rest.shuffle();
        _controller.reorder(<Song>[if (current != null) current, ...rest]);
      case _SortMode.reverse:
        _controller.reorder(queue.reversed.toList());
      case _SortMode.title:
        queue.sort(
          (Song a, Song b) =>
              a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        _controller.reorder(queue);
      case _SortMode.artist:
        queue.sort(
          (Song a, Song b) =>
              a.artist.toLowerCase().compareTo(b.artist.toLowerCase()),
        );
        _controller.reorder(queue);
    }
  }

  void _cycleRepeat(QueueRepeat current) {
    _controller.setRepeat(switch (current) {
      QueueRepeat.off => QueueRepeat.all,
      QueueRepeat.all => QueueRepeat.one,
      QueueRepeat.one => QueueRepeat.off,
    });
  }

  void _onRowAction(
    _RowAction action,
    PlaybackState playback,
    int index,
  ) {
    final Song song = playback.queue[index];
    switch (action) {
      case _RowAction.playNext:
        if (index == playback.index) return;
        final List<Song> next = List<Song>.of(playback.queue)..removeAt(index);
        final int currentAfter = index < playback.index
            ? playback.index - 1
            : playback.index;
        next.insert(currentAfter + 1, song);
        _controller.reorder(next);
      case _RowAction.addToPlaylist:
        unawaited(showAddToPlaylistSheet(context, ref, song));
      case _RowAction.remove:
        _controller.removeAt(index);
    }
  }

  Widget _proxy(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      builder: (BuildContext context, Widget? child) {
        final double t = Curves.easeOut.transform(animation.value);
        return Transform.scale(
          scale: 1 + 0.03 * t,
          child: Material(
            color: const Color(0xFF23252D),
            elevation: 10 * t,
            borderRadius: BorderRadius.circular(16),
            shadowColor: Colors.black,
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final List<Song> queue = playback.queue;

    if (queue.isEmpty) {
      // The queue emptied (last track removed or playback stopped).
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
      return const SizedBox.shrink();
    }

    final Duration total = queue.fold<Duration>(
      Duration.zero,
      (Duration sum, Song s) => sum + s.duration,
    );

    // Duplicate songs need distinct, stable keys for reordering.
    final Map<String, int> seen = <String, int>{};
    final List<String> keys = <String>[
      for (final Song song in queue)
        '${song.id}#${seen.update(song.id, (int n) => n + 1, ifAbsent: () => 0)}',
    ];

    return Container(
      decoration: const BoxDecoration(
        color: _kPanelColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          Column(
            children: <Widget>[
              const SheetGrabber(),
              _Header(
                label: playback.queueLabel,
                count: queue.length,
                total: total,
                locked: _locked,
                onClock: () => unawaited(showPlaybackOptionsSheet(context)),
                onLock: () => setState(() => _locked = !_locked),
                onSort: (_SortMode mode) => _sort(playback, mode),
              ),
              Expanded(
                child: ReorderableListView.builder(
                  scrollController: _scroll,
                  padding: const EdgeInsets.only(bottom: 120),
                  buildDefaultDragHandles: false,
                  itemExtent: _kRowExtent,
                  itemCount: queue.length,
                  proxyDecorator: _proxy,
                  onReorderStart: (int _) => HapticFeedback.mediumImpact(),
                  onReorder: (int oldIndex, int newIndex) =>
                      _move(queue, oldIndex, newIndex),
                  itemBuilder: (BuildContext context, int index) {
                    return _QueueRow(
                      key: ValueKey<String>(keys[index]),
                      index: index,
                      song: queue[index],
                      isCurrent: index == playback.index,
                      isPlaying: playback.playing,
                      locked: _locked,
                      onTap: () => unawaited(
                        _controller.playAll(
                          queue,
                          startIndex: index,
                          label: playback.queueLabel,
                        ),
                      ),
                      onAction: (_RowAction action) =>
                          _onRowAction(action, playback, index),
                    );
                  },
                ),
              ),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _FloatingBar(
              shuffle: playback.shuffle,
              repeat: playback.repeat,
              onShuffle: () => _controller.setShuffle(!playback.shuffle),
              onRepeat: () => _cycleRepeat(playback.repeat),
              onClose: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ header

class _Header extends StatelessWidget {
  const _Header({
    required this.label,
    required this.count,
    required this.total,
    required this.locked,
    required this.onClock,
    required this.onLock,
    required this.onSort,
  });

  final String? label;
  final int count;
  final Duration total;
  final bool locked;
  final VoidCallback onClock;
  final VoidCallback onLock;
  final ValueChanged<_SortMode> onSort;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 0, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Antrean',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              _HeaderButton(icon: AppIcons.history, onTap: onClock),
              PopupMenuButton<_SortMode>(
                tooltip: 'Urutkan',
                color: kSheetCard,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                icon: const Icon(AppIcons.sort, size: 22),
                onSelected: onSort,
                itemBuilder: (BuildContext context) =>
                    const <PopupMenuEntry<_SortMode>>[
                      PopupMenuItem<_SortMode>(
                        value: _SortMode.shuffle,
                        child: Text('Acak antrean'),
                      ),
                      PopupMenuItem<_SortMode>(
                        value: _SortMode.reverse,
                        child: Text('Balik urutan'),
                      ),
                      PopupMenuItem<_SortMode>(
                        value: _SortMode.title,
                        child: Text('Judul A–Z'),
                      ),
                      PopupMenuItem<_SortMode>(
                        value: _SortMode.artist,
                        child: Text('Artis A–Z'),
                      ),
                    ],
              ),
              _HeaderButton(
                icon: locked ? AppIcons.lock : AppIcons.unlock,
                onTap: onLock,
                active: locked,
              ),
            ],
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label ?? 'Sedang diputar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: HarmoniaColors.textMuted,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(
                  '$count lagu • ${formatClock(total)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: HarmoniaColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(
        icon,
        size: 22,
        color: active ? HarmoniaColors.accent : Colors.white,
      ),
    );
  }
}

// -------------------------------------------------------------------- row

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.index,
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.locked,
    required this.onTap,
    required this.onAction,
    super.key,
  });

  final int index;
  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final bool locked;
  final VoidCallback onTap;
  final ValueChanged<_RowAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.985,
      child: Container(
        color: isCurrent ? const Color(0xFF1B2230) : Colors.transparent,
        padding: const EdgeInsets.only(left: 18, right: 2),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 30,
              child: isCurrent
                  ? Icon(
                      isPlaying ? AppIcons.play : AppIcons.pause,
                      size: 16,
                      color: Colors.white,
                    )
                  : Text(
                      (index + 1).toString().padLeft(2, '0'),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: HarmoniaColors.textMuted,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Artwork(
              seed: song.id,
              imageUrl: song.thumbnailUrl,
              size: 48,
              radius: 9,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: HarmoniaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (song.duration > Duration.zero)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  formatClock(song.duration),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: HarmoniaColors.textMuted,
                  ),
                ),
              ),
            PopupMenuButton<_RowAction>(
              color: kSheetCard,
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              icon: const Icon(AppIcons.moreVertical, size: 20),
              onSelected: onAction,
              itemBuilder: (BuildContext context) =>
                  <PopupMenuEntry<_RowAction>>[
                    if (!isCurrent)
                      const PopupMenuItem<_RowAction>(
                        value: _RowAction.playNext,
                        child: Text('Putar berikutnya'),
                      ),
                    const PopupMenuItem<_RowAction>(
                      value: _RowAction.addToPlaylist,
                      child: Text('Tambah ke playlist'),
                    ),
                    if (!locked)
                      const PopupMenuItem<_RowAction>(
                        value: _RowAction.remove,
                        child: Text(
                          'Hapus dari antrean',
                          style: TextStyle(color: Color(0xFFFF6B6B)),
                        ),
                      ),
                  ],
            ),
            ReorderableDragStartListener(
              index: index,
              enabled: !locked,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 14, 16, 14),
                child: Icon(
                  AppIcons.dragHandle,
                  size: 22,
                  color: locked
                      ? const Color(0x33FFFFFF)
                      : const Color(0xFFD7D7E0),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- floating bar

class _FloatingBar extends StatelessWidget {
  const _FloatingBar({
    required this.shuffle,
    required this.repeat,
    required this.onShuffle,
    required this.onRepeat,
    required this.onClose,
  });

  final bool shuffle;
  final QueueRepeat repeat;
  final VoidCallback onShuffle;
  final VoidCallback onRepeat;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        34,
        26,
        34,
        math.max(14, MediaQuery.paddingOf(context).bottom + 6),
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0x000B0C10), Color(0xF20B0C10), _kPanelColor],
          stops: <double>[0, 0.45, 1],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Pressable(
            onTap: onShuffle,
            haptic: true,
            child: Icon(
              AppIcons.shuffle,
              size: 24,
              color: shuffle ? HarmoniaColors.accent : const Color(0xFFD7D7E0),
            ),
          ),
          Pressable(
            onTap: onClose,
            child: const Icon(AppIcons.chevronDown, size: 26),
          ),
          Pressable(
            onTap: onRepeat,
            haptic: true,
            child: Icon(
              repeat == QueueRepeat.one ? AppIcons.repeatOne : AppIcons.repeat,
              size: 24,
              color: repeat == QueueRepeat.off
                  ? const Color(0xFFD7D7E0)
                  : HarmoniaColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}
