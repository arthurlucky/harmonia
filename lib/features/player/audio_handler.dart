import 'dart:async';

import 'package:audio_service/audio_service.dart' as audio;
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import '../../data/models/song.dart';
import '../../data/sources/audio_cache.dart';
import '../../data/sources/stream_resolver.dart';
import 'playback_engine.dart';

/// Real playback: `just_audio` for the audio, `audio_service` for the
/// notification, lock screen and media buttons.
///
/// The queue is owned here instead of in `just_audio`'s playlist API, because
/// every track needs a fresh stream URL that must be resolved lazily (URLs
/// expire after a few hours).
class HarmoniaAudioHandler extends audio.BaseAudioHandler
    with audio.QueueHandler, audio.SeekHandler
    implements PlaybackEngine {
  HarmoniaAudioHandler({
    AudioPlayer? player,
    StreamResolver? resolver,
    AudioCache? cache,
  })  : _player = player ?? AudioPlayer(),
        _resolver = resolver ?? StreamResolver(),
        _cache = cache {
    unawaited(_configureSession());
    _player.playerStateStream.listen(_onPlayerState);
    _player.positionStream.listen((Duration position) {
      if (!_worthEmitting(position)) return;
      _emit(_state.copyWith(position: position, buffered: _buffered));
    });
    _player.durationStream.listen((Duration? duration) {
      if (duration == null || duration == _state.duration) return;
      _emit(_state.copyWith(duration: duration));
    });
  }

  final AudioPlayer _player;
  final StreamResolver _resolver;
  final AudioCache? _cache;
  final StreamController<PlaybackState> _changes =
      StreamController<PlaybackState>.broadcast();

  PlaybackState _state = const PlaybackState();
  int _loadToken = 0;
  bool _disposed = false;

  Duration get _buffered => _player.bufferedPosition;

  // -------------------------------------------------------- PlaybackEngine

  @override
  PlaybackState get state => _state;

  @override
  Stream<PlaybackState> get changes => _changes.stream;

  @override
  Future<void> playQueue(List<Song> songs, int index) async {
    if (songs.isEmpty) return;
    int start = index;
    if (start < 0) start = 0;
    if (start >= songs.length) start = songs.length - 1;

    queue.add(songs.map(_mediaItem).toList(growable: false));
    _emit(
      _state.copyWith(
        queue: List<Song>.unmodifiable(songs),
        index: start,
        position: Duration.zero,
        buffered: Duration.zero,
        duration: songs[start].duration,
        clearError: true,
      ),
    );
    await _load(start, autoplay: true);
  }

  @override
  Future<void> toggle() async {
    if (_state.song == null) {
      if (_state.queue.isNotEmpty) await _load(_state.index, autoplay: true);
      return;
    }
    if (_player.playing) {
      await _player.pause();
      _emit(_state.copyWith(playing: false));
      return;
    }
    if (_state.phase == PlaybackPhase.completed) {
      await _player.seek(Duration.zero);
    }
    await _player.play();
    _emit(_state.copyWith(playing: true, clearError: true));
  }

  @override
  Future<void> next() async {
    if (_state.queue.isEmpty) return;
    int target = _state.index + 1;
    if (target >= _state.queue.length) {
      if (_state.repeat == QueueRepeat.off) return;
      target = 0;
    }
    if (_state.shuffle && _state.queue.length > 1) {
      target = _shuffledIndex(target);
    }
    await _load(target, autoplay: true);
  }

  @override
  Future<void> previous() async {
    if (_state.queue.isEmpty) return;
    if (_state.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    int target = _state.index - 1;
    if (target < 0) {
      if (_state.repeat == QueueRepeat.off) {
        await seek(Duration.zero);
        return;
      }
      target = _state.queue.length - 1;
    }
    await _load(target, autoplay: true);
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _emit(_state.copyWith(position: position));
  }

  @override
  Future<void> setRepeat(QueueRepeat mode) async {
    _emit(_state.copyWith(repeat: mode));
  }

  @override
  Future<void> setShuffle(bool enabled) async {
    _emit(_state.copyWith(shuffle: enabled));
  }

  @override
  Future<void> setSpeed(double speed) async {
    final double clamped = speed.clamp(0.5, 2.0).toDouble();
    _emit(_state.copyWith(speed: clamped));
    await _player.setSpeed(clamped);
  }

  @override
  Future<void> setSkipSilence(bool enabled) async {
    _emit(_state.copyWith(skipSilence: enabled));
    await _player.setSkipSilenceEnabled(enabled);
  }

  @override
  Future<void> retry() async {
    if (_state.queue.isEmpty || _state.index < 0) return;
    await _resolver.clearCache();
    await _load(_state.index, autoplay: true);
  }

  @override
  Future<void> disposeEngine() async {
    _disposed = true;
    _loadToken++;
    await _changes.close();
    await _player.dispose();
    _resolver.close();
  }

  // -------------------------------------------------- audio_service handlers

  @override
  Future<void> play() => toggle();

  @override
  Future<void> pause() async {
    await _player.pause();
    _emit(_state.copyWith(playing: false));
  }

  @override
  Future<void> stop() async {
    _loadToken++;
    await _player.stop();
    _emit(const PlaybackState());
  }

  @override
  Future<void> skipToNext() => next();

  @override
  Future<void> skipToPrevious() => previous();

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _state.queue.length) return;
    await _load(index, autoplay: true);
  }

  @override
  Future<void> setRepeatMode(audio.AudioServiceRepeatMode repeatMode) async {
    await setRepeat(
      switch (repeatMode) {
        audio.AudioServiceRepeatMode.none => QueueRepeat.off,
        audio.AudioServiceRepeatMode.all => QueueRepeat.all,
        audio.AudioServiceRepeatMode.one => QueueRepeat.one,
        audio.AudioServiceRepeatMode.group => QueueRepeat.all,
      },
    );
  }

  @override
  Future<void> setShuffleMode(audio.AudioServiceShuffleMode shuffleMode) async {
    await setShuffle(shuffleMode != audio.AudioServiceShuffleMode.none);
  }

  // ------------------------------------------------------------------ loading

  Future<void> _configureSession() async {
    try {
      final AudioSession session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } on Object {
      // Without a session we still get default focus handling from just_audio.
    }
  }

  Future<void> _load(int index, {required bool autoplay}) async {
    final int token = ++_loadToken;
    final Song song = _state.queue[index];
    _emit(
      _state.copyWith(
        index: index,
        position: Duration.zero,
        buffered: Duration.zero,
        duration: song.duration,
        phase: PlaybackPhase.loading,
        playing: autoplay,
        clearError: true,
      ),
    );
    mediaItem.add(_mediaItem(song));

    try {
      await _prepareSource(song, token);
      if (token != _loadToken || _disposed) return;
      await _player.setSpeed(_state.speed);
      if (token != _loadToken || _disposed) return;
      _emit(
        _state.copyWith(
          phase: PlaybackPhase.ready,
          duration: _player.duration ?? song.duration,
          playing: autoplay,
        ),
      );
      if (autoplay) await _player.play();
      unawaited(_prefetchNext(index));
    } on Object catch (error) {
      if (token != _loadToken || _disposed) return;
      _emit(
        _state.copyWith(
          phase: PlaybackPhase.error,
          playing: false,
          error: _describe(error),
        ),
      );
    }
  }

  Future<void> _prepareSource(Song song, int token) async {
    final ResolvedStream stream = await _resolver.resolveStream(song.id);
    if (token != _loadToken || _disposed) return;

    try {
      final AudioSource source = await _sourceFor(song, stream);
      await _player.setAudioSource(source);
    } on Object {
      if (token != _loadToken || _disposed) rethrow;
      // Clear any stale/corrupt stream or cached file, then try an alternate
      // backend once before surfacing a playback error.
      await _resolver.invalidate(song.id);
      await _cache?.deleteFor(song.id);
      final ResolvedStream fallback = await _resolver.resolveStream(
        song.id,
        bypassCache: true,
        skipNative: stream.source.startsWith('newpipe'),
      );
      if (token != _loadToken || _disposed) return;
      final AudioSource source = await _sourceFor(song, fallback);
      await _player.setAudioSource(source);
    }
  }

  Future<AudioSource> _sourceFor(Song song, ResolvedStream stream) async {
    final AudioCache? cache = _cache;
    if (cache != null) {
      return cache.sourceFor(
        song.id,
        stream.uri,
        headers: stream.headers,
        mimeType: stream.mimeType,
      );
    }
    return AudioSource.uri(stream.uri, headers: stream.headers);
  }

  Future<void> _prefetchNext(int index) async {
    final int next = index + 1;
    if (next < 0 || next >= _state.queue.length) return;
    await _resolver.prefetch(_state.queue[next].id);
  }

  // ------------------------------------------------------------------- events

  void _onPlayerState(PlayerState playerState) {
    if (_disposed) return;
    final PlaybackPhase phase = switch (playerState.processingState) {
      ProcessingState.idle => PlaybackPhase.idle,
      ProcessingState.loading => PlaybackPhase.loading,
      ProcessingState.buffering => PlaybackPhase.buffering,
      ProcessingState.ready => PlaybackPhase.ready,
      ProcessingState.completed => PlaybackPhase.completed,
    };

    _emit(
      _state.copyWith(
        phase: phase,
        playing: playerState.playing,
        buffered: _buffered,
      ),
    );

    if (phase == PlaybackPhase.completed) {
      if (_state.repeat == QueueRepeat.one) {
        unawaited(_restart());
      } else {
        unawaited(_advance());
      }
    }
  }

  Future<void> _restart() async {
    await _player.seek(Duration.zero);
    await _player.play();
  }

  Future<void> _advance() async {
    final bool canAdvance =
        _state.index + 1 < _state.queue.length ||
        _state.repeat == QueueRepeat.all;
    if (!canAdvance) {
      _emit(_state.copyWith(playing: false));
      return;
    }
    await next();
  }

  int _shuffledIndex(int avoid) {
    final int length = _state.queue.length;
    if (length <= 1) return avoid;
    int candidate = avoid;
    int guard = 0;
    while (candidate == avoid && guard < 8) {
      candidate =
          (_state.index + 1 + DateTime.now().microsecond % length) % length;
      guard++;
    }
    return candidate;
  }

  bool _worthEmitting(Duration position) {
    final int delta = position.inMilliseconds - _state.position.inMilliseconds;
    return delta.abs() > 400;
  }

  String _describe(Object error) {
    if (error is StreamUnavailable) return error.message;
    return 'Gagal memuat audio. Coba lagu lain.';
  }

  void _emit(PlaybackState next) {
    _state = next;
    if (_changes.isClosed) return;
    _changes.add(next);
    _broadcastServiceState();
  }

  void _broadcastServiceState() {
    final PlaybackState state = _state;
    playbackState.add(
      audio.PlaybackState(
        controls: <audio.MediaControl>[
          audio.MediaControl.skipToPrevious,
          state.playing ? audio.MediaControl.pause : audio.MediaControl.play,
          audio.MediaControl.skipToNext,
        ],
        systemActions: const <audio.MediaAction>{audio.MediaAction.seek},
        androidCompactActionIndices: const <int>[0, 1, 2],
        processingState: switch (state.phase) {
          PlaybackPhase.idle => audio.AudioProcessingState.idle,
          PlaybackPhase.loading => audio.AudioProcessingState.loading,
          PlaybackPhase.buffering => audio.AudioProcessingState.buffering,
          PlaybackPhase.ready => audio.AudioProcessingState.ready,
          PlaybackPhase.completed => audio.AudioProcessingState.completed,
          PlaybackPhase.error => audio.AudioProcessingState.error,
        },
        playing: state.playing,
        updatePosition: state.position,
        bufferedPosition: state.buffered,
        speed: 1.0,
        queueIndex: state.index < 0 ? null : state.index,
        repeatMode: switch (state.repeat) {
          QueueRepeat.off => audio.AudioServiceRepeatMode.none,
          QueueRepeat.all => audio.AudioServiceRepeatMode.all,
          QueueRepeat.one => audio.AudioServiceRepeatMode.one,
        },
        shuffleMode: state.shuffle
            ? audio.AudioServiceShuffleMode.all
            : audio.AudioServiceShuffleMode.none,
        errorMessage: state.error,
      ),
    );
  }

  audio.MediaItem _mediaItem(Song song) {
    final String? thumbnail = song.thumbnailUrl;
    return audio.MediaItem(
      id: song.id,
      title: song.title,
      artist: song.artist,
      album: song.album,
      duration: song.duration == Duration.zero ? null : song.duration,
      artUri: thumbnail == null ? null : Uri.tryParse(thumbnail),
      extras: <String, Object?>{'videoId': song.id},
    );
  }
}
