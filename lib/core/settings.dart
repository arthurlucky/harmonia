import 'package:harmonia/data/db/local_store.dart';

/// App settings persisted to disk.
class AppSettings {
  const AppSettings({
    this.deleteAudioAfterPlay = true,
    this.lyricsHost = '',
    this.lyricsOffsetMs = 0,
  });

  final bool deleteAudioAfterPlay;
  final String lyricsHost;
  final int lyricsOffsetMs;

  Map<String, Object?> toMap() => <String, Object?>{
    'deleteAudioAfterPlay': deleteAudioAfterPlay,
    'lyricsHost': lyricsHost,
    'lyricsOffsetMs': lyricsOffsetMs,
  };

  static AppSettings fromMap(Map<String, Object?> map) => AppSettings(
    deleteAudioAfterPlay: map['deleteAudioAfterPlay'] as bool? ?? true,
    lyricsHost: map['lyricsHost'] as String? ?? '',
    lyricsOffsetMs: map['lyricsOffsetMs'] as int? ?? 0,
  );

  AppSettings copyWith({
    bool? deleteAudioAfterPlay,
    String? lyricsHost,
    int? lyricsOffsetMs,
  }) =>
      AppSettings(
        deleteAudioAfterPlay: deleteAudioAfterPlay ?? this.deleteAudioAfterPlay,
        lyricsHost: lyricsHost ?? this.lyricsHost,
        lyricsOffsetMs: lyricsOffsetMs ?? this.lyricsOffsetMs,
      );
}

/// Syncs app settings with the database and provides them to the UI.
class SettingsService {
  SettingsService(this._store);

  final LocalStore _store;
  AppSettings _current = const AppSettings();

  AppSettings get current => _current;

  Stream<AppSettings> get changes async* {
    yield _current;
    yield* _store.watchSettings().map(AppSettings.fromMap);
  }

  Future<void> load() async {
    final Map<String, Object?> map = await _store.readSettings();
    _current = AppSettings.fromMap(map);
  }

  Future<void> update(AppSettings next) async {
    _current = next;
    await _store.writeSetting(next.toMap());
  }
}
