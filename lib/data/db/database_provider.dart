import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// The app-wide database handle.
///
/// Always overridden in `main()` (and in tests) so that widgets never have to
/// know how the database is opened.
final Provider<AppDatabase> appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError(
    'appDatabaseProvider must be overridden with an AppDatabase instance.',
  ),
);
