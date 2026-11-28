import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'data/db/app_database.dart';
import 'data/db/database_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final AppDatabase database = AppDatabase();

  runApp(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWith((ref) => database)],
      child: const HarmoniaApp(),
    ),
  );
}
