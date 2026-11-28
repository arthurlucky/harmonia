import '../models/media.dart';
import '../models/song.dart';

/// Defensive parsers for the (unofficial) YouTube Music response payloads.
///
/// Instead of walking a fixed path — which breaks every time YouTube reshuffles
/// its layout — we search for known renderer keys anywhere in the tree.
Map<String, Object?>? asMap(Object? node) {
  if (node is Map<String, Object?>) return node;
  if (node is Map) return node.cast<String, Object?>();
  return null;
}

Iterable<Map<String, Object?>> findAll(Object? node, String key) sync* {
  if (node is Map) {
    for (final MapEntry<Object?, Object?> entry in node.entries) {
      if (entry.key == key) {
        final Map<String, Object?>? match = asMap(entry.value);
        if (match != null) yield match;
      }
      yield* findAll(entry.value, key);
    }
  } else if (node is List) {
    for (final Object? item in node) {
      yield* findAll(item, key);
    }
  }
}

Map<String, Object?>? firstOf(Object? node, String key) {
  for (final Map<String, Object?> match in findAll(node, key)) {
    return match;
  }
  return null;
}

/// Reads a `{runs: [...]}` or `{simpleText: ...}` text node.
String textOf(Object? node) {
  final Map<String, Object?>? map = asMap(node);
  if (map == null) return '';
  final Object? runs = map['runs'];
  if (runs is List) {
    final StringBuffer buffer = StringBuffer();
    for (final Object? run in runs) {
      buffer.write(asMap(run)?['text']?.toString() ?? '');
    }
    return buffer.toString();
  }
  return map['simpleText']?.toString() ?? '';
}

/// Last (largest) thumbnail of the first `musicThumbnailRenderer` in [node].
String? bestThumbnail(Object? node) {
  final Map<String, Object?>? renderer = firstOf(node, 'musicThumbnailRenderer');
  final Object? thumbs = asMap(renderer?['thumbnail'])?['thumbnails'];
  if (thumbs is List && thumbs.isNotEmpty) {
    return asMap(thumbs.last)?['url'] as String?;
  }
  final Object? fallback = firstOf(node, 'thumbnails');
  if (fallback is List && fallback.isNotEmpty) {
    return asMap(fallback.last)?['url'] as String?;
  }
  return null;
}

Duration? parseDuration(String value) {
  final String trimmed = value.trim();
  if (!RegExp(r'^\d{1,2}(:\d{2}){1,2}$').hasMatch(trimmed)) return null;
  final List<int> parts = trimmed
      .split(':')
      .map((String part) => int.tryParse(part) ?? 0)
      .toList();
  if (parts.length == 2) {
    return Duration(minutes: parts[0], seconds: parts[1]);
  }
  return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
}

MediaKind kindFromPageType(String? pageType) {
  if (pageType == null) return MediaKind.unknown;
  if (pageType.contains('ALBUM')) return MediaKind.album;
  if (pageType.contains('ARTIST')) return MediaKind.artist;
  if (pageType.contains('PLAYLIST')) return MediaKind.playlist;
  return MediaKind.unknown;
}

/// Maps page kind to browse id for every navigation endpoint in [node].
Map<MediaKind, String> browseTargets(Object? node) {
  final Map<MediaKind, String> targets = <MediaKind, String>{};
  for (final Map<String, Object?> endpoint in findAll(node, 'browseEndpoint')) {
    final String? id = endpoint['browseId'] as String?;
    if (id == null) continue;
    final Map<String, Object?>? configs = asMap(
      endpoint['browseEndpointContextSupportedConfigs'],
    );
    final Map<String, Object?>? musicConfig = asMap(
      configs?['browseEndpointContextMusicConfig'],
    );
    final MediaKind kind = kindFromPageType(
      musicConfig?['pageType'] as String?,
    );
    if (kind != MediaKind.unknown) {
      targets.putIfAbsent(kind, () => id);
    }
  }
  return targets;
}

