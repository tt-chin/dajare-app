import 'dart:ui' as ui;

import 'package:dajare_app/models/character_presentation.dart';
import 'package:dajare_app/models/daily_topic.dart';
import 'package:dajare_app/models/dajare_entry.dart';
import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:dajare_app/screens/daily_topic_screen.dart';
import 'package:dajare_app/screens/result_screen.dart';
import 'package:dajare_app/screens/settings_screen.dart';
import 'package:dajare_app/services/character_settings.dart';
import 'package:dajare_app/services/sound_settings.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/magic_card.dart';
import 'package:dajare_app/widgets/magic_effects.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
  debugShowCheckedModeBanner: false,
  theme: buildMagicTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

/// 讀取 [boundary] 實際畫出的像素。
Future<Color Function(int x, int y)> _paintedPixels(
  WidgetTester tester,
  GlobalKey boundary,
) async {
  final render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final (width, bytes) = (await tester.runAsync(() async {
    final image = await render.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = image.width;
    image.dispose();
    return (width, data!);
  }))!;
  return (x, y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      255,
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
  };
}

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

  testWidgets('white title keep 4.5:1 on the painted sky', (tester) async {
    for (final (size, top) in [
      (const Size(375, 812), 50.0),
      (const Size(320, 568), 20.0),
      (const Size(812, 375), 0.0),
    ]) {
      tester.view.physicalSize = size;
      tester.view.padding = FakeViewPadding(top: top);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: _app(
            SettingsScreen(settings: CharacterSettings(write: (_) async {})),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(AppBar));
      expect(bar.bottom, top + kToolbarHeight);
      final pixel = await _paintedPixels(tester, boundary);
      // 背景只有上下漸層；取沒有文字的最右側，量整個標題列。
      for (var y = 0; y < bar.bottom; y++) {
        final painted = pixel(size.width.toInt() - 2, y);
        expect(
          contrast(Colors.white, painted),
          greaterThanOrEqualTo(4.5),
          reason: '$size y=$y $painted',
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('score sits on a solid high-contrast label and grows', (
    tester,
  ) async {
    final score = find.byKey(const Key('collection_score'));
    // 第二個值是分數直接放在愛心裡時，3 倍文字的高度。
    for (final (size, heightInsideHeart) in [
      (const Size(375, 812), 55.5),
      (const Size(320, 568), 45.4),
    ]) {
      tester.view.physicalSize = size;
      var previous = 0.0;
      for (final scale in [1.0, 2.0, 3.0]) {
        await tester.pumpWidget(
          _app(
            CollectionScreen(loadEntries: () async => [_entry(100, 'legend')]),
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        final shape =
            tester.widget<DecoratedBox>(score).decoration as ShapeDecoration;
        final text = tester.renderObject<RenderParagraph>(find.text('100点'));
        expect(
          contrast(text.text.style!.color!, shape.color!),
          greaterThanOrEqualTo(4.5),
        );
        final label = tester.getRect(score);
        final number = tester.getRect(find.text('100点'));
        final card = tester.getRect(
          find.byKey(const Key('collection_entry_0')),
        );
        expect(label.contains(number.topLeft), isTrue);
        expect(label.contains(number.bottomRight), isTrue);
        // 不碰到 8dp 的卡片邊框。
        expect(label.left, greaterThanOrEqualTo(card.left + 8));
        expect(label.right, lessThanOrEqualTo(card.right - 8));
        expect(label.overlaps(tester.getRect(find.text('パンダがパンだ！'))), isFalse);
        expect(number.height, greaterThanOrEqualTo(previous));
        previous = number.height;
        await tester.pumpWidget(const SizedBox());
      }
      expect(previous, greaterThan(heightInsideHeart * 1.2), reason: '$size');
    }
  });

  testWidgets('score label is painted over the heart', (tester) async {
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: _app(
          CollectionScreen(loadEntries: () async => [_entry(20, 'cold')]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pixel = await _paintedPixels(tester, boundary);
    final label = tester.getRect(find.byKey(const Key('collection_score')));
    // 兩位數的膠囊比愛心窄，數字左側的留白下方就是愛心。
    expect(
      pixel(label.left.round() + 6, label.center.dy.round()),
      MagicColors.deepPink,
    );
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

  test('gems surround the whole card evenly and symmetrically', () {
    // サウンド、短的図鑑卡片、長的図鑑卡片、平板寬度。
    for (final size in const [
      Size(343, 96),
      Size(343, 150),
      Size(343, 640),
      Size(480, 300),
    ]) {
      final gems = magicCardGems(size);
      expect(gems.length.isEven, isTrue);
      bool near(double a, double b) => (a - b).abs() < .5;
      expect(gems.where((gem) => near(gem.dy, 4)), isNotEmpty);
      expect(gems.where((gem) => near(gem.dy, size.height - 4)), isNotEmpty);
      expect(gems.where((gem) => near(gem.dx, 4)), isNotEmpty);
      expect(gems.where((gem) => near(gem.dx, size.width - 4)), isNotEmpty);
      for (final (index, gem) in gems.indexed) {
        final next = gems[(index + 1) % gems.length];
        // 每顆都要落在邊框中線（內縮 4、圓角半徑 24）上。
        final corner = Offset(
          gem.dx.clamp(28, size.width - 28),
          gem.dy.clamp(28, size.height - 28),
        );
        expect((gem - corner).distance, closeTo(24, .5));
        // 圓角上的直線距離會比沿著邊框的間距短一點。
        expect((next - gem).distance, inInclusiveRange(20, 33));
        expect(
          gems.any(
            (other) =>
                near(other.dx, size.width - gem.dx) && near(other.dy, gem.dy),
          ),
          isTrue,
          reason: '$size $gem',
        );
      }
    }
  });

  testWidgets('every gem is painted in alternating colours', (tester) async {
    for (final frame in MagicCardFrame.values) {
      await tester.pumpWidget(
        _app(
          Center(
            child: MagicCard(
              frame: frame,
              child: const SizedBox(width: 300, height: 100),
            ),
          ),
        ),
      );
      final gems = magicCardGems(tester.getSize(find.byType(MagicCard)));
      final pattern = paints;
      for (final (index, gem) in gems.indexed) {
        pattern
          ..circle(x: gem.dx, y: gem.dy, color: Colors.white)
          ..circle(
            x: gem.dx,
            y: gem.dy,
            color: index.isEven ? MagicColors.deepPink : frame.gem,
          );
      }
      expect(
        find
            .descendant(
              of: find.byType(MagicCard),
              matching: find.byType(CustomPaint),
            )
            .first,
        pattern,
      );
    }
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
      const ResultScreen(
        result: DajareResult(
          isDajare: true,
          score: 92,
          level: 'genius',
          word1: 'パンダ',
          word2: 'パンだ',
          comment: 'いいね！',
        ),
      ),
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
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: _app(
          SettingsScreen(
            isStartup: true,
            settings: CharacterSettings(write: (_) async {}),
          ),
        ),
      ),
    );
    // 沒有標題時，天空不加深。
    expect(
      (await _paintedPixels(tester, boundary))(373, 0),
      MagicColors.skyTop,
    );
    expect(find.byType(AppBar), findsNothing);
    expect(find.byKey(const Key('sound_switch')), findsNothing);
    expect(find.text('いっしょにあそぶキャラクター'), findsOneWidget);
  });
}
