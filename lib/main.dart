import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'data/db/local_store.dart';
import 'data/db/store_provider.dart';
import 'data/sources/audio_cache.dart';
import 'features/player/audio_handler.dart';
import 'features/player/playback_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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

  final LocalStore store = await LocalStore.open();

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
