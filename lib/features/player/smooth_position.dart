import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'playback_engine.dart';

/// Rebuilds [builder] every frame with a playback position that is
/// interpolated between engine updates.
///
/// The engine only reports the position every few hundred milliseconds,
/// which makes progress bars and lyric fills look steppy. This widget keeps
/// the last reported position as an anchor and advances it with a [Ticker]
/// while audio is actually playing; when paused the ticker is stopped, so it
/// costs nothing.
class SmoothPosition extends StatefulWidget {
  const SmoothPosition({
    required this.playback,
    required this.builder,
    super.key,
  });

  final PlaybackState playback;
  final Widget Function(BuildContext context, Duration position) builder;

  @override
  State<SmoothPosition> createState() => _SmoothPositionState();
}

class _SmoothPositionState extends State<SmoothPosition>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final ValueNotifier<Duration> _clock = ValueNotifier<Duration>(Duration.zero);

  Duration _anchor = Duration.zero;
  DateTime _anchorAt = DateTime.now();
  bool _playing = false;
  double _speed = 1;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SmoothPosition oldWidget) {
    super.didUpdateWidget(oldWidget);
    final PlaybackState a = oldWidget.playback;
    final PlaybackState b = widget.playback;
    if (a.position != b.position ||
        a.playing != b.playing ||
        a.speed != b.speed ||
        a.phase != b.phase ||
        a.song?.id != b.song?.id) {
      _sync();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  void _sync() {
    final PlaybackState p = widget.playback;
    _anchor = p.position;
    _anchorAt = DateTime.now();
    _playing = p.playing && !p.isLoading;
    _speed = p.speed;
    _clock.value = _anchor;
    if (_playing && !_ticker.isActive) {
      _ticker.start();
    } else if (!_playing && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final int micros = DateTime.now().difference(_anchorAt).inMicroseconds;
    Duration now = _anchor + Duration(microseconds: (micros * _speed).round());
    final Duration max = widget.playback.duration;
    if (max > Duration.zero && now > max) now = max;
    _clock.value = now;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: _clock,
      builder: (BuildContext context, Duration position, Widget? child) =>
          widget.builder(context, position),
    );
  }
}