String? _columnText(Map<String, Object?> item, int index) {
  final Object? columns = item['flexColumns'];
  if (columns is! List || columns.length <= index) return null;
  final Map<String, Object?>? column = asMap(columns[index]);
  final Map<String, Object?>? renderer = asMap(
    column?['musicResponsiveListItemFlexColumnRenderer'],
  );
  final String text = textOf(renderer?['text']);
  return text.isEmpty ? null : text;
}

String? _fixedColumnText(Map<String, Object?> item) {
  final Object? columns = item['fixedColumns'];
  if (columns is! List) return null;
  for (final Object? column in columns) {
    final Map<String, Object?>? renderer = asMap(
      asMap(column)?['musicResponsiveListItemFixedColumnRenderer'],
    );
    final String text = textOf(renderer?['text']);
    if (text.isNotEmpty) return text;
  }
  return null;
}

List<String> _subtitleParts(Map<String, Object?> item) {
  final String? raw = _columnText(item, 1);
  if (raw == null) return const <String>[];
  return raw
      .split('•')
      .map((String part) => part.trim())
      .where((String part) => part.isNotEmpty)
      .toList();
}

String? _videoIdOf(Map<String, Object?> item) {
  final Map<String, Object?>? data = asMap(item['playlistItemData']);
  final String? direct = data?['videoId'] as String?;
  if (direct != null) return direct;
  for (final Map<String, Object?> watch in findAll(item, 'watchEndpoint')) {
    final String? id = watch['videoId'] as String?;
    if (id != null) return id;
  }
  return null;
}

/// A playable track, or null when the item is not a song.
Song? songFromItem(Map<String, Object?> item) {
  final String? videoId = _videoIdOf(item);
  if (videoId == null) return null;
  final String title = _columnText(item, 0) ?? 'Unknown title';
  final List<String> parts = _subtitleParts(item);

  Duration duration = Duration.zero;
  if (parts.isNotEmpty) {
    duration = parseDuration(parts.last) ?? Duration.zero;
  }
  if (duration == Duration.zero) {
    final String? fixed = _fixedColumnText(item);
    if (fixed != null) duration = parseDuration(fixed) ?? Duration.zero;
  }
  final List<String> meta = parts
      .where((String part) => parseDuration(part) == null)
      .toList();

  return Song(
    id: videoId,
    title: title,
    artist: meta.isNotEmpty ? meta.first : 'Unknown artist',
    album: meta.length > 1 ? meta[1] : null,
    thumbnailUrl: bestThumbnail(item),
    duration: duration,
  );
}

/// An album / artist / playlist tile built from a list item.
MediaCard? cardFromItem(Map<String, Object?> item, {MediaKind? prefer}) {
  final String title = _columnText(item, 0) ?? '';
  if (title.isEmpty) return null;
  final Map<MediaKind, String> targets = browseTargets(item);
  MediaKind kind = prefer ?? MediaKind.unknown;
  if (!targets.containsKey(kind)) {
    kind = targets.keys.isEmpty ? MediaKind.unknown : targets.keys.first;
  }
  final String? id = targets[kind];
  if (id == null) return null;
  return MediaCard(
    id: id,
    title: title,
    kind: kind,
    subtitle: _subtitleParts(item).join(' • '),
    imageUrl: bestThumbnail(item),
  );
}

/// An album / artist / playlist tile built from a two-row carousel item.
MediaCard? cardFromTwoRow(Map<String, Object?> item) {
  final String title = textOf(item['title']);
  if (title.isEmpty) return null;
  final Map<MediaKind, String> targets = browseTargets(item);
  if (targets.isEmpty) return null;
  final MediaKind kind = targets.keys.first;
  return MediaCard(
    id: targets[kind]!,
    title: title,
    kind: kind,
    subtitle: textOf(item['subtitle']),
    imageUrl: bestThumbnail(item),
  );
}

MediaShelf _shelfFromCarousel(Map<String, Object?> carousel) {
  final Map<String, Object?>? header = asMap(
    asMap(carousel['header'])?['musicCarouselShelfBasicHeaderRenderer'],
  );
  final String shelfTitle = textOf(header?['title']);

  final List<Song> songs = <Song>[];
  final List<MediaCard> cards = <MediaCard>[];
  for (final Map<String, Object?> item
      in findAll(carousel, 'musicResponsiveListItemRenderer')) {
    final Song? song = songFromItem(item);
    if (song != null && !songs.any((Song s) => s.id == song.id)) {
      songs.add(song);
    }
  }
  if (songs.isEmpty) {
    for (final Map<String, Object?> item
        in findAll(carousel, 'musicTwoRowItemRenderer')) {
      final MediaCard? card = cardFromTwoRow(item);
      if (card != null && !cards.contains(card)) cards.add(card);
    }
  }
  return MediaShelf(title: shelfTitle, songs: songs, cards: cards);
}

