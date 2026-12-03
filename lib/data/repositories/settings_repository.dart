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

  /// Merges [changes] into the stored preferences.
  ///
  /// Unknown keys are preserved, so one screen can never wipe another
  /// screen's settings by saving a stale copy.
  Future<void> patch(Map<String, Object?> changes) async {
    final Map<String, Object?> current = await _store.readSettings();
    await _store.writeSetting(<String, Object?>{...current, ...changes});
  }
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
