import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';

/// What the (currently simulated) player is doing.
class PlaybackState {
  const PlaybackState({
    this.song,
    this.isPlaying = false,
    this.position = Duration.zero,
  });

  final Song? song;
  final bool isPlaying;
  final Duration position;

  bool get hasSong => song != null;

  PlaybackState copyWith({
    Song? song,
    bool? isPlaying,
    Duration? position,
  }) {
    return PlaybackState(
      song: song ?? this.song,
      isPlaying: isPlaying ?? this.isPlaying,
      position: position ?? this.position,
    );
  }
}

/// M1 placeholder for the real player.
///
/// It keeps the queue-less "current song" state so the shell, mini player and
/// now-playing screen can be wired up today; M3 replaces the body of these
/// methods with `just_audio` calls.
class PlaybackController extends Notifier<PlaybackState> {
  @override
  PlaybackState build() => const PlaybackState();

  void play(Song song) {
    state = PlaybackState(song: song, isPlaying: true);
    unawaited(ref.read(libraryRepositoryProvider).recordPlay(song));
  }

  void togglePlayPause() {
    if (!state.hasSong) return;
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  void stop() {
    state = const PlaybackState();
  }
}

final NotifierProvider<PlaybackController, PlaybackState>
playbackControllerProvider =
    NotifierProvider<PlaybackController, PlaybackState>(
      PlaybackController.new,
    );
