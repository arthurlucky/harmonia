import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether Now Playing shows the lyrics layout (true) or the artwork layout.
///
/// A provider rather than local state so the Dynamic Island's lyrics button
/// and the mini player can open Now Playing straight into lyrics.
class NowPlayingLyricsMode extends Notifier<bool> {
  @override
  bool build() => false;

  void show() => state = true;

  void hide() => state = false;

  void toggle() => state = !state;
}

final NotifierProvider<NowPlayingLyricsMode, bool> nowPlayingLyricsModeProvider =
    NotifierProvider<NowPlayingLyricsMode, bool>(NowPlayingLyricsMode.new);
