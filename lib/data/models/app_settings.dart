import 'audio_quality.dart';

/// Which lyrics provider to ask first.
enum LyricsSourcePref {
  auto,
  lyricsPlus,
  lrcLib;

  static LyricsSourcePref parse(Object? raw) {
    for (final LyricsSourcePref value in LyricsSourcePref.values) {
      if (value.name == raw) return value;
    }
    return LyricsSourcePref.auto;
  }

  String get label => switch (this) {
    LyricsSourcePref.auto => 'Otomatis',
    LyricsSourcePref.lyricsPlus => 'BiniLyrics',
    LyricsSourcePref.lrcLib => 'LRCLIB',
  };
}

/// Ready-made looks for the Dynamic Island overlay.
enum IslandPreset {
  iphone,
  glass,
  colorful,
  minimal;

  static IslandPreset parse(Object? raw) {
    for (final IslandPreset value in IslandPreset.values) {
      if (value.name == raw) return value;
    }
    return IslandPreset.iphone;
  }

  String get label => switch (this) {
    IslandPreset.iphone => 'iPhone',
    IslandPreset.glass => 'Kaca',
    IslandPreset.colorful => 'Berwarna',
    IslandPreset.minimal => 'Minimal',
  };
}

/// Overlay shape for the Dynamic Island.
enum IslandStyle {
  classic,
  floating;

  static IslandStyle parse(Object? raw) {
    for (final IslandStyle value in IslandStyle.values) {
      if (value.name == raw) return value;
    }
    return IslandStyle.classic;
  }

  String get label => switch (this) {
    IslandStyle.classic => 'Klasik',
    IslandStyle.floating => 'Mengambang',
  };
}

/// User preferences persisted in sembast.
class AppSettings {
  const AppSettings({
    this.deleteAudioAfterPlay = true,
    this.prefetchNext = false,
    this.lyricsHost = '',
    this.lyricsOffsetMs = 0,
    this.debugMode = false,
    this.audioQuality = AudioQuality.auto,
    this.lyricsSource = LyricsSourcePref.auto,
    this.lyricsTranslate = false,
    this.lyricsRomanize = false,
    this.lyricsFollowAgent = true,
    this.lyricsShowInterval = true,
    this.translateTarget = 'id',
    this.islandEnabled = false,
    this.islandPreset = IslandPreset.iphone,
    this.islandStyle = IslandStyle.classic,
    this.islandOnlyBackground = true,
    this.islandShowLyrics = true,
    this.islandOffsetDp = 6,
    this.islandScale = 1.0,
  });

  final bool deleteAudioAfterPlay;
  final bool prefetchNext;
  final String lyricsHost;
  final int lyricsOffsetMs;
  final bool debugMode;
  final AudioQuality audioQuality;

  final LyricsSourcePref lyricsSource;
  final bool lyricsTranslate;
  final bool lyricsRomanize;
  final bool lyricsFollowAgent;
  final bool lyricsShowInterval;
  final String translateTarget;

  final bool islandEnabled;
  final IslandPreset islandPreset;
  final IslandStyle islandStyle;
  final bool islandOnlyBackground;
  final bool islandShowLyrics;
  final int islandOffsetDp;
  final double islandScale;

