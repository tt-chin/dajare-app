import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/primary_action_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return la > lb ? (la + .05) / (lb + .05) : (lb + .05) / (la + .05);
}

Widget _app(Widget child) => MaterialApp(
  theme: buildMagicTheme(),
  home: Scaffold(body: Center(child: child)),
);

ShapeDecoration _decoration(WidgetTester tester) {
  final box = tester
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(PrimaryActionButton),
          matching: find.byType(DecoratedBox),
        ),
      )
      .firstWhere((box) => box.decoration is ShapeDecoration);
  return box.decoration as ShapeDecoration;
}

BoxShadow? _edge(WidgetTester tester) => _decoration(tester).shadows?.single;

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
        _contrast(text, background),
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
      expect(_contrast(Colors.white, color), greaterThanOrEqualTo(3));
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
    final button = find.byType(PrimaryActionButton);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(56));
    expect(_edge(tester)!.offset.dy, 5);
    for (final color in _decoration(tester).gradient!.colors) {
      expect(_contrast(_labelColor(tester), color), greaterThanOrEqualTo(4.5));
    }

    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_edge(tester)!.offset.dy, 1);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_edge(tester)!.offset.dy, 5);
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
    expect(_edge(tester), isNull);
    expect(
      _contrast(_labelColor(tester), _decoration(tester).color!),
      greaterThanOrEqualTo(4.5),
    );
  });

  for (final isPrimary in [true, false]) {
    testWidgets(
      'large wrapped label stays inside the button (primary: $isPrimary)',
      (tester) async {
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
                    isPrimary: isPrimary,
                    onPressed: () {},
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);

          final button = tester.getRect(find.byType(PrimaryActionButton));
          expect(button.height, greaterThan(56));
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
      },
    );
  }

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
