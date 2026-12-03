import '../../data/models/audio_quality.dart';
import '../../data/models/song.dart';

/// Playback order for the queue.
enum QueueRepeat { off, all, one }

/// Coarse transport state, independent of the audio plugin.
enum PlaybackPhase { idle, loading, buffering, ready, completed, error }

/// A snapshot of the player, safe to rebuild widgets from.
class PlaybackState {
  const PlaybackState({
    this.queue = const <Song>[],
    this.index = -1,
    this.playing = false,
    this.position = Duration.zero,
    this.buffered = Duration.zero,
    this.duration = Duration.zero,
    this.phase = PlaybackPhase.idle,
    this.repeat = QueueRepeat.off,
    this.shuffle = false,
    this.speed = 1,
    this.skipSilence = false,
    this.error,
    this.queueLabel,
  });

  final List<Song> queue;
  final int index;
  final bool playing;
  final Duration position;
  final Duration buffered;
  final Duration duration;
  final PlaybackPhase phase;
  final QueueRepeat repeat;
  final bool shuffle;

  /// Playback rate, 1 = normal speed.
  final double speed;

  /// Whether Android should trim silent gaps between tracks.
  final bool skipSilence;
  final String? error;

  /// Where the queue came from (playlist, album, shelf), shown on Now Playing.
  final String? queueLabel;

  Song? get song {
    if (index < 0 || index >= queue.length) return null;
    return queue[index];
  }

  bool get hasSong => song != null;

  bool get isPlaying => playing;

  bool get isLoading =>
      phase == PlaybackPhase.loading || phase == PlaybackPhase.buffering;

  bool get hasNext =>
      index >= 0 && (index + 1 < queue.length || repeat == QueueRepeat.all);

  bool get hasPrevious => index > 0 || repeat == QueueRepeat.all;

  double get progress {
    if (duration.inMilliseconds <= 0) return 0;
    return (position.inMilliseconds / duration.inMilliseconds)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  PlaybackState copyWith({
    List<Song>? queue,
    int? index,
    bool? playing,
    Duration? position,
    Duration? buffered,
    Duration? duration,
    PlaybackPhase? phase,
    QueueRepeat? repeat,
    bool? shuffle,
    double? speed,
    bool? skipSilence,
    String? error,
    bool clearError = false,
    String? queueLabel,
    bool clearQueueLabel = false,
  }) {
    return PlaybackState(
      queue: queue ?? this.queue,
      index: index ?? this.index,
      playing: playing ?? this.playing,
      position: position ?? this.position,
      buffered: buffered ?? this.buffered,
      duration: duration ?? this.duration,
      phase: phase ?? this.phase,
      repeat: repeat ?? this.repeat,
      shuffle: shuffle ?? this.shuffle,
      speed: speed ?? this.speed,
      skipSilence: skipSilence ?? this.skipSilence,
      error: clearError ? null : (error ?? this.error),
      queueLabel: clearQueueLabel ? null : (queueLabel ?? this.queueLabel),
    );
  }
}

/// The transport surface the UI talks to.
///
/// Implemented for real by the `audio_service` handler and by an in-memory
/// stand-in for widget tests.
abstract class PlaybackEngine {
  PlaybackState get state;

  Stream<PlaybackState> get changes;

  Future<void> playQueue(List<Song> songs, int index, {String? label});

  Future<void> toggle();

  Future<void> pause();

  Future<void> next();

  Future<void> previous();

  Future<void> seek(Duration position);

  Future<void> stop();

  Future<void> setRepeat(QueueRepeat mode);

  Future<void> setShuffle(bool enabled);

  /// Changes the playback rate (1 = normal). Values are clamped to 0.5–2.0.
  Future<void> setSpeed(double speed);

  /// Enables Android's silence trimming for the current and future tracks.
  Future<void> setSkipSilence(bool enabled);

  /// Replaces the queue order with [ordered] (same songs, new order) while
  /// keeping the current track playing.
  Future<void> reorderQueue(List<Song> ordered);

  /// Removes the queue entry at [index]. Removing the current track moves on
  /// to the next one.
  Future<void> removeFromQueue(int index);

  /// Adds [song] to the end of the queue, or right after the current track
  /// when [next] is true.
  Future<void> addToQueue(Song song, {bool next = false});

  /// Chooses which rendition new tracks are resolved to. The track that is
  /// already playing keeps its stream.
  Future<void> setQuality(AudioQuality quality);

  /// Re-resolves the current track's stream and reloads it, e.g. after an
  /// error or when a cached URL has expired.
  Future<void> retry();

  Future<void> disposeEngine();
}
