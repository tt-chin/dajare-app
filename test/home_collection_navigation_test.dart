import 'package:flutter/material.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

void main() {
  useHomeTestSetup();

  testWidgets('opens the collection from Home', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));

    await tester.ensureVisible(find.text('ダジャレ図鑑'));
    await tester.tap(find.text('ダジャレ図鑑'));
    await tester.pumpAndSettle();

    expect(find.byType(CollectionScreen), findsOneWidget);
    expect(find.text('ダジャレ図鑑'), findsOneWidget);
  });

  testWidgets('empty collection returns to the same home with its text', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.enterText(find.byKey(const Key('dajare_input')), 'ふとん');
    final context = tester.element(find.byType(HomeScreen));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CollectionScreen(loadEntries: () async => []),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ダジャレを作る'));
    await tester.pumpAndSettle();

    expect(find.byType(CollectionScreen), findsNothing);
    expect(find.text('ふとん'), findsOneWidget);
    expect(Navigator.of(context).canPop(), isFalse);
  });
}
