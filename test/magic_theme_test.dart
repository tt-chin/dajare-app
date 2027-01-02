import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/powder_button.dart';
import 'package:dajare_app/widgets/primary_action_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildMagicTheme(),
  home: Scaffold(body: Center(child: child)),
);

final _button = find.byType(FilledButton);
final _faceFinder = find.byKey(const Key('primary_button_face'));

BoxDecoration _face(WidgetTester tester) =>
    tester.widget<DecoratedBox>(_faceFinder).decoration as BoxDecoration;

/// 外框的厚度與焦點外框。
List<BoxShadow> _shadows(WidgetTester tester) => _frame(tester).boxShadow!;

LinearGradient _rim(WidgetTester tester) =>
    _frame(tester).gradient! as LinearGradient;

BoxDecoration _frame(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(
      find.descendant(of: _button, matching: find.byType(DecoratedBox)),
    )
    .map((box) => box.decoration)
    .whereType<BoxDecoration>()
    .firstWhere((decoration) => decoration.boxShadow != null);

Color _labelColor(WidgetTester tester) =>
    tester.renderObject<RenderParagraph>(find.text('判定する！')).text.style!.color!;

void main() {
  test('text colors keep at least 4.5:1 contrast', () {
    final scheme = buildMagicTheme().colorScheme;
    final pairs = <String, (Color, Color)>{
      'body on background': (scheme.onSurface, MagicColors.milk),
      'body on card': (scheme.onSurface, scheme.surface),
      'primary on background': (scheme.primary, MagicColors.milk),
      'error on background': (scheme.error, MagicColors.milk),
      'counter on mirror': (scheme.onSurfaceVariant, MagicColors.milk),
      'onPrimary': (scheme.onPrimary, scheme.primary),
      'primary container': (scheme.onPrimaryContainer, scheme.primaryContainer),
      'selected character': (scheme.primary, scheme.primaryContainer),
      'secondary container': (
        scheme.onSecondaryContainer,
        scheme.secondaryContainer,
      ),
    };
    for (final MapEntry(:key, value: (text, background)) in pairs.entries) {
      expect(
        contrast(text, background),
        greaterThanOrEqualTo(4.5),
        reason: key,
      );
    }
  });

  // 範例文字是唯一核准低於 4.5:1 的例外；改色需要 code owner 核准。
  test('example text keeps the approved color', () {
    expect(MagicColors.hint, const Color(0xFFA39EA2));
  });

  test('white title keeps 3:1 on the top of the sky', () {
    for (final color in [MagicColors.skyTop, MagicColors.pink]) {
      expect(contrast(Colors.white, color), greaterThanOrEqualTo(3));
    }
  });

  testWidgets('primary button is at least 56dp, sinks and still taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(
        PrimaryActionButton(
          label: '判定する！',
          icon: Icons.star,
          onPressed: () => taps++,
        ),
      ),
    );
    expect(tester.getSize(_button), const Size(220, 60));
    expect(_shadows(tester).single.offset.dy, 5);
    for (final color in _face(tester).gradient!.colors) {
      expect(contrast(_labelColor(tester), color), greaterThanOrEqualTo(4.5));
    }

    expect(_rim(tester).colors, [
      MagicColors.powderRimTop,
      MagicColors.powderRimBottom,
    ]);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is PowderGlossPainter,
      ),
      findsOneWidget,
    );

    final top = tester.getTopLeft(_faceFinder).dy;
    final gesture = await tester.startGesture(tester.getCenter(_button));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_shadows(tester).single.offset.dy, 1);
    expect(tester.getTopLeft(_faceFinder).dy, top + 4);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_shadows(tester).single.offset.dy, 5);
    expect(taps, 1);
  });

  testWidgets('disabled primary button is flat', (tester) async {
    await tester.pumpWidget(
      _app(
        const PrimaryActionButton(
          label: '判定する！',
          icon: Icons.star,
          onPressed: null,
        ),
      ),
    );
    expect(_shadows(tester), isEmpty);
    expect(
      contrast(_labelColor(tester), _face(tester).color!),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('focused primary button has an outline', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await tester.pumpWidget(
      _app(
        PrimaryActionButton(label: '判定する！', icon: Icons.star, onPressed: () {}),
      ),
    );
    Focus.of(tester.element(find.byIcon(Icons.star))).requestFocus();
    await tester.pumpAndSettle();
    final shadows = _shadows(tester);
    final edge = shadows.last;
    final outlines = shadows.where((s) => s.color == MagicColors.ink);
    expect(edge.color, MagicColors.powderEdge);
    // 外框的下緣要比按鈕的厚度低，才看得到。
    expect(
      outlines.any((s) => s.offset.dy + s.spreadRadius > edge.offset.dy),
      isTrue,
    );
    expect(outlines.any((s) => s.offset == Offset.zero), isTrue);
  });

  testWidgets('screen readers get one primary button with its label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        PrimaryActionButton(label: '判定する！', icon: Icons.star, onPressed: () {}),
      ),
    );
    expect(
      tester.getSemantics(find.text('判定する！')),
      isSemantics(
        label: '判定する！',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('large wrapped label stays inside the button', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const label = 'ダジャレを入力する';
    for (final scale in [2.0, 3.0]) {
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: PrimaryActionButton(
                label: label,
                icon: Icons.star,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      final button = tester.getRect(_button);
      expect(button.height, greaterThan(60));
      final material = tester.widget<Material>(
        find.descendant(
          of: find.byType(PrimaryActionButton),
          matching: find.byType(Material),
        ),
      );
      final shape = material.shape!.getOuterPath(button);
      final text = tester.renderObject<RenderParagraph>(find.text(label));
      final lines = text.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: label.length),
      );
      for (final line in lines) {
        final rect = line.toRect().shift(text.localToGlobal(Offset.zero));
        for (final corner in [
          rect.topLeft,
          rect.topRight - const Offset(.01, 0),
          rect.bottomLeft - const Offset(0, .01),
          rect.bottomRight - const Offset(.01, .01),
        ]) {
          expect(shape.contains(corner), isTrue, reason: '$scale: $corner');
        }
      }
    }
  });

  test('disabled secondary button has a muted border', () {
    final side = buildMagicTheme().outlinedButtonTheme.style!.side!;
    expect(side.resolve({})!.color, MagicColors.pink);
    expect(
      side.resolve({WidgetState.disabled})!.color,
      MagicColors.disabledFill,
    );
    expect(side.resolve({WidgetState.focused})!.color, MagicColors.deepPink);
  });
}
