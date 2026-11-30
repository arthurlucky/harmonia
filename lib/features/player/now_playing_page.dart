import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/liquid_glass.dart';
import '../../app/theme.dart';
import '../../core/debug_log.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/debug_report.dart';
import '../../shared/widgets/artwork.dart';
import 'playback_controller.dart';
import 'sleep_timer.dart';

class NowPlayingPage extends ConsumerWidget {
  const NowPlayingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final Song? song = playback.song;
    final Set<String> likedIds =
        ref.watch(likedIdsProvider).value ?? const <String>{};

    if (song == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => context.pop(),
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
        ),
        body: const Center(
          child: Text(
            'Belum ada yang diputar.',
            style: TextStyle(color: HarmoniaColors.textMuted),
          ),
        ),
      );
    }

    final bool liked = likedIds.contains(song.id);
    final PlaybackController controller = ref.read(
      playbackControllerProvider.notifier,
    );
    final Duration duration = playback.duration > Duration.zero
        ? playback.duration
        : song.duration;

    return Scaffold(
      body: _AmbientArtworkBackground(
        imageUrl: song.thumbnailUrl,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                child: LiquidGlassContainer(
                  borderRadius: 18,
                  blur: 18,
                  opacity: 0.06,
                  padding: EdgeInsets.zero,
                  child: Row(
                    children: <Widget>[
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => context.pop(),
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 28,
                        ),
                      ),
                      const Expanded(
                        child: Text(
                          'SEDANG DIPUTAR',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 2,
                            color: HarmoniaColors.textMuted,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Opsi pemutaran',
                        onPressed: () =>
                            _showPlaybackOptionsSheet(context),
                        icon: Icon(
                          Icons.tune_rounded,
                          color: ref.watch(sleepTimerProvider).isActive
                              ? HarmoniaColors.accent
                              : null,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Antrian',
                        onPressed: () => _showQueueSheet(
                          context,
                          ref,
                          playback,
                          controller,
                        ),
                        icon: const Icon(Icons.queue_music_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 36),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: HarmoniaColors.violet.withValues(alpha: 0.28),
                          blurRadius: 60,
                          offset: const Offset(0, 24),
                        ),
                      ],
                    ),
                    child: Artwork(
                      seed: song.id,
                      imageUrl: song.thumbnailUrl,
                      size: MediaQuery.sizeOf(context).width - 72,
                      radius: 20,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            song.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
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
                    IconButton(
                      tooltip: liked ? 'Hapus dari Liked' : 'Simpan ke Liked',
                      onPressed: () => unawaited(
                        ref
                            .read(libraryRepositoryProvider)
                            .setLiked(song, liked: !liked),
                      ),
                      icon: Icon(
                        liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: liked
                            ? HarmoniaColors.accent
                            : HarmoniaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _Scrubber(
                  position: playback.position,
                  duration: duration,
                  onSeek: controller.seek,
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Lirik',
                      onPressed: () => context.push('/lyrics', extra: song),
                      icon: const Icon(
                        Icons.subtitles_rounded,
                        color: HarmoniaColors.textMuted,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: playback.shuffle ? 'Matikan acak' : 'Acak',
                      onPressed: () => controller.setShuffle(!playback.shuffle),
                      icon: Icon(
                        Icons.shuffle_rounded,
                        color: playback.shuffle
                            ? HarmoniaColors.accent
                            : HarmoniaColors.textMuted,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Sebelumnya',
                      onPressed: playback.hasPrevious
                          ? controller.previous
                          : null,
                      icon: Icon(
                        Icons.skip_previous_rounded,
                        color: playback.hasPrevious
                            ? Colors.white
                            : HarmoniaColors.textMuted,
                        size: 34,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _PlayButton(
                      isPlaying: playback.playing,
                      isLoading: playback.isLoading,
                      onPressed: controller.togglePlayPause,
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Berikutnya',
                      onPressed: playback.hasNext ? controller.next : null,
                      icon: Icon(
                        Icons.skip_next_rounded,
                        color: playback.hasNext
                            ? Colors.white
                            : HarmoniaColors.textMuted,
                        size: 34,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: switch (playback.repeat) {
                        QueueRepeat.off => 'Ulangi: mati',
                        QueueRepeat.all => 'Ulangi: semua',
                        QueueRepeat.one => 'Ulangi: satu lagu',
                      },
                      onPressed: () => controller.setRepeat(
                        switch (playback.repeat) {
                          QueueRepeat.off => QueueRepeat.all,
                          QueueRepeat.all => QueueRepeat.one,
                          QueueRepeat.one => QueueRepeat.off,
                        },
                      ),
                      icon: Icon(
                        playback.repeat == QueueRepeat.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        color: playback.repeat == QueueRepeat.off
                            ? HarmoniaColors.textMuted
                            : HarmoniaColors.accent,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 28,
                child: Center(
                  child: playback.error != null
                      ? ListenableBuilder(
                          listenable: DebugLog.instance,
                          builder: (BuildContext context, Widget? child) {
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    playback.error!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFE08A8A),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: controller.retry,
                                  borderRadius: BorderRadius.circular(8),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    child: Text(
                                      'Coba lagi',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: HarmoniaColors.accent,
                                      ),
                                    ),
                                  ),
                                ),
                                if (DebugLog.instance.enabled) ...<Widget>[
                                  const SizedBox(width: 2),
                                  IconButton(
                                    tooltip: 'Salin detail error',
                                    onPressed: () => unawaited(
                                      copyDebugReport(
                                        context,
                                        contextLabel:
                                            'Now Playing · ${song.title}',
                                      ),
                                    ),
                                    constraints:
                                        const BoxConstraints.tightFor(
                                          width: 28,
                                          height: 28,
                                        ),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.copy_rounded,
                                      size: 14,
                                      color: HarmoniaColors.accent,
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        )
                      : Text(
                          playback.queue.length > 1
                              ? '${playback.index + 1} dari '
                                    '${playback.queue.length} lagu'
                              : 'YouTube Music · tidak resmi',
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.2,
                            color: HarmoniaColors.textMuted,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 18),
            ],
          ),
        ),
      ),
    );
  }
}

void _showQueueSheet(
  BuildContext context,
  WidgetRef ref,
  PlaybackState playback,
  PlaybackController controller,
) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (BuildContext context) {
      return LiquidGlassSheet(
        child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'ANTRIAN (${playback.queue.length})',
              style: const TextStyle(
                fontSize: 10.5,
                letterSpacing: 1.8,
                color: HarmoniaColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: playback.queue.length,
              itemBuilder: (BuildContext context, int index) {
                final song = playback.queue[index];
                final bool isCurrent = index == playback.index;
                return ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  title: Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: isCurrent ? HarmoniaColors.accent : Colors.white,
                      fontWeight:
                          isCurrent ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  subtitle: Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: HarmoniaColors.textMuted,
                    ),
                  ),
                  leading: isCurrent
                      ? const Icon(Icons.play_circle_filled_rounded,
                          color: HarmoniaColors.accent, size: 20)
                      : Text(
                          '${index + 1}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: HarmoniaColors.textMuted,
                          ),
                        ),
                  onTap: isCurrent
                      ? null
                      : () {
                          controller.seek(Duration.zero);
                          unawaited(controller.playAll(
                            playback.queue,
                            startIndex: index,
                          ));
                          Navigator.pop(context);
                        },
                );
              },
            ),
          ),
        ],
        ),
      );
    },
  );
}

