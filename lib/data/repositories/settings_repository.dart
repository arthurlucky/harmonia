import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/local_store.dart';
import '../db/store_provider.dart';
import '../models/app_settings.dart';

/// Loads and persists user preferences.
class SettingsRepository {
  SettingsRepository(this._store);

  final LocalStore _store;

  Stream<AppSettings> watchSettings() {
    return _store.watchSettings().map(
      (map) => AppSettings.fromMap(map),
    );
  }

  Future<AppSettings> readSettings() async {
    final map = await _store.readSettings();
    return AppSettings.fromMap(map);
  }

  Future<void> saveSettings(AppSettings settings) =>
      _store.writeSetting(settings.toMap());
}

final settingsRepositoryProvider = Provider((ref) {
  final store = ref.watch(localStoreProvider);
  return SettingsRepository(store);
});

/// Stream of current settings, updated when preferences change.
final appSettingsProvider = StreamProvider<AppSettings>((ref) {
  final repo = ref.watch(settingsRepositoryProvider);
  return repo.watchSettings();
});
