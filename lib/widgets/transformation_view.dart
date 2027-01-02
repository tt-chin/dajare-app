import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/character_presentation.dart';
import '../theme/magic_theme.dart';
import 'character_performance.dart';
import 'magic_effects.dart';

/// 文字光球的數量上限；超過時只取前面的字。
const maxTextOrbs = 10;

/// 變成光球的字。略過空白，表情符號等組合字元算一個字。
List<String> textOrbs(String text) => text.characters
    .where((character) => character.trim().isNotEmpty)
    .take(maxTextOrbs)
    .toList();

/// 變身中：等待判定時的畫面。收到結果或錯誤後由呼叫端直接移除。
class TransformationView extends StatelessWidget {
  const TransformationView({super.key, required this.text});

  /// 使用者送出的文字，會變成環繞角色的光球。
  final String text;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final stageSize = MediaQuery.sizeOf(context).height < 700 ? 260.0 : 340.0;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: MagicBackground()),
          if (!reduceMotion) const Positioned.fill(child: MagicSparkles()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: SizedBox(
                        height: stageSize,
                        width: double.infinity,
                        child: _Stage(
                          text: text,
                          showEffects: !reduceMotion,
                          characterHeight: stageSize * .74,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        child: Text(
                          'ダジャレチェック中！',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(color: MagicColors.deepPink),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 角色與前後兩層特效；繞到後方的緞帶與光球會被角色遮住。
class _Stage extends StatefulWidget {
  const _Stage({
    required this.text,
    required this.showEffects,
    required this.characterHeight,
  });

  final String text;
  final bool showEffects;
  final double characterHeight;

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  // 只排版一次，繪製每一幀時重複使用；減少動畫時不需要，維持 null。
  List<TextPainter>? _labels;

  List<TextPainter> _layoutLabels() => [
    for (final character in textOrbs(widget.text))
      TextPainter(
        text: TextSpan(
          text: character,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: MagicColors.deepPink,
            fontSize: 20,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];

  @override
  void dispose() {
    for (final label in _labels ?? const <TextPainter>[]) {
      label.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final character = Center(
      child: CharacterPerformance(
        reaction: CharacterReaction.normal,
        imageKey: const Key('judging_character_asset'),
        judgingHeight: widget.characterHeight,
      ),
    );
    if (!widget.showEffects) return character;

    final labels = _labels ??= _layoutLabels();
    return MagicLoop(
      duration: const Duration(seconds: 8),
      builder: (context, progress) => Stack(
        children: [
          _effects(progress, labels, front: false),
          Positioned.fill(child: character),
          _effects(progress, labels, front: true),
        ],
      ),
    );
  }

  Widget _effects(
    Animation<double> progress,
    List<TextPainter> labels, {
    required bool front,
  }) => Positioned.fill(
    child: DecorationLayer(
      child: CustomPaint(
        key: Key(front ? 'transformation_front' : 'transformation_back'),
        painter: _TransformationPainter(progress, labels, front: front),
      ),
    ),
  );
}

class _TransformationPainter extends CustomPainter {
  _TransformationPainter(this.progress, this.labels, {required this.front})
    : super(repaint: progress);

  final Animation<double> progress;
  final List<TextPainter> labels;

  /// true 畫角色前方的部分，false 畫愛心光環與角色後方的部分。
  final bool front;

  static const _ribbonSteps = 60;
  static const _ribbonColors = [
    (MagicColors.sun, Color(0xFFF2A81D)),
    (MagicColors.aqua, Color(0xFF2A9FB5)),
  ];

  // 所有動作在一圈內都轉整數次，循環接點才不會跳動。
  double get _turn => 2 * math.pi * progress.value;

  @override
  void paint(Canvas canvas, Size size) {
    if (!front) _paintHalo(canvas, size);
    for (final (index, colors) in _ribbonColors.indexed) {
      _paintRibbon(canvas, size, math.pi * index, colors);
    }
    _paintOrbs(canvas, size);
  }

  void _paintHalo(Canvas canvas, Size size) {
    final pulse = math.sin(_turn * 4);
    final scale = size.shortestSide / 200 * (.98 + .03 * pulse);
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-100, -96);
    for (final (width, color, alpha) in const [
      (16.0, Colors.white, .25),
      (9.0, MagicColors.sun, .55),
      (4.0, Colors.white, .95),
    ]) {
      canvas.drawPath(
        magicHeartPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round
          ..color = color.withValues(alpha: alpha * (.9 + .1 * pulse)),
      );
    }
    canvas.restore();
  }

  /// 螺旋緞帶：由下往上繞，前後兩半分別畫在不同圖層。
  void _paintRibbon(
    Canvas canvas,
    Size size,
    double phase,
    (Color, Color) colors,
  ) {
    final radius = math.min(size.width * .42, size.height * .42);
    (Offset, double, double) at(int step) {
      final s = step / _ribbonSteps;
      final angle = _turn * 2 + phase + s * 2.2 * math.pi;
      return (
        Offset(
          size.width / 2 + radius * (1 - .25 * s) * math.cos(angle),
          size.height * (.9 - .42 * s) + size.height * .1 * math.sin(angle),
        ),
        math.sin(angle),
        7 * math.sin(math.pi * s), // 兩端收尖。
      );
    }

    final paint = Paint()..color = front ? colors.$1 : colors.$2;
    final band = Path();
    for (var step = 0; step < _ribbonSteps; step++) {
      final (from, fromDepth, fromWidth) = at(step);
      final (to, toDepth, toWidth) = at(step + 1);
      if ((fromDepth + toDepth >= 0) != front) continue;
      band.addPolygon([
        from.translate(0, -fromWidth),
        to.translate(0, -toWidth),
        to.translate(0, toWidth),
        from.translate(0, fromWidth),
      ], true);
    }
    canvas.drawPath(band, paint);
  }

  void _paintOrbs(Canvas canvas, Size size) {
    final radiusX = size.width / 2 - 24;
    final radiusY = size.height * .2;
    for (final (index, label) in labels.indexed) {
      // 往左繞，光球在前方時由左到右的順序與文字相同。
      final angle = _turn - 2 * math.pi * index / labels.length + math.pi / 2;
      final depth = math.sin(angle);
      if ((depth >= 0) != front) continue;
      canvas
        ..save()
        ..translate(
          size.width / 2 + radiusX * math.cos(angle),
          size.height * .47 + radiusY * depth,
        )
        ..scale(.9 + .2 * depth)
        ..drawCircle(
          Offset.zero,
          23,
          Paint()..color = MagicColors.sun.withValues(alpha: .35),
        )
        ..drawCircle(Offset.zero, 18, Paint()..color = MagicColors.sun)
        ..drawCircle(Offset.zero, 16, Paint()..color = Colors.white);
      label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TransformationPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.labels != labels;
}
