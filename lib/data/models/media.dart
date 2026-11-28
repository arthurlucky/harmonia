import 'song.dart';

enum MediaKind { album, artist, playlist, song, unknown }

/// A tappable album / artist / playlist tile.
class MediaCard {
  const MediaCard({
    required this.id,
    required this.title,
    required this.kind,
    this.subtitle,
    this.imageUrl,
  });

  final String id;
  final String title;
  final MediaKind kind;
  final String? subtitle;
  final String? imageUrl;

  @override
  bool operator ==(Object other) =>
      other is MediaCard && other.id == id && other.kind == kind;

  @override
  int get hashCode => Object.hash(id, kind);
}

/// One horizontal row of the home feed or a search result.
class MediaShelf {
  const MediaShelf({
    required this.title,
    this.songs = const <Song>[],
    this.cards = const <MediaCard>[],
  });

  final String title;
  final List<Song> songs;
  final List<MediaCard> cards;

  bool get isEmpty => songs.isEmpty && cards.isEmpty;
}

/// Everything we need to render an album, artist or playlist page.
class BrowsePageData {
  const BrowsePageData({
    required this.id,
    required this.title,
    this.subtitle,
    this.description,
    this.imageUrl,
    this.tracks = const <Song>[],
    this.shelves = const <MediaShelf>[],
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? description;
  final String? imageUrl;
  final List<Song> tracks;
  final List<MediaShelf> shelves;
}
