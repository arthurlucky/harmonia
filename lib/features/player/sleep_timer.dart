import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'playback_controller.dart';

/// Snapshot of the sleep timer.
class SleepTimerState {
  const SleepTimerState({this.endsAt, this.total});

  /// When playback should stop, or `null` when the timer is off.
  final DateTime? endsAt;

  /// The duration the user picked, used to highlight the active chip.
  final Duration? total;

  bool get isActive => endsAt != null;

  Duration get remaining {
    final DateTime? end = endsAt;
    if (end == null) return Duration.zero;
    final Duration left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }
}

/// Pauses playback after a chosen delay, then turns itself off.
class SleepTimerController extends Notifier<SleepTimerState> {
  Timer? _ticker;

  @override
  SleepTimerState build() {
    ref.onDispose(() {
      _ticker?.cancel();
      _ticker = null;
    });
    return const SleepTimerState();
  }

  void start(Duration duration) {
    _ticker?.cancel();
    if (duration <= Duration.zero) {
      state = const SleepTimerState();
      return;
    }
    final DateTime end = DateTime.now().add(duration);
    state = SleepTimerState(endsAt: end, total: duration);
    _ticker = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!end.isAfter(DateTime.now())) {
        timer.cancel();
        _ticker = null;
        state = const SleepTimerState();
        ref.read(playbackControllerProvider.notifier).pause();
        return;
      }
      state = SleepTimerState(endsAt: end, total: duration);
    });
  }

  void cancel() {
    _ticker?.cancel();
    _ticker = null;
    state = const SleepTimerState();
  }
}

final NotifierProvider<SleepTimerController, SleepTimerState>
sleepTimerProvider =
    NotifierProvider<SleepTimerController, SleepTimerState>(
      SleepTimerController.new,
    );