void _showPlaybackOptionsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext context) {
      return LiquidGlassSheet(
        child: SafeArea(
          top: false,
          child: Consumer(
            builder: (BuildContext context, WidgetRef ref, Widget? _) {
              final PlaybackState playback = ref.watch(
                playbackControllerProvider,
              );
              final SleepTimerState timer = ref.watch(sleepTimerProvider);
              final PlaybackController controller = ref.read(
                playbackControllerProvider.notifier,
              );
              final SleepTimerController sleep = ref.read(
                sleepTimerProvider.notifier,
              );
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'KECEPATAN',
                      style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.8,
                        fontWeight: FontWeight.w600,
                        color: HarmoniaColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: <Widget>[
                        for (final double speed
                            in const <double>[0.75, 1, 1.25, 1.5, 2])
                          ChoiceChip(
                            label: Text(speed == 1 ? 'Normal' : '${speed}x'),
                            selected: playback.speed == speed,
                            showCheckmark: false,
                            selectedColor: HarmoniaColors.accent.withValues(
                              alpha: 0.25,
                            ),
                            onSelected: (_) => controller.setSpeed(speed),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Lewati bagian senyap',
                        style: TextStyle(fontSize: 14.5),
                      ),
                      subtitle: const Text(
                        'Android · bergantung pada file',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: HarmoniaColors.textMuted,
                        ),
                      ),
                      value: playback.skipSilence,
                      onChanged: controller.setSkipSilence,
                    ),
                    const Divider(height: 20),
                    const Text(
                      'TIMER TIDUR',
                      style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.8,
                        fontWeight: FontWeight.w600,
                        color: HarmoniaColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: <Widget>[
                        ChoiceChip(
                          label: const Text('Mati'),
                          selected: !timer.isActive,
                          showCheckmark: false,
                          selectedColor: HarmoniaColors.accent.withValues(
                            alpha: 0.25,
                          ),
                          onSelected: (_) => sleep.cancel(),
                        ),
                        for (final int minutes in const <int>[15, 30, 45, 60])
                          ChoiceChip(
                            label: Text('$minutes mnt'),
                            selected:
                                timer.total == Duration(minutes: minutes),
                            showCheckmark: false,
                            selectedColor: HarmoniaColors.accent.withValues(
                              alpha: 0.25,
                            ),
                            onSelected: (_) =>
                                sleep.start(Duration(minutes: minutes)),
                          ),
                      ],
                    ),
                    if (timer.isActive) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        'Pemutaran berhenti dalam '
                        '${_formatSleep(timer.remaining)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: HarmoniaColors.accent,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

String _formatSleep(Duration value) {
  final int minutes = value.inMinutes;
  final String seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.isPlaying,
    required this.isLoading,
    required this.onPressed,
  });

  final bool isPlaying;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 64,
        height: 64,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[HarmoniaColors.accent, Color(0xFFD08A46)],
          ),
        ),
        child: Icon(
          isLoading
              ? Icons.hourglass_empty_rounded
              : (isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
          size: 34,
          color: HarmoniaColors.ink,
        ),
      ),
    );
  }
}

