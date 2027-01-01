import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/magic_theme.dart';

/// 寶石變身鏡的鏡框，[child]（輸入內容）放在鏡面裡。
///
/// 平常是圓形；文字放大使內容變高時，鏡子會跟著拉長，不截斷內容。
/// [compact] 用於鍵盤開啟時，改成較矮的橫長形。
class MagicMirror extends StatelessWidget {
  const MagicMirror({super.key, required this.child, this.compact = false});

  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.clamp(0.0, 320.0);
      return Center(
        heightFactor: 1,
        child: SizedBox(
          width: width,
          child: CustomPaint(
            painter: const _MirrorPainter(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 0 : width),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: width * .2,
                  vertical: compact ? 40 : width * .2,
                ),
                child: Center(heightFactor: 1, child: child),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _MirrorPainter extends CustomPainter {
  const _MirrorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    RRect inset(double amount) {
      final rect = bounds.deflate(amount);
      return RRect.fromRectAndRadius(
        rect,
        Radius.circular(rect.shortestSide / 2),
      );
    }

    final frame = inset(14);

    // 鏡框外圍的花邊。
    final petal = Paint()..color = MagicColors.softPink;
    for (final (_, center) in _pointsAlong(frame, 44)) {
      canvas.drawCircle(center, 14, petal);
    }

    canvas
      ..drawRRect(
        frame.shift(const Offset(0, 4)),
        Paint()..color = MagicColors.gemEdge,
      )
      ..drawRRect(
        frame,
        Paint()
          ..shader = ui.Gradient.linear(
            frame.outerRect.topCenter,
            frame.outerRect.bottomCenter,
            const [MagicColors.sun, MagicColors.gemRim, Color(0xFFE8960F)],
            const [0, .5, 1],
          ),
      )
      ..drawRRect(inset(30), Paint()..color = MagicColors.deepPink)
      ..drawRRect(inset(33), Paint()..color = MagicColors.milk);

    // 鏡框上交錯的寶石。
    for (final (index, center) in _pointsAlong(inset(22), 56)) {
      canvas
        ..drawCircle(center, 6, Paint()..color = Colors.white)
        ..drawCircle(
          center,
          4.5,
          Paint()..color = index.isEven ? MagicColors.aqua : MagicColors.pink,
        );
    }
  }

  /// 沿著邊框平均分布的點，間距約為 [spacing]；數量取偶數讓顏色能交錯。
  static Iterable<(int, Offset)> _pointsAlong(
    RRect rrect,
    double spacing,
  ) sync* {
    final metric = (Path()..addRRect(rrect)).computeMetrics().first;
    final count = (metric.length / spacing / 2).round() * 2;
    for (var i = 0; i < count; i++) {
      final tangent = metric.getTangentForOffset(metric.length * i / count);
      if (tangent != null) yield (i, tangent.position);
    }
  }

  @override
  bool shouldRepaint(_MirrorPainter oldDelegate) => false;
}