/// Home feed: every `musicCarouselShelfRenderer` becomes one shelf.
List<MediaShelf> parseHome(Map<String, Object?> json) {
  final List<MediaShelf> shelves = <MediaShelf>[];
  for (final Map<String, Object?> carousel
      in findAll(json, 'musicCarouselShelfRenderer')) {
    final MediaShelf shelf = _shelfFromCarousel(carousel);
    if (!shelf.isEmpty) shelves.add(shelf);
  }
  return shelves;
}

/// Search results: one shelf per `musicShelfRenderer`.
List<MediaShelf> parseSearch(Map<String, Object?> json, MediaKind prefer) {
  final List<MediaShelf> shelves = <MediaShelf>[];
  for (final Map<String, Object?> shelf in findAll(json, 'musicShelfRenderer')) {
    final String title = textOf(shelf['title']);
    final List<Song> songs = <Song>[];
    final List<MediaCard> cards = <MediaCard>[];
    for (final Map<String, Object?> item
        in findAll(shelf, 'musicResponsiveListItemRenderer')) {
      if (prefer == MediaKind.song) {
        final Song? song = songFromItem(item);
        if (song != null && !songs.any((Song s) => s.id == song.id)) {
          songs.add(song);
        }
      } else {
        final MediaCard? card = cardFromItem(item, prefer: prefer);
        if (card != null && !cards.contains(card)) cards.add(card);
      }
    }
    if (songs.isNotEmpty || cards.isNotEmpty) {
      shelves.add(MediaShelf(title: title, songs: songs, cards: cards));
    }
  }
  return shelves;
}

/// Album / artist / playlist detail page.
BrowsePageData parseBrowse(Map<String, Object?> json, String id) {
  final Map<String, Object?>? header =
      firstOf(json, 'musicResponsiveHeaderRenderer') ??
      firstOf(json, 'musicDetailHeaderRenderer') ??
      firstOf(json, 'musicImmersiveHeaderRenderer');

  final String title = textOf(header?['title']);
  final String strapline = textOf(header?['straplineTextOne']);
  final String headerSubtitle = textOf(header?['subtitle']);
  final String description = textOf(
    firstOf(json, 'musicDescriptionShelfRenderer')?['description'],
  );

  // Album track rows omit the artist, so fall back to the header strapline.
  final List<Song> tracks = <Song>[];
  for (final Map<String, Object?> item
      in findAll(json, 'musicResponsiveListItemRenderer')) {
    Song? song = songFromItem(item);
    if (song == null) continue;
    if (song.artist == 'Unknown artist' && strapline.isNotEmpty) {
      song = song.copyWith(artist: strapline);
    }
    if (song.album == null && title.isNotEmpty) {
      song = song.copyWith(album: title);
    }
    final Song track = song;
    if (!tracks.any((Song existing) => existing.id == track.id)) {
      tracks.add(track);
    }
  }

  final List<MediaShelf> shelves = <MediaShelf>[];
  for (final Map<String, Object?> carousel
      in findAll(json, 'musicCarouselShelfRenderer')) {
    final MediaShelf shelf = _shelfFromCarousel(carousel);
    if (!shelf.isEmpty) shelves.add(shelf);
  }

  final List<String> subtitleParts = <String>[
    if (strapline.isNotEmpty) strapline,
    if (headerSubtitle.isNotEmpty) headerSubtitle,
  ];

  return BrowsePageData(
    id: id,
    title: title.isEmpty ? 'Tanpa judul' : title,
    subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' • '),
    description: description.isEmpty ? null : description,
    imageUrl: bestThumbnail(header),
    tracks: tracks,
    shelves: shelves,
  );
}
