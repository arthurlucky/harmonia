import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/json_cache.dart';
import '../models/media.dart';
import '../models/song.dart';
import '../sources/innertube_client.dart';
import '../sources/innertube_parser.dart';

/// Everything the UI needs from the (unofficial) YouTube Music catalogue.
abstract class MusicRepository {
  Future<List<MediaShelf>> home();

  Future<List<MediaShelf>> search(String query, MediaKind filter);

  Future<BrowsePageData> browse(String browseId);
}

class InnerTubeMusicRepository implements MusicRepository {
  InnerTubeMusicRepository({
    InnerTubeClient? client,
    JsonCache? cache,
    this.cacheEnabled = true,
    this.ttl = const Duration(minutes: 15),
  }) : _client = client ?? InnerTubeClient(),
       _cache = cache;

  final InnerTubeClient _client;
  final bool cacheEnabled;
  final Duration ttl;

  final JsonCache? _cache;
  Future<JsonCache?>? _cacheFuture;

  Future<JsonCache?> _cacheHandle() {
    if (!cacheEnabled) return Future<JsonCache?>.value(null);
    final JsonCache? ready = _cache;
    if (ready != null) return Future<JsonCache?>.value(ready);
    return _cacheFuture ??= JsonCache.open();
  }

  Future<Map<String, Object?>> _cached(
    String key,
    Future<Map<String, Object?>> Function() fetch,
  ) async {
    final JsonCache? cache = await _cacheHandle();
    final Map<String, Object?>? hit = await cache?.read(key, ttl: ttl);
    if (hit != null) return hit;
    final Map<String, Object?> fresh = await fetch();
    await cache?.write(key, fresh, ttl: ttl);
    return fresh;
  }

  @override
  Future<List<MediaShelf>> home() async {
    final Map<String, Object?> json = await _cached(
      'browse:FEmusic_home',
      () => _client.browse('FEmusic_home'),
    );
    return parseHome(json);
  }

  @override
  Future<List<MediaShelf>> search(String query, MediaKind filter) async {
    final Map<String, Object?> json = await _cached(
      'search:${filter.name}:$query',
      () => _client.search(query: query, filter: filter),
    );
    return parseSearch(json, filter);
  }

  @override
  Future<BrowsePageData> browse(String browseId) async {
    final Map<String, Object?> json = await _cached(
      'browse:$browseId',
      () => _client.browse(browseId),
    );
    return parseBrowse(json, browseId);
  }
}

final Provider<MusicRepository> musicRepositoryProvider =
    Provider<MusicRepository>((ref) => InnerTubeMusicRepository());

/// One search request: a query plus the active filter.
class SearchRequest {
  const SearchRequest({required this.query, required this.filter});

  final String query;
  final MediaKind filter;

  @override
  bool operator ==(Object other) =>
      other is SearchRequest && other.query == query && other.filter == filter;

  @override
  int get hashCode => Object.hash(query, filter);
}

final FutureProvider<List<MediaShelf>> homeFeedProvider =
    FutureProvider<List<MediaShelf>>(
      (ref) => ref.watch(musicRepositoryProvider).home(),
    );

final searchProvider = FutureProvider.family<List<MediaShelf>, SearchRequest>(
  (ref, SearchRequest request) =>
      ref.watch(musicRepositoryProvider).search(request.query, request.filter),
);

final browseProvider = FutureProvider.family<BrowsePageData, String>(
  (ref, String browseId) =>
      ref.watch(musicRepositoryProvider).browse(browseId),
);

/// Convenience: the first playable track of a search/browse payload.
List<Song> flattenSongs(List<MediaShelf> shelves) {
  final List<Song> songs = <Song>[];
  for (final MediaShelf shelf in shelves) {
    for (final Song song in shelf.songs) {
      if (!songs.any((Song existing) => existing.id == song.id)) {
        songs.add(song);
      }
    }
  }
  return songs;
}
