import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/magic_theme.dart';

/// 立體愛心寶石。寶石本身是裝飾，[child]（例如分數）仍會提供給螢幕閱讀器。
class HeartGem extends StatelessWidget {
  const HeartGem({super.key, this.size = 200, this.child});

  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Positioned.fill(
            child: DecorationLayer(
              child: CustomPaint(painter: _HeartGemPainter()),
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

/// 緩慢閃爍的星星，放在 `Stack` 中填滿可用空間。
///
/// 減少動畫、app 不在前景或 [animate] 為 false 時停止，並顯示靜態星星。
class MagicSparkles extends StatelessWidget {
  const MagicSparkles({super.key, this.animate = true});

  final bool animate;

  @override
  Widget build(BuildContext context) => MagicLoop(
    duration: const Duration(seconds: 4),
    animate: animate,
    builder: (context, progress) => DecorationLayer(
      child: CustomPaint(
        painter: _SparklesPainter(progress),
        size: Size.infinite,
      ),
    ),
  );
}

/// 裝飾特效共用的循環，[builder] 會拿到 0～1 的進度。
///
/// 減少動畫、app 不在前景或 [animate] 為 false 時停止。
class MagicLoop extends StatefulWidget {
  const MagicLoop({
    super.key,
    required this.duration,
    required this.builder,
    this.animate = true,
  });

  final Duration duration;
  final Widget Function(BuildContext context, Animation<double> progress)
  builder;
  final bool animate;

  @override
  State<MagicLoop> createState() => _MagicLoopState();
}

class _MagicLoopState extends State<MagicLoop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _active = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(vsync: this, duration: widget.duration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateAnimation();
  }

  @override
  void didUpdateWidget(MagicLoop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateAnimation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _updateAnimation();
  }

  void _updateAnimation() {
    final shouldAnimate =
        widget.animate && _active && !MediaQuery.disableAnimationsOf(context);
    if (!shouldAnimate) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

/// 變身鏡的粉色天空、彩虹與雲。底色是亮粉，一般文字要放在白底元件上。
class MagicBackground extends StatelessWidget {
  const MagicBackground({super.key});

  @override
  Widget build(BuildContext context) => const DecorationLayer(
    child: CustomPaint(painter: _BackgroundPainter(), size: Size.infinite),
  );
}

/// 裝飾層共用設定：不擋觸控、不給螢幕閱讀器、隔離重繪。
class DecorationLayer extends StatelessWidget {
  const DecorationLayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(child: RepaintBoundary(child: child)),
  );
}

/// 以 200×200 為基準的愛心外框。
final magicHeartPath = Path()
  ..moveTo(100, 176)
  ..cubicTo(70, 150, 10, 112, 10, 62)
  ..cubicTo(10, 28, 34, 10, 58, 10)
  ..cubicTo(78, 10, 92, 20, 100, 36)
  ..cubicTo(108, 20, 122, 10, 142, 10)
  ..cubicTo(166, 10, 190, 28, 190, 62)
  ..cubicTo(190, 112, 130, 150, 100, 176)
  ..close();

class _HeartGemPainter extends CustomPainter {
  const _HeartGemPainter();

  static const _center = Offset(100, 93);

  // 寶石切面：顏色與多邊形頂點。
  static const _facets = <(Color, List<Offset>)>[
    (
      Color(0xFFFF9DCB),
      [
        Offset(0, 0),
        Offset(100, 0),
        Offset(100, 36),
        Offset(56, 58),
        Offset(0, 70),
      ],
    ),
    (
      Color(0xFFFFC6E1),
      [Offset(20, 0), Offset(80, 0), Offset(100, 36), Offset(56, 58)],
    ),
    (
      Color(0xFFFF70B2),
      [
        Offset(100, 36),
        Offset(140, 0),
        Offset(200, 0),
        Offset(200, 70),
        Offset(144, 58),
      ],
    ),
    (
      Color(0xFFE52F88),
      [
        Offset(144, 58),
        Offset(200, 60),
        Offset(200, 120),
        Offset(100, 180),
        Offset(130, 120),
      ],
    ),
    (Color(0xFFC91874), [Offset(70, 120), Offset(130, 120), Offset(100, 186)]),
    (
      Color(0xFFF5428F),
      [
        Offset(0, 66),
        Offset(56, 58),
        Offset(70, 120),
        Offset(100, 186),
        Offset(0, 120),
      ],
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200, size.height / 200);

    // 往下疊出金色厚度，再畫正面的金框。
    final edge = Paint()..color = MagicColors.gemEdge;
    for (var depth = 12.0; depth > 0; depth -= 2) {
      canvas.drawPath(magicHeartPath.shift(Offset(0, depth)), edge);
    }
    canvas.drawPath(magicHeartPath, Paint()..color = MagicColors.gemRim);

    canvas
      ..translate(_center.dx, _center.dy)
      ..scale(.88)
      ..translate(-_center.dx, -_center.dy)
      ..clipPath(magicHeartPath)
      ..drawPath(magicHeartPath, Paint()..color = MagicColors.pink);
    for (final (color, points) in _facets) {
      canvas.drawPath(Path()..addPolygon(points, true), Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_HeartGemPainter oldDelegate) => false;
}

class _SparklesPainter extends CustomPainter {
  _SparklesPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  // 位置（畫面比例）、半徑、閃爍相位。固定值讓每次畫面一致。
  static const _stars = <(double, double, double, double)>[
    (.05, .22, 9, 0),
    (.93, .25, 11, .35),
    (.22, .30, 6, .6),
    (.82, .34, 7, .15),
    (.05, .55, 8, .8),
    (.95, .60, 9, .5),
    (.16, .80, 10, .25),
    (.86, .86, 7, .7),
    (.74, .20, 6, .45),
  ];
  static const _colors = [MagicColors.sun, Colors.white, MagicColors.aqua];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (index, (x, y, radius, phase)) in _stars.indexed) {
      // 每 4 秒明暗一次，最暗仍有 0.5，不會快速閃爍或完全消失。
      final glow = .75 + .25 * math.sin(2 * math.pi * (progress.value + phase));
      canvas.drawPath(
        _starPath(Offset(x * size.width, y * size.height), radius * glow),
        Paint()
          ..color = _colors[index % _colors.length].withValues(alpha: glow),
      );
    }
  }

  static Path _starPath(Offset center, double radius) => Path()
    ..addPolygon([
      for (var i = 0; i < 10; i++)
        center +
            Offset.fromDirection(
              -math.pi / 2 + i * math.pi / 5,
              i.isEven ? radius : radius * .48,
            ),
    ], true);

  @override
  bool shouldRepaint(_SparklesPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _BackgroundPainter extends CustomPainter {
  const _BackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas
      ..clipRect(bounds)
      ..drawRect(
        bounds,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [MagicColors.skyTop, MagicColors.pink, Color(0xFFFFB3D9)],
            stops: [0, .3, 1],
          ).createShader(bounds),
      );

    final radius = size.width * .8;
    final center = Offset(size.width / 2, size.height * .28 + radius);
    const rainbow = [MagicColors.sun, MagicColors.aqua, MagicColors.softPink];
    for (final (index, color) in rainbow.indexed) {
      canvas.drawCircle(
        center,
        radius - 22 * index,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 22
          ..color = color.withValues(alpha: .75),
      );
    }

    final cloud = Paint()..color = MagicColors.milk;
    for (final (x, y, r) in const [
      (.05, .90, .26),
      (.38, .96, .22),
      (.68, .95, .24),
      (1.0, .90, .25),
    ]) {
      canvas.drawCircle(
        Offset(x * size.width, y * size.height),
        r * size.width,
        cloud,
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * .93, size.width, size.height),
      cloud,
    );
  }

  @override
  bool shouldRepaint(_BackgroundPainter oldDelegate) => false;
}
