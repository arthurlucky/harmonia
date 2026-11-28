/// A single track, identified by its YouTube video id.
class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.thumbnailUrl,
    this.duration = Duration.zero,
  });

  /// YouTube video id, e.g. `dQw4w9WgXcQ`.
  final String id;
  final String title;
  final String artist;
  final String? album;
  final String? thumbnailUrl;
  final Duration duration;

  factory Song.fromMap(Map<String, Object?> map) {
    return Song(
      id: map['videoId'] as String? ?? map['id'] as String? ?? '',
      title: map['title'] as String? ?? 'Unknown title',
      artist: map['artist'] as String? ?? 'Unknown artist',
      album: map['album'] as String?,
      thumbnailUrl: map['thumbnailUrl'] as String?,
      duration: Duration(milliseconds: (map['durationMs'] as int?) ?? 0),
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'videoId': id,
      'title': title,
      'artist': artist,
      'album': album,
      'thumbnailUrl': thumbnailUrl,
      'durationMs': duration.inMilliseconds,
    };
  }

  Song copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? thumbnailUrl,
    Duration? duration,
  }) {
    return Song(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      duration: duration ?? this.duration,
    );
  }

  @override
  bool operator ==(Object other) => other is Song && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Song($id, $title — $artist)';
}

extension SongFormatting on Song {
  /// `3:42` style label, or `--:--` when the duration is unknown.
  String get durationLabel {
    if (duration == Duration.zero) return '--:--';
    final int minutes = duration.inMinutes;
    final String seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
