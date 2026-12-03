import 'dart:async';

import '../../data/db/local_store.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/lyrics.dart';
import '../../data/models/song.dart';
import '../../data/repositories/lyrics_repository.dart';
import '../../data/sources/palette_extractor.dart';
import '../../platform/system_bridge.dart';
import '../player/playback_engine.dart';

/// Feeds the native Dynamic Island overlay with what is playing.
///
/// Deliberately independent of the widget tree: when Harmonia is in the
/// background the UI is not built, but the Dart isolate keeps running next to
/// the audio service, so this object (created in `main`) keeps the overlay
/// current.
///
/// To keep the channel quiet it only sends when something visible changes (the
/// song, play state, lyric line, duration) or when the position jumped, for
/// example after a seek. Between updates the native side advances the progress
/// bar by itself.
class DynamicIslandService {
  DynamicIslandService({
    required this.engine,
    required this.store,
    required this.lyrics,
    SystemBridge? bridge,
  }) : _bridge = bridge ?? SystemBridge.instance;

  final PlaybackEngine engine;
  final LocalStore store;
  final LyricsRepository lyrics;
  final SystemBridge _bridge;

  StreamSubscription<PlaybackState>? _playbackSub;
  StreamSubscription<Map<String, Object?>>? _settingsSub;

  AppSettings _settings = const AppSettings();

  String? _songId;
  Lyrics? _lyrics;
  int _lyricsToken = 0;
  int? _accent;

  // What was last sent, to detect meaningful changes.
  String? _sentSongId;
  bool? _sentPlaying;
  String _sentLyric = '';
  int _sentDurationMs = -1;
  int _sentAccent = 0;
  int _sentPositionMs = 0;
  DateTime _sentAt = DateTime.now();
  bool _hidden = true;

  void start() {
    _settingsSub = store.watchSettings().listen(
      (Map<String, Object?> map) {
        _settings = AppSettings.fromMap(map);
        unawaited(_applySettings());
      },
    );
    _playbackSub = engine.changes.listen(_onPlayback);
  }

  Future<void> dispose() async {
    await _playbackSub?.cancel();
    await _settingsSub?.cancel();
  }

  Future<void> _applySettings() async {
    if (!_settings.islandEnabled) {
      if (!_hidden) await _bridge.islandHide();
      _hidden = true;
      return;
    }
    await _bridge.islandConfigure(<String, Object?>{
      'enabled': true,
      'preset': _settings.islandPreset.name,
      'style': _settings.islandStyle.name,
      'onlyBackground': _settings.islandOnlyBackground,
      'showLyrics': _settings.islandShowLyrics,
      'offsetDp': _settings.islandOffsetDp,
      'scale': _settings.islandScale,
    });
    // Re-send the current track so a freshly enabled island appears at once.
    _sentSongId = null;
    _onPlayback(engine.state);
  }

  void _onPlayback(PlaybackState state) {
    if (!_settings.islandEnabled) return;
    final Song? song = state.song;
    if (song == null) {
      if (!_hidden) {
        _hidden = true;
        _songId = null;
        _sentSongId = null;
        unawaited(_bridge.islandHide());
      }
      return;
    }

    if (song.id != _songId) {
      _songId = song.id;
      _lyrics = null;
      _accent = null;
      unawaited(_loadLyrics(song));
      unawaited(_loadAccent(song));
    }

    final String lyric = _currentLyric(state);
    final int durationMs = (state.duration > Duration.zero
            ? state.duration
            : song.duration)
        .inMilliseconds;
    final int accent = _accent ?? 0;

    final DateTime now = DateTime.now();
    final int predicted = _sentPlaying == true
        ? _sentPositionMs +
              (now.difference(_sentAt).inMilliseconds * state.speed).round()
        : _sentPositionMs;
    final bool jumped =
        (state.position.inMilliseconds - predicted).abs() > 1500;

    final bool changed =
        song.id != _sentSongId ||
        state.playing != _sentPlaying ||
        lyric != _sentLyric ||
        durationMs != _sentDurationMs ||
        accent != _sentAccent;

    if (!changed && !jumped) return;

    _sentSongId = song.id;
    _sentPlaying = state.playing;
    _sentLyric = lyric;
    _sentDurationMs = durationMs;
    _sentAccent = accent;
    _sentPositionMs = state.position.inMilliseconds;
    _sentAt = now;
    _hidden = false;

    unawaited(
      _bridge.islandUpdate(<String, Object?>{
        'title': song.title,
        'artist': song.artist,
        'artworkUrl': song.thumbnailUrl,
        'playing': state.playing && !state.isLoading,
        'positionMs': state.position.inMilliseconds,
        'durationMs': durationMs,
        'speed': state.speed,
        'lyric': lyric,
        'accent': accent,
      }),
    );
  }

  String _currentLyric(PlaybackState state) {
    if (!_settings.islandShowLyrics) return '';
    final Lyrics? current = _lyrics;
    if (current == null || !current.isSynced) return '';
    final int index = current.indexAt(
      state.position + Duration(milliseconds: _settings.lyricsOffsetMs),
    );
    return index < 0 ? '' : current.lines[index].text;
  }

  Future<void> _loadLyrics(Song song) async {
    final int token = ++_lyricsToken;
    try {
      final Lyrics? result = await lyrics.fetchLyrics(
        song,
        lyricsHost: _settings.lyricsHost.isEmpty ? null : _settings.lyricsHost,
        source: _settings.lyricsSource,
      );
      if (token != _lyricsToken || song.id != _songId) return;
      _lyrics = result;
      _onPlayback(engine.state);
    } on Object {
      // Lyrics are optional on the island.
    }
  }

  Future<void> _loadAccent(Song song) async {
    final SongGradient gradient = await PaletteExtractor.load(
      song.thumbnailUrl,
      song.id,
    );
    if (song.id != _songId) return;
    _accent = gradient.accent.toARGB32();
    _onPlayback(engine.state);
  }
}
