import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_store.dart';

/// The app-wide storage handle.
///
/// Overridden in `main()` (and in tests) so widgets never have to know how the
/// database is opened.
final Provider<LocalStore> localStoreProvider = Provider<LocalStore>(
  (ref) => throw UnimplementedError(
    'localStoreProvider must be overridden with a LocalStore instance.',
  ),
);
