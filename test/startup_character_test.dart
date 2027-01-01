import 'dart:async';
import 'package:dajare_app/main.dart';
import 'package:dajare_app/models/character_presentation.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/screens/settings_screen.dart';
import 'package:dajare_app/services/character_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

void main() {
  useHomeTestSetup();

  testWidgets(
    'first launch requires selection and enters Home before saving finishes',
    (tester) async {
      final saved = Completer<void>();
      String? stored;
      final settings = CharacterSettings(
        read: () async => stored,
        write: (value) async {
          stored = value;
          await saved.future;
        },
      );
      await settings.load();
      await tester.pumpWidget(DajareApp(characterSettings: settings));
      expect(find.byType(HomeScreen), findsNothing);
      await tester.tap(find.byKey(const ValueKey(CharacterId.characterA)));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(settings.selected.value, CharacterId.characterA);
      expect(stored, 'character_a');
      expect(
        Navigator.of(tester.element(find.byType(HomeScreen))).canPop(),
        isFalse,
      );
      saved.complete();
      await tester.pump();
      await tester.pumpWidget(const SizedBox());

      // 下次啟動已有保存的選擇，直接進入變身鏡。
      final restarted = CharacterSettings(read: () async => stored);
      await restarted.load();
      await tester.pumpWidget(DajareApp(characterSettings: restarted));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
    },
  );

  testWidgets('failed read shows character selection', (tester) async {
    final settings = CharacterSettings(
      read: () async => throw StateError('bad type'),
    );
    await settings.load();
    await tester.pumpWidget(DajareApp(characterSettings: settings));
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('selection enters Home even if persistence fails', (
    tester,
  ) async {
    final settings = CharacterSettings(
      read: () async => null,
      write: (_) async => throw StateError('private error'),
    );
    await settings.load();
    await tester.pumpWidget(DajareApp(characterSettings: settings));
    await tester.tap(find.byKey(const ValueKey(CharacterId.characterB)));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(settings.selected.value, CharacterId.characterB);
    expect(find.textContaining('private error'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
