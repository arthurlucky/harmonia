import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/debug_log.dart';
import '../../core/format.dart';
import '../../data/models/lyrics.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/lyrics_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../platform/system_bridge.dart';
import '../../shared/debug_report.dart';
import '../../shared/widgets/artwork.dart';
import '../../shared/widgets/song_backdrop.dart';
import 'lyrics_options_sheet.dart';
import 'lyrics_view.dart';
import 'now_playing_mode.dart';
import 'playback_controller.dart';
import 'playback_engine.dart';
import 'playback_options_sheet.dart';
import 'queue_panel.dart';
import 'sleep_timer.dart';
import 'smooth_position.dart';
import 'song_options_sheet.dart';

const Color _kLikedColor = Color(0xFFFF5C7A);
const Color _kMuted = Color(0xB3FFFFFF);

/// Asks YouTube's image CDN for a larger rendition of [url] when it is one of
/// the small `=w120-h120` thumbnails, so the full-bleed cover stays sharp.
String? _hiRes(String? url) {
  if (url == null) return null;
  return url.replaceFirst(RegExp(r'=w\d+-h\d+'), '=w900-h900');
}

/// Now Playing, in two layouts that share one set of transport controls:
///
/// * **Artwork** — a full-bleed cover with the current lyric line under the
///   title.
/// * **Lyrics** — the lyrics fill the screen and the cover shrinks to a
///   thumbnail beside the title.
///
/// The background gradient is detected from the cover art.
class NowPlayingPage extends ConsumerWidget {
  const NowPlayingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final Song? song = playback.song;

