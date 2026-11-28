import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';

/// What the player is doing.
///
/// M2 keeps a real queue but still simulates the transport; M3 swaps the body
/// of [PlaybackController] for `just_audio` while keeping this state shape.
class PlaybackState {
  const PlaybackState({
    this.queue = const <Song>[],
    this.index = -1,
    this.isPlaying = false,
    this.position = Duration.zero,
  });

  final List<Song> queue;
  final int index;
  final bool isPlaying;
  final Duration position;

  Song? get song {
    if (index < 0 || index >= queue.length) return null;
    return queue[index];
  }

  bool get hasSong => song != null;

  bool get hasNext => index >= 0 && index + 1 < queue.length;

  bool get hasPrevious => index > 0;

  PlaybackState copyWith({
    List<Song>? queue,
    int? index,
    bool? isPlaying,
    Duration? position,
  }) {
    return PlaybackState(
      queue: queue ?? this.queue,
      index: index ?? this.index,
      isPlaying: isPlaying ?? this.isPlaying,
      position: position ?? this.position,
    );
  }
}

class PlaybackController extends Notifier<PlaybackState> {
  @override
  PlaybackState build() => const PlaybackState();

  void play(Song song) => playAll(<Song>[song]);

  /// Starts [songs] at [startIndex]; the whole list becomes the queue.
  void playAll(List<Song> songs, {int startIndex = 0}) {
    if (songs.isEmpty) return;
    int index = startIndex;
    if (index < 0) index = 0;
    if (index >= songs.length) index = songs.length - 1;
    state = PlaybackState(
      queue: List<Song>.unmodifiable(songs),
      index: index,
      isPlaying: true,
    );
    _record(songs[index]);
  }

  void togglePlayPause() {
    if (!state.hasSong) return;
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  void next() {
    if (!state.hasNext) return;
    final PlaybackState next = state.copyWith(
      index: state.index + 1,
      position: Duration.zero,
      isPlaying: true,
    );
    state = next;
    final Song? song = next.song;
    if (song != null) _record(song);
  }

  void previous() {
    if (!state.hasPrevious) return;
    final PlaybackState previous = state.copyWith(
      index: state.index - 1,
      position: Duration.zero,
      isPlaying: true,
    );
    state = previous;
    final Song? song = previous.song;
    if (song != null) _record(song);
  }

  void stop() {
    state = const PlaybackState();
  }

  void _record(Song song) {
    unawaited(ref.read(libraryRepositoryProvider).recordPlay(song));
  }
}

final NotifierProvider<PlaybackController, PlaybackState>
playbackControllerProvider =
    NotifierProvider<PlaybackController, PlaybackState>(
      PlaybackController.new,
    );
