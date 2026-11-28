/// Lightweight view of a device-local playlist, without its tracks.
class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    required this.trackCount,
    required this.createdAt,
  });

  final int id;
  final String name;
  final int trackCount;
  final DateTime createdAt;
}
