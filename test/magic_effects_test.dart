import 'package:dajare_app/widgets/magic_effects.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Scaffold(body: child),
    ),
  ),
);

void main() {
  testWidgets('sparkles loop, and stop when animate is turned off', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const MagicSparkles()));
    await tester.pump(const Duration(seconds: 5));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(_app(const MagicSparkles(animate: false)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reduced motion shows still sparkles', (tester) async {
    await tester.pumpWidget(_app(const MagicSparkles(), reduceMotion: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(
      find.descendant(
        of: find.byType(MagicSparkles),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });

  testWidgets('sparkles pause in background and resume in foreground', (
    tester,
  ) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await tester.pumpWidget(_app(const MagicSparkles()));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    // 背景中不會排程新畫面，直接確認 ticker 已停止。
    expect(tester.binding.transientCallbackCount, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('sparkles stop while another screen covers them', (tester) async {
    await tester.pumpWidget(_app(const MagicSparkles()));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('decorations do not block taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(
        Stack(
          children: [
            Center(
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('おす'),
              ),
            ),
            const Positioned.fill(child: MagicSparkles(animate: false)),
            const Center(child: HeartGem()),
          ],
        ),
      ),
    );
    await tester.tap(find.text('おす'), warnIfMissed: false);
    expect(taps, 1);
  });

  testWidgets('gem keeps its child readable by screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(const Center(child: HeartGem(size: 160, child: Text('80点')))),
    );
    expect(tester.getSize(find.byType(HeartGem)), const Size.square(160));
    expect(find.bySemanticsLabel('80点'), findsOneWidget);
    semantics.dispose();
  });
}
