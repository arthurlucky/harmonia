import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/local_store.dart';
import '../db/store_provider.dart';
import '../models/app_settings.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import '../repositories/settings_repository.dart';
import '../sources/lyrics_client.dart';
import '../sources/lyrics_parser.dart';
import '../sources/lyrics_translator.dart';

/// Manages lyrics fetching, parsing and the user's own edits.
class LyricsRepository {
  LyricsRepository({required this.client, required this.store});

  final LyricsClient client;
  final LocalStore store;

  /// Lyrics for [song]: the user's own text wins, then the remote providers.
  Future<Lyrics?> fetchLyrics(
    Song song, {
    String? lyricsHost,
    LyricsSourcePref source = LyricsSourcePref.auto,
  }) async {
    final String? custom = await store.readCustomLyrics(song.id);
    if (custom != null && custom.trim().isNotEmpty) {
      final Lyrics? parsed = LyricsParser.parseUserText(
        custom,
        title: song.title,
        artist: song.artist,
      );
      if (parsed != null) return parsed;
    }
    return client.fetch(song, customHost: lyricsHost, source: source);
  }

  /// True when [song] has lyrics the user typed or picked manually.
  Future<bool> hasCustom(String videoId) async {
    final String? text = await store.readCustomLyrics(videoId);
    return text != null && text.trim().isNotEmpty;
  }

  /// Stores [text] as the lyrics for [videoId].
  Future<void> saveCustom(String videoId, String text) =>
      store.writeCustomLyrics(videoId, text);

  /// Removes the user's edit so automatic lyrics are used again.
  Future<void> clearCustom(String videoId) => store.deleteCustomLyrics(videoId);

  Future<List<LyricsCandidate>> search(String title, String artist) =>
      client.search(title, artist);
}

final Provider<LyricsRepository> lyricsRepositoryProvider =
    Provider<LyricsRepository>((ref) {
      final LocalStore store = ref.watch(localStoreProvider);
      return LyricsRepository(client: LyricsClient(), store: store);
    });

/// Lyrics for a song, keyed by song.
///
/// Only the host and the source preference are watched (not the whole
/// settings object), so changing the offset or a display toggle does not
/// trigger a new network fetch.
final lyricsProvider =
    FutureProvider.family<Lyrics?, Song>((ref, Song song) async {
      final LyricsRepository repo = ref.watch(lyricsRepositoryProvider);
      final String host = ref.watch(
        appSettingsProvider.select((AsyncValue<AppSettings> a) => a.value?.lyricsHost ?? ''),
      );
      final LyricsSourcePref source = ref.watch(
        appSettingsProvider.select(
          (AsyncValue<AppSettings> a) => a.value?.lyricsSource ?? LyricsSourcePref.auto,
        ),
      );
      return repo.fetchLyrics(
        song,
        lyricsHost: host.isEmpty ? null : host,
        source: source,
      );
    });

/// Which extras to build for a song.
class LyricsExtrasRequest {
  const LyricsExtrasRequest({
    required this.song,
    required this.translate,
    required this.romanize,
    required this.target,
  });

  final Song song;
  final bool translate;
  final bool romanize;
  final String target;

  @override
  bool operator ==(Object other) =>
      other is LyricsExtrasRequest &&
      other.song == song &&
      other.translate == translate &&
      other.romanize == romanize &&
      other.target == target;

  @override
  int get hashCode => Object.hash(song, translate, romanize, target);
}

final Provider<LyricsTranslator> lyricsTranslatorProvider =
    Provider<LyricsTranslator>((ref) => LyricsTranslator());

/// Line-aligned translation / romanisation for the current lyrics.
final lyricsExtrasProvider = FutureProvider.family<LyricsExtras, LyricsExtrasRequest>((
  ref,
  LyricsExtrasRequest request,
) async {
  if (!request.translate && !request.romanize) return LyricsExtras.empty;
  final Lyrics? lyrics = await ref.watch(lyricsProvider(request.song).future);
  if (lyrics == null || lyrics.isEmpty) return LyricsExtras.empty;
  final LyricsExtras all = await ref
      .read(lyricsTranslatorProvider)
      .process(
        lyrics.lines.map((LyricLine l) => l.text).toList(growable: false),
        target: request.target,
        cacheKey: '${request.song.id}|${request.target}',
      );
  // Only expose what the user asked for.
  return LyricsExtras(
    translations: request.translate ? all.translations : const <String?>[],
    romanizations: request.romanize ? all.romanizations : const <String?>[],
  );
});
