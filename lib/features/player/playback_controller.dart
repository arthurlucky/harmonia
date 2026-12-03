import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/audio_quality.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import 'audio_handler.dart';
import 'playback_engine.dart';

export 'playback_engine.dart';

/// The engine used by the app. `main()` overrides it with the real
/// `audio_service` handler; tests override it with a silent fake.
final Provider<PlaybackEngine> playbackEngineProvider = Provider<PlaybackEngine>(
  (ref) => HarmoniaAudioHandler(),
);

/// Riverpod-facing wrapper around [PlaybackEngine].
///
/// Keeping this thin means widgets never touch the audio plugin directly, and
/// widget tests can run without the platform channels.
class PlaybackController extends Notifier<PlaybackState> {
  StreamSubscription<PlaybackState>? _subscription;
  String? _recordedId;

  @override
  PlaybackState build() {
    final PlaybackEngine engine = ref.watch(playbackEngineProvider);
    _subscription = engine.changes.listen(_onEngineState);
    ref.onDispose(() => _subscription?.cancel());
    return engine.state;
  }

  void _onEngineState(PlaybackState next) {
    state = next;
    final Song? song = next.song;
    if (song != null && song.id != _recordedId) {
      _recordedId = song.id;
      unawaited(ref.read(libraryRepositoryProvider).recordPlay(song));
    }
  }

  PlaybackEngine get _engine => ref.read(playbackEngineProvider);

  void play(Song song) => unawaited(playAll(<Song>[song]));

  Future<void> playAll(
    List<Song> songs, {
    int startIndex = 0,
    String? label,
  }) async {
    if (songs.isEmpty) return;
    _recordedId = null;
    await _engine.playQueue(songs, startIndex, label: label);
    state = _engine.state;
  }

  /// Applies a new queue order (drag-and-drop, sort) without interrupting
  /// playback.
  void reorder(List<Song> ordered) => unawaited(_engine.reorderQueue(ordered));

  void removeAt(int index) => unawaited(_engine.removeFromQueue(index));

  void enqueue(Song song, {bool next = false}) =>
      unawaited(_engine.addToQueue(song, next: next));

  void setQuality(AudioQuality quality) =>
      unawaited(_engine.setQuality(quality));

  void togglePlayPause() => unawaited(_engine.toggle());

  void pause() => unawaited(_engine.pause());

  void next() => unawaited(_engine.next());

  void previous() => unawaited(_engine.previous());

  void seek(Duration position) => unawaited(_engine.seek(position));

  void setRepeat(QueueRepeat mode) => unawaited(_engine.setRepeat(mode));

  void setShuffle(bool enabled) => unawaited(_engine.setShuffle(enabled));

  void setSpeed(double speed) => unawaited(_engine.setSpeed(speed));

  void setSkipSilence(bool enabled) =>
      unawaited(_engine.setSkipSilence(enabled));

  void retry() => unawaited(_engine.retry());

  void stop() {
    _recordedId = null;
    unawaited(_engine.stop());
  }

}

final NotifierProvider<PlaybackController, PlaybackState>
playbackControllerProvider =
    NotifierProvider<PlaybackController, PlaybackState>(
      PlaybackController.new,
    );