class _Scrubber extends StatefulWidget {
  const _Scrubber({
    required this.position,
    required this.duration,
    required this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;

  @override
  State<_Scrubber> createState() => _ScrubberState();
}

class _ScrubberState extends State<_Scrubber> {
  double? _dragValue;

  static String _label(Duration value) {
    final int minutes = value.inMinutes;
    final String seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final double max = widget.duration.inMilliseconds.toDouble();
    final double current = _dragValue ?? widget.position.inMilliseconds.toDouble();
    final Duration shown = _dragValue == null
        ? widget.position
        : Duration(milliseconds: _dragValue!.round());

    return Column(
      children: <Widget>[
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            value: max <= 0 ? 0 : current.clamp(0, max).toDouble(),
            max: max <= 0 ? 1 : max,
            onChanged: max <= 0
                ? null
                : (double value) => setState(() => _dragValue = value),
            onChangeEnd: (double value) {
              widget.onSeek(Duration(milliseconds: value.round()));
              setState(() => _dragValue = null);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                _label(shown),
                style: const TextStyle(
                  fontSize: 11,
                  color: HarmoniaColors.textMuted,
                ),
              ),
              Text(
                widget.duration == Duration.zero
                    ? '--:--'
                    : _label(widget.duration),
                style: const TextStyle(
                  fontSize: 11,
                  color: HarmoniaColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A soft, artwork-derived gradient that gives every track its own colour mood
/// and gives the glass controls something to blur.
class _AmbientArtworkBackground extends StatefulWidget {
  const _AmbientArtworkBackground({
    required this.imageUrl,
    required this.child,
  });

  final String? imageUrl;
  final Widget child;

  @override
  State<_AmbientArtworkBackground> createState() =>
      _AmbientArtworkBackgroundState();
}

class _AmbientArtworkBackgroundState extends State<_AmbientArtworkBackground> {
  Future<ColorScheme>? _palette;

  @override
  void initState() {
    super.initState();
    _load(widget.imageUrl);
  }

  @override
  void didUpdateWidget(_AmbientArtworkBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _load(widget.imageUrl);
    }
  }

  void _load(String? url) {
    if (url == null || url.isEmpty) {
      _palette = null;
      return;
    }
    _palette = ColorScheme.fromImageProvider(
      provider: NetworkImage(url),
      brightness: Brightness.dark,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Future<ColorScheme>? palette = _palette;
    if (palette == null) {
      return AmbientBackground(child: widget.child);
    }
    return FutureBuilder<ColorScheme>(
      future: palette,
      builder: (BuildContext context, AsyncSnapshot<ColorScheme> snapshot) {
        final ColorScheme? scheme = snapshot.data;
        final List<Color> colors = scheme == null
            ? const <Color>[
                Color(0xFF241B3A),
                Color(0xFF17131F),
                HarmoniaColors.ink,
              ]
            : <Color>[
                Color.alphaBlend(
                  scheme.primaryContainer.withValues(alpha: 0.55),
                  HarmoniaColors.ink,
                ),
                Color.alphaBlend(
                  scheme.secondaryContainer.withValues(alpha: 0.22),
                  HarmoniaColors.ink,
                ),
                HarmoniaColors.ink,
              ];
        return AnimatedContainer(
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: colors,
              stops: const <double>[0, 0.45, 1],
            ),
          ),
          child: widget.child,
        );
      },
    );
  }
}
