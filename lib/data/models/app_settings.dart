/// User preferences persisted in sembast.
class AppSettings {
  const AppSettings({
    this.deleteAudioAfterPlay = true,
    this.prefetchNext = false,
    this.lyricsHost = '',
    this.lyricsOffsetMs = 0,
  });

  final bool deleteAudioAfterPlay;
  final bool prefetchNext;
  final String lyricsHost;
  final int lyricsOffsetMs;

  AppSettings copyWith({
    bool? deleteAudioAfterPlay,
    bool? prefetchNext,
    String? lyricsHost,
    int? lyricsOffsetMs,
  }) =>
      AppSettings(
        deleteAudioAfterPlay: deleteAudioAfterPlay ?? this.deleteAudioAfterPlay,
        prefetchNext: prefetchNext ?? this.prefetchNext,
        lyricsHost: lyricsHost ?? this.lyricsHost,
        lyricsOffsetMs: lyricsOffsetMs ?? this.lyricsOffsetMs,
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'deleteAudioAfterPlay': deleteAudioAfterPlay,
        'prefetchNext': prefetchNext,
        'lyricsHost': lyricsHost,
        'lyricsOffsetMs': lyricsOffsetMs,
      };

  static AppSettings fromMap(Map<String, Object?> map) => AppSettings(
        deleteAudioAfterPlay: map['deleteAudioAfterPlay'] as bool? ?? true,
        prefetchNext: map['prefetchNext'] as bool? ?? false,
        lyricsHost: map['lyricsHost'] as String? ?? '',
        lyricsOffsetMs: map['lyricsOffsetMs'] as int? ?? 0,
      );
}