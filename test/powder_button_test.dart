import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/magic_mirror.dart';
import 'package:dajare_app/widgets/powder_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

const _entries = ['今日のお題', 'ダジャレ図鑑', 'せってい'];
final _speech = find.byKey(const Key('speech_input_button'));
final _judge = find.byKey(const Key('judge_button'));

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

Widget _button({
  VoidCallback? onPressed,
  PowderLabel position = PowderLabel.below,
  double size = 68,
}) => Scaffold(
  body: Center(
    child: PowderButton(
      label: 'ヒントをみる',
      icon: Icons.lightbulb_rounded,
      labelPosition: position,
      size: size,
      onPressed: onPressed,
    ),
  ),
);

Rect _entry(WidgetTester tester, String label) =>
    tester.getRect(find.widgetWithText(PowderButton, label));

List<BoxShadow> _shadows(WidgetTester tester) =>
    (tester
                .widget<Container>(
                  find.descendant(
                    of: find.byType(PowderButton),
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration)
        .boxShadow!;

void main() {
  useHomeTestSetup();

  test('icons and labels keep at least 4.5:1 contrast', () {
    for (final color in PowderColor.values) {
      for (final background in [color.top, color.bottom]) {
        expect(
          contrast(MagicColors.ink, background),
          greaterThanOrEqualTo(4.5),
          reason: color.name,
        );
      }
    }
    for (final (text, background) in [
      (MagicColors.ink, MagicColors.milk),
      (MagicColors.disabledText, MagicColors.milk),
      (MagicColors.disabledText, MagicColors.disabledFill),
    ]) {
      expect(contrast(text, background), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('both the pan and the label can be tapped', (tester) async {
    var taps = 0;
    for (final position in [PowderLabel.below, PowderLabel.beside]) {
      await tester.pumpWidget(
        _app(_button(onPressed: () => taps++, position: position)),
      );
      await tester.tap(find.byIcon(Icons.lightbulb_rounded));
      await tester.tap(find.text('ヒントをみる'));
      await tester.pumpAndSettle();
    }
    expect(taps, 4);
  });

  testWidgets('every style is at least 48 and fits large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    for (final scale in [1.0, 2.0, 3.0]) {
      for (final (position, size) in [
        (PowderLabel.below, 68.0),
        (PowderLabel.beside, 48.0),
        (PowderLabel.hidden, 56.0),
      ]) {
        await tester.pumpWidget(
          _app(
            _button(onPressed: () {}, position: position, size: size),
            textScale: scale,
          ),
        );
        final reason = '$scale $position';
        expect(tester.takeException(), isNull, reason: reason);
        final rect = tester.getRect(find.byType(TextButton));
        expect(rect.width, greaterThanOrEqualTo(48), reason: reason);
        expect(rect.height, greaterThanOrEqualTo(48), reason: reason);
        expect(rect.left, greaterThanOrEqualTo(0), reason: reason);
        expect(rect.right, lessThanOrEqualTo(320), reason: reason);
      }
    }
  });

  testWidgets('pressed sinks, focus has an outline, disabled ignores taps', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_button(onPressed: () {})));
    expect(_shadows(tester).single.offset.dy, 4);
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(PowderButton)),
    );
    await tester.pumpAndSettle();
    expect(_shadows(tester).single.offset.dy, 1);
    await finger.up();
    await tester.pumpAndSettle();
    expect(_shadows(tester).single.offset.dy, 4);

    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    Focus.of(
      tester.element(find.byIcon(Icons.lightbulb_rounded)),
    ).requestFocus();
    await tester.pumpAndSettle();
    // 外框的下緣要比粉餅的厚度低，才看得到。
    final outline = _shadows(tester).where((s) => s.color == MagicColors.ink);
    expect(outline.any((s) => s.offset.dy + s.spreadRadius > 4), isTrue);

    await tester.pumpWidget(_app(_button()));
    await tester.pumpAndSettle();
    final icon = tester.widget<Icon>(find.byIcon(Icons.lightbulb_rounded));
    expect(icon.color, MagicColors.disabledText);
  });

  testWidgets('screen readers get one button with its label', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(_button(onPressed: () {})));
    expect(
      tester.getSemantics(find.text('ヒントをみる')),
      isSemantics(
        label: 'ヒントをみる',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    await tester.pumpWidget(
      _app(_button(onPressed: () {}, position: PowderLabel.hidden)),
    );
    expect(find.byTooltip('ヒントをみる'), findsOneWidget);
    // 名稱要和按鈕在同一個節點，才分得出是哪一顆。
    expect(
      tester.getSemantics(find.byIcon(Icons.lightbulb_rounded)),
      isSemantics(
        label: 'ヒントをみる',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('the mirror shows four corner buttons without scrolling', (
    tester,
  ) async {
    for (final (size, scale) in const [
      (Size(360, 780), 1.0),
      (Size(360, 780), 1.05),
      (Size(375, 812), 1.0),
      (Size(430, 932), 1.05),
    ]) {
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(top: 50, bottom: 34);
      await tester.pumpWidget(_app(const HomeScreen(), textScale: scale));
      await tester.pumpAndSettle();
      final mirror = tester.getRect(find.byType(MagicMirror));
      final [topic, collection, settings] = [
        for (final label in _entries) _entry(tester, label),
      ];
      final speech = tester.getRect(_speech);
      for (final label in _entries) {
        expect(find.text(label).hitTestable(), findsOneWidget, reason: '$size');
      }
      expect(_speech.hitTestable(), findsOneWidget, reason: '$size');
      expect(topic.top, closeTo(collection.top, 1));
      expect(topic.bottom, lessThan(mirror.top + 60));
      expect(topic.center.dx, lessThan(size.width / 3));
      expect(collection.center.dx, greaterThan(size.width * 2 / 3));
      expect(settings.top, closeTo(speech.top, 1));
      expect(settings.center.dx, closeTo(topic.center.dx, 1));
      // 下方的粉餅掛在鏡子下緣，文字完全在鏡子外。
      for (final (rect, label) in [(settings, 'せってい'), (speech, '声で入れる')]) {
        expect(rect.top, inInclusiveRange(mirror.bottom - 60, mirror.bottom));
        expect(
          tester.getRect(find.text(label)).top,
          greaterThan(mirror.bottom),
          reason: '$size $scale',
        );
      }
      // 每個文字都只有一行。
      for (final label in [..._entries, '声で入れる']) {
        expect(
          tester.getSize(find.text(label)).height,
          lessThan(12 * scale * 2),
          reason: '$size $scale $label',
        );
      }
      expect(speech.center.dx, closeTo(collection.center.dx, 1));
      expect(speech.bottom, lessThan(tester.getRect(_judge).top));
      // 不蓋住鏡子裡的輸入框。
      final input = tester.getRect(find.byKey(const Key('dajare_input')));
      for (final rect in [topic, collection, settings, speech]) {
        expect(rect.overlaps(input), isFalse, reason: '$size');
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('without room the buttons move below the mirror', (tester) async {
    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 3.0),
      (const Size(375, 812), 1.1),
      (const Size(375, 812), 1.3),
      (const Size(375, 812), 3.0),
      (const Size(812, 375), 1.0),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(_app(const HomeScreen(), textScale: scale));
      await tester.pumpAndSettle();
      final reason = '$size $scale';
      expect(tester.takeException(), isNull, reason: reason);
      final mirror = tester.getRect(find.byType(MagicMirror));
      expect(tester.getRect(_speech).top, greaterThan(mirror.bottom));
      for (final label in _entries) {
        expect(
          _entry(tester, label).top,
          greaterThan(tester.getRect(_speech).bottom),
          reason: reason,
        );
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text(label).hitTestable(), findsOneWidget, reason: reason);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the keyboard leaves only the speech button', (tester) async {
    for (final size in const [Size(375, 812), Size(320, 568)]) {
      tester.view.physicalSize = size;
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpWidget(_app(const HomeScreen()));
      await tester.pumpAndSettle();
      for (final label in _entries) {
        expect(find.text(label), findsNothing);
      }
      expect(tester.getSize(_speech).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(_speech);
      await tester.pumpAndSettle();
      expect(_speech.hitTestable(), findsOneWidget, reason: '$size');
      expect(
        tester.getRect(_judge).bottom,
        lessThanOrEqualTo(size.height - 260),
      );
      await tester.pumpWidget(const SizedBox());
    }
  });
}