  AppSettings copyWith({
    bool? deleteAudioAfterPlay,
    bool? prefetchNext,
    String? lyricsHost,
    int? lyricsOffsetMs,
    bool? debugMode,
    AudioQuality? audioQuality,
    LyricsSourcePref? lyricsSource,
    bool? lyricsTranslate,
    bool? lyricsRomanize,
    bool? lyricsFollowAgent,
    bool? lyricsShowInterval,
    String? translateTarget,
    bool? islandEnabled,
    IslandPreset? islandPreset,
    IslandStyle? islandStyle,
    bool? islandOnlyBackground,
    bool? islandShowLyrics,
    int? islandOffsetDp,
    double? islandScale,
  }) => AppSettings(
    deleteAudioAfterPlay: deleteAudioAfterPlay ?? this.deleteAudioAfterPlay,
    prefetchNext: prefetchNext ?? this.prefetchNext,
    lyricsHost: lyricsHost ?? this.lyricsHost,
    lyricsOffsetMs: lyricsOffsetMs ?? this.lyricsOffsetMs,
    debugMode: debugMode ?? this.debugMode,
    audioQuality: audioQuality ?? this.audioQuality,
    lyricsSource: lyricsSource ?? this.lyricsSource,
    lyricsTranslate: lyricsTranslate ?? this.lyricsTranslate,
    lyricsRomanize: lyricsRomanize ?? this.lyricsRomanize,
    lyricsFollowAgent: lyricsFollowAgent ?? this.lyricsFollowAgent,
    lyricsShowInterval: lyricsShowInterval ?? this.lyricsShowInterval,
    translateTarget: translateTarget ?? this.translateTarget,
    islandEnabled: islandEnabled ?? this.islandEnabled,
    islandPreset: islandPreset ?? this.islandPreset,
    islandStyle: islandStyle ?? this.islandStyle,
    islandOnlyBackground: islandOnlyBackground ?? this.islandOnlyBackground,
    islandShowLyrics: islandShowLyrics ?? this.islandShowLyrics,
    islandOffsetDp: islandOffsetDp ?? this.islandOffsetDp,
    islandScale: islandScale ?? this.islandScale,
  );

  Map<String, Object?> toMap() => <String, Object?>{
    'deleteAudioAfterPlay': deleteAudioAfterPlay,
    'prefetchNext': prefetchNext,
    'lyricsHost': lyricsHost,
    'lyricsOffsetMs': lyricsOffsetMs,
    'debugMode': debugMode,
    'audioQuality': audioQuality.name,
    'lyricsSource': lyricsSource.name,
    'lyricsTranslate': lyricsTranslate,
    'lyricsRomanize': lyricsRomanize,
    'lyricsFollowAgent': lyricsFollowAgent,
    'lyricsShowInterval': lyricsShowInterval,
    'translateTarget': translateTarget,
    'islandEnabled': islandEnabled,
    'islandPreset': islandPreset.name,
    'islandStyle': islandStyle.name,
    'islandOnlyBackground': islandOnlyBackground,
    'islandShowLyrics': islandShowLyrics,
    'islandOffsetDp': islandOffsetDp,
    'islandScale': islandScale,
  };

  static AppSettings fromMap(Map<String, Object?> map) => AppSettings(
    deleteAudioAfterPlay: map['deleteAudioAfterPlay'] as bool? ?? true,
    prefetchNext: map['prefetchNext'] as bool? ?? false,
    lyricsHost: map['lyricsHost'] as String? ?? '',
    lyricsOffsetMs: (map['lyricsOffsetMs'] as num?)?.toInt() ?? 0,
    debugMode: map['debugMode'] as bool? ?? false,
    audioQuality: AudioQuality.parse(map['audioQuality']),
    lyricsSource: LyricsSourcePref.parse(map['lyricsSource']),
    lyricsTranslate: map['lyricsTranslate'] as bool? ?? false,
    lyricsRomanize: map['lyricsRomanize'] as bool? ?? false,
    lyricsFollowAgent: map['lyricsFollowAgent'] as bool? ?? true,
    lyricsShowInterval: map['lyricsShowInterval'] as bool? ?? true,
    translateTarget: map['translateTarget'] as String? ?? 'id',
    islandEnabled: map['islandEnabled'] as bool? ?? false,
    islandPreset: IslandPreset.parse(map['islandPreset']),
    islandStyle: IslandStyle.parse(map['islandStyle']),
    islandOnlyBackground: map['islandOnlyBackground'] as bool? ?? true,
    islandShowLyrics: map['islandShowLyrics'] as bool? ?? true,
    islandOffsetDp: (map['islandOffsetDp'] as num?)?.toInt() ?? 6,
    islandScale: (map['islandScale'] as num?)?.toDouble() ?? 1.0,
  );
}