    if (song == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => context.pop(),
            icon: const Icon(AppIcons.chevronDown),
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

    final bool lyricsMode = ref.watch(nowPlayingLyricsModeProvider);
    final PlaybackController controller = ref.read(
      playbackControllerProvider.notifier,
    );

    return Scaffold(
      backgroundColor: HarmoniaColors.ink,
      body: SongBackdrop(
        song: song,
        child: Column(
          children: <Widget>[
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 420),
                switchInCurve: Motion.standard,
                switchOutCurve: Curves.easeIn,
                layoutBuilder: (Widget? current, List<Widget> previous) =>
                    Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        ...previous,
                        if (current != null) current,
                      ],
                    ),
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.96,
                        end: 1,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: lyricsMode
                    ? LyricsView(
                        key: const ValueKey<String>('lyrics'),
                        song: song,
                        playback: playback,
                      )
                    : _ArtworkHero(
                        key: const ValueKey<String>('artwork'),
                        song: song,
                        label: playback.queueLabel,
                        onDismiss: () => context.pop(),
                      ),
              ),
            ),
            _Controls(
              song: song,
              playback: playback,
              lyricsMode: lyricsMode,
              controller: controller,
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- artwork hero

class _ArtworkHero extends StatelessWidget {
  const _ArtworkHero({
    required this.song,
    required this.label,
    required this.onDismiss,
    super.key,
  });

  final Song song;
  final String? label;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.paddingOf(context).top;
    final String? url = _hiRes(song.thumbnailUrl);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Swipe down anywhere on the cover to close, like an iOS sheet.
      onVerticalDragEnd: (DragEndDetails details) {
        if ((details.primaryVelocity ?? 0) > 700) onDismiss();
      },
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // The cover dissolves into the gradient instead of ending in a seam.
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (Rect rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Color(0xFF000000),
                Color(0xFF000000),
                Color(0x00000000),
              ],
              stops: <double>[0, 0.7, 1],
            ).createShader(rect),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 520),
              child: SizedBox.expand(
                key: ValueKey<String>(song.id),
                child: url == null
                    ? Artwork(seed: song.id, size: double.infinity, radius: 0)
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        errorBuilder:
                            (
                              BuildContext context,
                              Object error,
                              StackTrace? stackTrace,
                            ) => Artwork(
                              seed: song.id,
                              imageUrl: song.thumbnailUrl,
                              size: double.infinity,
                              radius: 0,
                            ),
                      ),
              ),
            ),
          ),
          // Soft scrim so the label stays readable over bright covers.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0x73000000), Color(0x00000000)],
                stops: <double>[0, 0.32],
              ),
            ),
          ),
          Positioned(
            top: topInset + 14,
            left: 22,
            right: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Sedang diputar',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xE6FFFFFF),
                  ),
                ),
                Text(
                  label ?? 'Antrean',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    fontStyle: FontStyle.italic,
                    letterSpacing: -0.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ controls

class _Controls extends ConsumerWidget {
  const _Controls({
    required this.song,
    required this.playback,
    required this.lyricsMode,
    required this.controller,
  });

  final Song song;
  final PlaybackState playback;
  final bool lyricsMode;
  final PlaybackController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Duration duration = playback.duration > Duration.zero
        ? playback.duration
        : song.duration;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedSize(
              duration: Motion.medium,
              curve: Motion.standard,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: lyricsMode
                    ? _CompactHeader(
                        key: const ValueKey<String>('compact'),
                        song: song,
                        onCollapse: () => ref
                            .read(nowPlayingLyricsModeProvider.notifier)
                            .hide(),
                        onMore: () =>
                            unawaited(showLyricsOptionsSheet(context, song)),
                      )
                    : Column(
                        key: const ValueKey<String>('full'),
                        children: <Widget>[
                          _FullHeader(
                            song: song,
                            onMore: () => unawaited(
                              showNowPlayingMenu(context, ref, song),
                            ),
                          ),
                          _LyricTeaser(
                            song: song,
                            playback: playback,
                            onTap: () => ref
                                .read(nowPlayingLyricsModeProvider.notifier)
                                .show(),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 6),
            SmoothPosition(
              playback: playback,
              builder: (BuildContext context, Duration position) {
                final double fraction = duration.inMilliseconds <= 0
                    ? 0
                    : (position.inMilliseconds / duration.inMilliseconds)
                          .clamp(0.0, 1.0)
                          .toDouble();
                return _ScrubberBlock(
                  fraction: fraction,
                  duration: duration,
                  onSeek: controller.seek,
                );
              },
            ),
            const SizedBox(height: 4),
            _Transport(playback: playback, controller: controller),
            const SizedBox(height: 6),
            const _VolumeRow(),
            const SizedBox(height: 10),
            _ErrorLine(song: song, playback: playback, controller: controller),
            _BottomBar(song: song, lyricsMode: lyricsMode),
          ],
        ),
      ),
    );
  }
}

class _FullHeader extends ConsumerWidget {
  const _FullHeader({required this.song, required this.onMore});

  final Song song;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool liked = (ref.watch(likedIdsProvider).value ?? const <String>{})
        .contains(song.id);
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: _kMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _CircleButton(
          icon: liked ? AppIcons.heartFill : AppIcons.heart,
          color: liked ? _kLikedColor : Colors.white,
          onTap: () => unawaited(
            ref.read(libraryRepositoryProvider).setLiked(song, liked: !liked),
          ),
        ),
        const SizedBox(width: 10),
        _CircleButton(icon: AppIcons.moreVertical, onTap: onMore),
      ],
    );
  }
}

class _CompactHeader extends StatelessWidget {
  const _CompactHeader({
    required this.song,
    required this.onCollapse,
    required this.onMore,
    super.key,
  });

  final Song song;
  final VoidCallback onCollapse;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Artwork(
          seed: song.id,
          imageUrl: song.thumbnailUrl,
          size: 58,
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
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              Text(
                song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: _kMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Pressable(
          onTap: onCollapse,
          child: const Padding(
            padding: EdgeInsets.all(10),
            child: Icon(AppIcons.expand, size: 22),
          ),
        ),
        Pressable(
          onTap: onMore,
          child: const Padding(
            padding: EdgeInsets.all(10),
            child: Icon(AppIcons.more, size: 24),
          ),
        ),
      ],
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.onTap,
    this.color = Colors.white,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Icon(icon, size: 21, color: color),
      ),
    );
  }
}

