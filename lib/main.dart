import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/debug_log.dart';
import 'data/db/local_store.dart';
import 'data/db/store_provider.dart';
import 'data/models/app_settings.dart';
import 'data/repositories/lyrics_repository.dart';
import 'data/sources/audio_cache.dart';
import 'data/sources/lyrics_client.dart';
import 'features/island/dynamic_island_service.dart';
import 'features/player/audio_handler.dart';
import 'features/player/playback_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final LocalStore store = await LocalStore.open();
  final Map<String, Object?> prefs = await store.readSettings();
  DebugLog.instance.setEnabled(prefs['debugMode'] as bool? ?? false);

  final AudioCache cache = await AudioCache.open();
  await cache.sweepPartials();
  await cache.enforceQuota();

  final HarmoniaAudioHandler handler = await AudioService.init(
    builder: () => HarmoniaAudioHandler(cache: cache),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.arthurlucky.harmonia.playback',
      androidNotificationChannelName: 'Harmonia playback',
      androidNotificationChannelDescription:
          'Kontrol pemutaran Harmonia di notifikasi dan layar kunci.',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      notificationColor: Color(0xFFE9B872),
      preloadArtwork: true,
    ),
  );

  // Apply the saved audio quality before the first track is resolved.
  await handler.setQuality(AppSettings.fromMap(prefs).audioQuality);

  // The Dynamic Island overlay is fed from here rather than from a widget, so
  // it keeps updating while the app is in the background.
  DynamicIslandService(
    engine: handler,
    store: store,
    lyrics: LyricsRepository(client: LyricsClient(), store: store),
  ).start();

  runApp(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWith((ref) => store),
        playbackEngineProvider.overrideWith((ref) => handler),
      ],
      child: const HarmoniaApp(),
    ),
  );
}
