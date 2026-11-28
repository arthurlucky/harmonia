import '../models/media.dart';

/// Search filters understood by the YouTube Music `search` endpoint.
///
/// The values are the opaque `params` tokens the web client sends; they are
/// already URL-encoded and must be forwarded verbatim.
abstract final class SearchFilters {
  static const String songs = 'EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D';
  static const String albums = 'EgWKAQIYAWoKEAkQChAFEAMQBA%3D%3D';
  static const String artists = 'EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D';
  static const String playlists = 'EgWKAQIoAWoKEAkQChAFEAMQBA%3D%3D';

  static String? forKind(MediaKind kind) {
    switch (kind) {
      case MediaKind.song:
        return songs;
      case MediaKind.album:
        return albums;
      case MediaKind.artist:
        return artists;
      case MediaKind.playlist:
        return playlists;
      case MediaKind.unknown:
        return null;
    }
  }
}