/// The current lyric line under the title, filling left to right as it is
/// sung. Tapping it opens the full lyrics.
class _LyricTeaser extends ConsumerWidget {
  const _LyricTeaser({
    required this.song,
    required this.playback,
    required this.onTap,
  });

  final Song song;
  final PlaybackState playback;
  final VoidCallback onTap;

  static const double _height = 34;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Lyrics? lyrics = ref.watch(lyricsProvider(song)).value;
    final int offsetMs = ref.watch(
      appSettingsProvider.select((a) => a.value?.lyricsOffsetMs ?? 0),
    );
    if (lyrics == null || !lyrics.isSynced) {
      return const SizedBox(height: _height);
    }
    return SmoothPosition(
      playback: playback,
      builder: (BuildContext context, Duration position) {
        final Duration t = position + Duration(milliseconds: offsetMs);
        final int index = lyrics.indexAt(t);
        if (index < 0) return const SizedBox(height: _height);
        final LyricLine line = lyrics.lines[index];
        final int span = (line.sungEnd - line.start).inMicroseconds;
        final double progress = span <= 0
            ? 1
            : ((t - line.start).inMicroseconds / span)
                  .clamp(0.0, 1.0)
                  .toDouble();
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            height: _height,
            child: Align(
              alignment: Alignment.centerLeft,
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (Rect rect) => LinearGradient(
                  colors: const <Color>[
                    Colors.white,
                    Colors.white,
                    Color(0x80FFFFFF),
                    Color(0x80FFFFFF),
                  ],
                  stops: <double>[
                    0,
                    progress,
                    (progress + 0.04).clamp(0.0, 1.0).toDouble(),
                    1,
                  ],
                ).createShader(rect),
                child: Text(
                  line.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ scrubber

class _ScrubberBlock extends StatefulWidget {
  const _ScrubberBlock({
    required this.fraction,
    required this.duration,
    required this.onSeek,
  });

  final double fraction;
  final Duration duration;
  final ValueChanged<Duration> onSeek;

  @override
  State<_ScrubberBlock> createState() => _ScrubberBlockState();
}

class _ScrubberBlockState extends State<_ScrubberBlock> {
  double? _dragFraction;

  @override
  Widget build(BuildContext context) {
    final double shown = _dragFraction ?? widget.fraction;
    final Duration position = Duration(
      milliseconds: (widget.duration.inMilliseconds * shown).round(),
    );
    final Duration remaining = widget.duration - position;
    const TextStyle labelStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: Color(0x99FFFFFF),
    );
    return Column(
      children: <Widget>[
        _ThinBar(
          value: widget.fraction,
          holdAfterCommit: const Duration(milliseconds: 700),
          onDrag: (double f) => setState(() => _dragFraction = f),
          onCommit: (double f) {
            widget.onSeek(
              Duration(
                milliseconds: (widget.duration.inMilliseconds * f).round(),
              ),
            );
          },
          onRelease: () {
            if (mounted) setState(() => _dragFraction = null);
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(formatClock(position), style: labelStyle),
              Text(
                widget.duration > Duration.zero
                    ? '-${formatClock(remaining)}'
                    : '--:--',
                style: labelStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A thin iOS-style bar: slim at rest, thicker while touched. Used for both
/// playback progress and volume.
class _ThinBar extends StatefulWidget {
  const _ThinBar({
    required this.value,
    required this.onCommit,
    this.onDrag,
    this.onRelease,
    this.holdAfterCommit = Duration.zero,
  });

  /// 0..1 position of the fill when not being touched.
  final double value;

  /// Called continuously while the finger moves.
  final ValueChanged<double>? onDrag;

  /// Called once when the finger lifts, with the final fraction.
  final ValueChanged<double> onCommit;

  /// Called after [holdAfterCommit] once the touch has ended.
  final VoidCallback? onRelease;

  /// Keeps showing the touched value briefly after release, so the bar does
  /// not jump back while the player catches up with a seek.
  final Duration holdAfterCommit;

  @override
  State<_ThinBar> createState() => _ThinBarState();
}

class _ThinBarState extends State<_ThinBar> {
  double? _drag;
  Timer? _hold;

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  double _fraction(double dx, double width) =>
      width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0).toDouble();

  void _update(double dx, double width) {
    final double f = _fraction(dx, width);
    _hold?.cancel();
    setState(() => _drag = f);
    widget.onDrag?.call(f);
  }

  void _end() {
    final double? f = _drag;
    if (f == null) return;
    widget.onCommit(f);
    void release() {
      if (!mounted) return;
      setState(() => _drag = null);
      widget.onRelease?.call();
    }

    if (widget.holdAfterCommit == Duration.zero) {
      release();
    } else {
      _hold = Timer(widget.holdAfterCommit, release);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double shown = _drag ?? widget.value.clamp(0.0, 1.0).toDouble();
        final bool touched = _drag != null;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (TapUpDetails d) {
            _update(d.localPosition.dx, width);
            _end();
          },
          onHorizontalDragStart: (DragStartDetails d) =>
              _update(d.localPosition.dx, width),
          onHorizontalDragUpdate: (DragUpdateDetails d) =>
              _update(d.localPosition.dx, width),
          onHorizontalDragEnd: (DragEndDetails _) => _end(),
          onHorizontalDragCancel: _end,
          child: SizedBox(
            height: 30,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                height: touched ? 12 : 6,
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: FractionallySizedBox(
                  widthFactor: shown,
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ----------------------------------------------------------------- transport

class _Transport extends StatelessWidget {
  const _Transport({required this.playback, required this.controller});

  final PlaybackState playback;
  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Pressable(
          onTap: () => controller.setShuffle(!playback.shuffle),
          haptic: true,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              AppIcons.shuffle,
              size: 24,
              color: playback.shuffle ? HarmoniaColors.accent : _kMuted,
            ),
          ),
        ),
        Pressable(
          onTap: playback.hasPrevious ? controller.previous : null,
          scale: 0.88,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              AppIcons.previous,
              size: 46,
              color: playback.hasPrevious
                  ? Colors.white
                  : const Color(0x55FFFFFF),
            ),
          ),
        ),
        Pressable(
          onTap: controller.togglePlayPause,
          scale: 0.9,
          child: SizedBox(
            width: 76,
            height: 76,
            child: Center(
              child: playback.isLoading
                  ? const CupertinoActivityIndicator(
                      radius: 17,
                      color: Colors.white,
                    )
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (Widget child, Animation<double> a) =>
                          ScaleTransition(
                            scale: a,
                            child: FadeTransition(opacity: a, child: child),
                          ),
                      child: Icon(
                        playback.playing ? AppIcons.pause : AppIcons.play,
                        key: ValueKey<bool>(playback.playing),
                        size: 68,
                      ),
                    ),
            ),
          ),
        ),
        Pressable(
          onTap: playback.hasNext ? controller.next : null,
          scale: 0.88,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              AppIcons.next,
              size: 46,
              color: playback.hasNext ? Colors.white : const Color(0x55FFFFFF),
            ),
          ),
        ),
        Pressable(
          onTap: () => controller.setRepeat(switch (playback.repeat) {
            QueueRepeat.off => QueueRepeat.all,
            QueueRepeat.all => QueueRepeat.one,
            QueueRepeat.one => QueueRepeat.off,
          }),
          haptic: true,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              playback.repeat == QueueRepeat.one
                  ? AppIcons.repeatOne
                  : AppIcons.repeat,
              size: 24,
              color: playback.repeat == QueueRepeat.off
                  ? _kMuted
                  : HarmoniaColors.accent,
            ),
          ),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------------- volume

class _VolumeRow extends StatefulWidget {
  const _VolumeRow();

  @override
  State<_VolumeRow> createState() => _VolumeRowState();
}

class _VolumeRowState extends State<_VolumeRow> {
  final SystemBridge _bridge = SystemBridge.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_bridge.startVolumeUpdates());
  }

  @override
  void dispose() {
    unawaited(_bridge.stopVolumeUpdates());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        const Icon(AppIcons.volumeLow, size: 19, color: _kMuted),
        const SizedBox(width: 10),
        Expanded(
          child: ValueListenableBuilder<double>(
            valueListenable: _bridge.volume,
            builder: (BuildContext context, double volume, Widget? child) =>
                _ThinBar(
                  value: volume,
                  onDrag: (double f) => unawaited(_bridge.setVolume(f)),
                  onCommit: (double f) => unawaited(_bridge.setVolume(f)),
                ),
          ),
        ),
        const SizedBox(width: 10),
        const Icon(AppIcons.volumeHigh, size: 19, color: _kMuted),
        const SizedBox(width: 18),
        Pressable(
          onTap: () => unawaited(_bridge.openOutputSwitcher()),
          child: const Padding(
            padding: EdgeInsets.all(6),
            child: Icon(AppIcons.output, size: 21),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- bottom bar

class _BottomBar extends ConsumerWidget {
  const _BottomBar({required this.song, required this.lyricsMode});

  final Song song;
  final bool lyricsMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool sleepActive = ref.watch(sleepTimerProvider).isActive;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: <Widget>[
        _BarButton(
          icon: lyricsMode ? AppIcons.lyricsFill : AppIcons.lyrics,
          active: lyricsMode,
          onTap: () => ref.read(nowPlayingLyricsModeProvider.notifier).toggle(),
        ),
        _BarButton(
          icon: AppIcons.queue,
          onTap: () => unawaited(showQueuePanel(context)),
        ),
        _BarButton(
          icon: AppIcons.share,
          onTap: () => unawaited(shareSong(song)),
        ),
        _BarButton(
          icon: sleepActive ? AppIcons.sleepFill : AppIcons.sleep,
          highlight: sleepActive,
          onTap: () => unawaited(showPlaybackOptionsSheet(context)),
        ),
      ],
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.onTap,
    this.active = false,
    this.highlight = false,
  });

  final IconData icon;
  final VoidCallback onTap;

  /// Draws the rounded "selected" plate behind the icon (lyrics mode).
  final bool active;

  /// Tints the icon with the accent colour (sleep timer running).
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      haptic: true,
      child: AnimatedContainer(
        duration: Motion.quick,
        width: 62,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Icon(
          icon,
          size: 25,
          color: highlight
              ? HarmoniaColors.accent
              : (active ? Colors.white : _kMuted),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- error

class _ErrorLine extends StatelessWidget {
  const _ErrorLine({
    required this.song,
    required this.playback,
    required this.controller,
  });

  final Song song;
  final PlaybackState playback;
  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final String? error = playback.error;
    if (error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListenableBuilder(
        listenable: DebugLog.instance,
        builder: (BuildContext context, Widget? child) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Flexible(
                child: Text(
                  error,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFFF9A9A),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Pressable(
                onTap: controller.retry,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'Coba lagi',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: HarmoniaColors.accent,
                    ),
                  ),
                ),
              ),
              if (DebugLog.instance.enabled)
                Pressable(
                  onTap: () => unawaited(
                    copyDebugReport(
                      context,
                      contextLabel: 'Now Playing · ${song.title}',
                    ),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      AppIcons.copy,
                      size: 15,
                      color: HarmoniaColors.accent,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
