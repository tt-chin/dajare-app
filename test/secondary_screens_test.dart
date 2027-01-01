import 'package:dajare_app/models/character_presentation.dart';
import 'package:dajare_app/models/daily_topic.dart';
import 'package:dajare_app/models/dajare_entry.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:dajare_app/screens/daily_topic_screen.dart';
import 'package:dajare_app/screens/settings_screen.dart';
import 'package:dajare_app/services/character_settings.dart';
import 'package:dajare_app/services/sound_settings.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/magic_card.dart';
import 'package:dajare_app/widgets/magic_effects.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

DajareEntry _entry(int score, String level, {String text = 'パンダがパンだ！'}) =>
    DajareEntry(
      submittedText: text,
      isDajare: true,
      score: score,
      level: level,
      word1: '',
      word2: '',
      comment: 'たのしいね！',
      createdAt: DateTime(2026, 12, 30),
    );

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
  theme: buildMagicTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

void main() {
  useHomeTestSetup();

  testWidgets('small screens and large text do not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    const topic = DailyTopic(
      category: 'がっこう',
      word: 'きゅうしょく',
      description: 'みんなで食べるごはんから考えてみよう！',
    );
    final screens = <Widget>[
      const DailyTopicScreen(topic: topic),
      CollectionScreen(loadEntries: () async => []),
      CollectionScreen(loadEntries: () async => throw Exception('x')),
      CollectionScreen(
        loadEntries: () async => [_entry(100, 'legend', text: 'あ' * 80)],
      ),
      SettingsScreen(settings: CharacterSettings(write: (_) async {})),
      SettingsScreen(
        isStartup: true,
        settings: CharacterSettings(write: (_) async {}),
      ),
    ];
    for (final scale in [1.0, 2.0, 3.0]) {
      for (final (index, screen) in screens.indexed) {
        await tester.pumpWidget(_app(screen, textScale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$index at $scale');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('card frame follows the reaction and the label stays', (
    tester,
  ) async {
    for (final (score, level, frame, label) in const [
      (20, 'cold', MagicCardFrame.pink, 'さむ～い！'),
      (50, 'good', MagicCardFrame.pink, 'いいね！'),
      (80, 'laugh', MagicCardFrame.pink, 'うまい！'),
      (95, 'genius', MagicCardFrame.aqua, '天才！'),
      (100, 'legend', MagicCardFrame.gold, '伝説のダジャレ王！'),
    ]) {
      await tester.pumpWidget(
        _app(CollectionScreen(loadEntries: () async => [_entry(score, level)])),
      );
      await tester.pumpAndSettle();
      final card = find.byKey(const Key('collection_entry_0'));
      expect(tester.widget<MagicCard>(card).frame, frame);
      expect(find.textContaining(label), findsOneWidget);
      expect(find.text('$score点'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('entry text and score do not overlap at any text size', (
    tester,
  ) async {
    for (final scale in [1.0, 1.3, 2.0, 3.0]) {
      await tester.pumpWidget(
        _app(
          CollectionScreen(loadEntries: () async => [_entry(100, 'legend')]),
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .getRect(find.text('100点'))
            .overlaps(tester.getRect(find.text('パンダがパンだ！'))),
        isFalse,
        reason: '$scale',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('hint is visible after tapping on a small screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpWidget(_app(const DailyTopicScreen()));
    final button = find.byKey(const Key('show_hint_button'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final hint = tester.getRect(find.byKey(const Key('daily_topic_hint')));
    expect(hint.top, greaterThanOrEqualTo(0));
    expect(hint.bottom, lessThanOrEqualTo(568));
  });

  testWidgets('characters sit side by side on iPhone 13 mini', (tester) async {
    await tester.pumpWidget(
      _app(SettingsScreen(settings: CharacterSettings(write: (_) async {}))),
    );
    final a = tester.getRect(
      find.byKey(const ValueKey(CharacterId.characterA)),
    );
    final b = tester.getRect(
      find.byKey(const ValueKey(CharacterId.characterB)),
    );
    expect(a.top, b.top);
    expect(a.right, lessThan(b.left));
    expect(b.bottom, lessThanOrEqualTo(812));
  });

  testWidgets('topic card lines up with the buttons for a short topic', (
    tester,
  ) async {
    const topic = DailyTopic(
      category: 'きせつ',
      word: 'さくら',
      description: '春を感じることばで考えてみよう！',
    );
    for (final width in [375.0, 430.0]) {
      tester.view.physicalSize = Size(width, 932);
      await tester.pumpWidget(_app(const DailyTopicScreen(topic: topic)));
      final card = tester.getRect(find.byType(MagicCard));
      final button = tester.getRect(
        find.byKey(const Key('create_dajare_button')),
      );
      expect(card.left, button.left);
      expect(card.right, button.right);
    }
  });

  testWidgets('every screen has the sky behind its white title', (
    tester,
  ) async {
    for (final screen in <Widget>[
      const DailyTopicScreen(),
      CollectionScreen(loadEntries: () async => []),
      SettingsScreen(settings: CharacterSettings(write: (_) async {})),
    ]) {
      await tester.pumpWidget(_app(screen));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(MagicBackground)),
        const Rect.fromLTWH(0, 0, 375, 812),
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a failed sound save shows a child-friendly message', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        SettingsScreen(
          settings: CharacterSettings(write: (_) async {}),
          soundSettings: SoundSettings(
            write: (_) async => throw StateError('private storage detail'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('sound_switch')));
    await tester.pumpAndSettle();
    expect(find.text('サウンドのせっていを保存できなかったよ。'), findsOneWidget);
    expect(find.textContaining('private storage detail'), findsNothing);
  });

  testWidgets('first launch selection has no title bar', (tester) async {
    await tester.pumpWidget(
      _app(
        SettingsScreen(
          isStartup: true,
          settings: CharacterSettings(write: (_) async {}),
        ),
      ),
    );
    expect(find.byType(AppBar), findsNothing);
    expect(find.byKey(const Key('sound_switch')), findsNothing);
    expect(find.text('いっしょにあそぶキャラクター'), findsOneWidget);
  });
}
