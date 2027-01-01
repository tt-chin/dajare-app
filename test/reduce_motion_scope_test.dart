import 'package:dajare_app/main.dart';
import 'package:dajare_app/screens/settings_screen.dart';
import 'package:dajare_app/services/character_settings.dart';
import 'package:dajare_app/widgets/magic_effects.dart';
import 'package:dajare_app/widgets/reduce_motion_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('iOS Reduce Motion stops and resumes loops while running', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => ReduceMotionScope(child: child!),
        home: const Scaffold(body: MagicSparkles()),
      ),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
  });

  for (final features in const [
    FakeAccessibilityFeatures(reduceMotion: true),
    FakeAccessibilityFeatures(disableAnimations: true),
    FakeAccessibilityFeatures(),
  ]) {
    testWidgets('app screens see reduced motion: $features', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.platformDispatcher.accessibilityFeaturesTestValue = features;
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        DajareApp(characterSettings: CharacterSettings()),
      );
      expect(
        MediaQuery.disableAnimationsOf(
          tester.element(find.byType(SettingsScreen)),
        ),
        features.reduceMotion || features.disableAnimations,
      );
    });
  }
}
