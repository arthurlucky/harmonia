import 'dart:async';

import '../../data/models/audio_quality.dart';
import '../../data/models/song.dart';
import 'playback_engine.dart';

/// In-memory [PlaybackEngine] used by widget tests: no audio, no plugins.
class FakePlaybackEngine implements PlaybackEngine {
  FakePlaybackEngine();

  final StreamController<PlaybackState> _changes =
      StreamController<PlaybackState>.broadcast();
  PlaybackState _state = const PlaybackState();

  @override
  PlaybackState get state => _state;

  @override
  Stream<PlaybackState> get changes => _changes.stream;

  @override
  Future<void> playQueue(List<Song> songs, int index, {String? label}) async {
    int start = index;
    if (start < 0) start = 0;
    if (start >= songs.length) start = songs.length - 1;
    _emit(
      _state.copyWith(
        queue: List<Song>.unmodifiable(songs),
        index: start,
        playing: true,
        phase: PlaybackPhase.ready,
        position: Duration.zero,
        duration: songs[start].duration,
        queueLabel: label,
        clearQueueLabel: label == null,
      ),
    );
  }

  @override
  Future<void> toggle() async {
    _emit(
      _state.copyWith(
        playing: !_state.playing,
        phase: _state.phase == PlaybackPhase.idle
            ? PlaybackPhase.ready
            : _state.phase,
      ),
    );
  }

  @override
  Future<void> next() async {
    if (_state.index + 1 >= _state.queue.length) return;
    _emit(
      _state.copyWith(
        index: _state.index + 1,
        position: Duration.zero,
        duration: _state.queue[_state.index + 1].duration,
      ),
    );
  }

  @override
  Future<void> previous() async {
    if (_state.index <= 0) return;
    _emit(
      _state.copyWith(
        index: _state.index - 1,
        position: Duration.zero,
        duration: _state.queue[_state.index - 1].duration,
      ),
    );
  }

  @override
  Future<void> seek(Duration position) async {
    _emit(_state.copyWith(position: position));
  }

  @override
  Future<void> stop() async => _emit(const PlaybackState());

  @override
  Future<void> setRepeat(QueueRepeat mode) async {
    _emit(_state.copyWith(repeat: mode));
  }

  @override
  Future<void> setShuffle(bool enabled) async {
    _emit(_state.copyWith(shuffle: enabled));
  }

  @override
  Future<void> pause() async {
    _emit(_state.copyWith(playing: false));
  }

  @override
  Future<void> setSpeed(double speed) async {
    _emit(_state.copyWith(speed: speed.clamp(0.5, 2.0).toDouble()));
  }

  @override
  Future<void> setSkipSilence(bool enabled) async {
    _emit(_state.copyWith(skipSilence: enabled));
  }

  AudioQuality quality = AudioQuality.auto;

  @override
  Future<void> setQuality(AudioQuality value) async {
    quality = value;
  }

  @override
  Future<void> reorderQueue(List<Song> ordered) async {
    if (ordered.length != _state.queue.length) return;
    final Song? current = _state.song;
    int index = _state.index;
    if (current != null) {
      final int found = ordered.indexWhere((Song s) => s.id == current.id);
      if (found >= 0) index = found;
    }
    _emit(_state.copyWith(queue: List<Song>.unmodifiable(ordered), index: index));
  }

  @override
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _state.queue.length) return;
    final List<Song> next = List<Song>.of(_state.queue)..removeAt(index);
    if (next.isEmpty) {
      _emit(const PlaybackState());
      return;
    }
    int newIndex = _state.index;
    if (index < _state.index) {
      newIndex = _state.index - 1;
    } else if (index == _state.index && newIndex >= next.length) {
      newIndex = next.length - 1;
    }
    _emit(_state.copyWith(queue: next, index: newIndex));
  }

  @override
  Future<void> addToQueue(Song song, {bool next = false}) async {
    if (_state.queue.isEmpty) {
      await playQueue(<Song>[song], 0);
      return;
    }
    final int at = next ? _state.index + 1 : _state.queue.length;
    final List<Song> updated = List<Song>.of(_state.queue)
      ..insert(at.clamp(0, _state.queue.length).toInt(), song);
    _emit(_state.copyWith(queue: updated));
  }

  @override
  Future<void> retry() async {
    if (_state.song == null) return;
    _emit(
      _state.copyWith(phase: PlaybackPhase.ready, clearError: true),
    );
  }

  @override
  Future<void> disposeEngine() async {
    await _changes.close();
  }

  void _emit(PlaybackState next) {
    _state = next;
    if (_changes.isClosed) return;
    _changes.add(next);
  }
}
