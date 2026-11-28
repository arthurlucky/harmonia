import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/local_store.dart';
import '../db/store_provider.dart';
import '../models/app_settings.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import '../repositories/settings_repository.dart';
import '../sources/lyrics_client.dart';

/// Manages lyrics fetching, parsing, and disk caching.
class LyricsRepository {
  LyricsRepository({
    required this.client,
    required this.store,
  });

  final LyricsClient client;
  final LocalStore store;

  /// Fetches lyrics for a song, checking cache first.
  Future<Lyrics?> fetchLyrics(Song song, {String? lyricsHost}) async {
    // Fetch fresh
    final Lyrics? fresh = await client.fetch(song, customHost: lyricsHost);
    return fresh;
  }
}

final lyricsRepositoryProvider = Provider((ref) {
  final store = ref.watch(localStoreProvider);
  final client = LyricsClient();
  return LyricsRepository(client: client, store: store);
});

/// Fetches lyrics for a song. Family keyed by song ID.
final lyricsProvider = FutureProvider.family<Lyrics?, Song>((ref, song) async {
  final repo = ref.watch(lyricsRepositoryProvider);
  final settings = ref.watch(appSettingsProvider);

  final String? host = settings.maybeWhen(
    data: (s) => s.lyricsHost.isEmpty ? null : s.lyricsHost,
    orElse: () => null,
  );

  return repo.fetchLyrics(song, lyricsHost: host);
});
