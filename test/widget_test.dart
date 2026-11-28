import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/app/app.dart';
import 'package:harmonia/data/db/local_store.dart';
import 'package:harmonia/data/db/store_provider.dart';

void main() {
  late LocalStore store;

  setUp(() async {
    store = await LocalStore.memory();
  });

  tearDown(() async {
    await store.close();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWith((ref) => store)],
        child: const HarmoniaApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('boots into the shell with three tabs', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('HARMONIA'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Cari'), findsOneWidget);
    expect(find.text('Library'), findsWidgets);
  });

  testWidgets('playing a demo track reveals the mini player', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    expect(find.byIcon(Icons.close_rounded), findsNothing);

    await tester.tap(find.text('Golden Hour'));
    await tester.pumpAndSettle();

    // The track appears in the mini player as well as in the demo list.
    expect(find.text('Golden Hour'), findsWidgets);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
  });

  testWidgets('liking a track stores it in the local database', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Midnight Drive'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Simpan ke Liked'));
    await tester.pumpAndSettle();

    expect(await store.isLiked('demo-midnight-drive'), isTrue);
    expect(find.byTooltip('Hapus dari Liked'), findsOneWidget);
  });
}
