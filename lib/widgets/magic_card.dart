import 'package:flutter/material.dart';

import '../models/character_presentation.dart';
import '../theme/magic_theme.dart';
import 'selected_character.dart';

enum MagicCardFrame {
  gold([MagicColors.sun, Color(0xFFE8960F)], MagicColors.gemEdge),
  pink([MagicColors.softPink, MagicColors.pink], MagicColors.deepPink),
  // 水藍寶石在水藍框上不明顯，改用黃色。
  aqua(
    [MagicColors.softAqua, MagicColors.aqua],
    Color(0xFF2391A3),
    gem: MagicColors.sun,
  );

  const MagicCardFrame(this.colors, this.edge, {this.gem = MagicColors.aqua});

  final List<Color> colors;
  final Color edge;

  /// 與深粉交錯的寶石顏色。
  final Color gem;
}

/// 有寶石邊框的魔法卡片；內容放在奶白底上，一般文字可以直接使用。
class MagicCard extends StatelessWidget {
  const MagicCard({
    super.key,
    required this.child,
    this.frame = MagicCardFrame.gold,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final MagicCardFrame frame;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _FramePainter(frame),
    child: Padding(
      padding: const EdgeInsets.all(_FramePainter.thickness),
      child: Material(
        color: MagicColors.milk,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// 沿著邊框繞一圈的寶石位置，間距約 28。
///
/// 從上緣中央開始，左右才會對稱；數量取偶數，接縫處顏色也能交錯。
@visibleForTesting
List<Offset> magicCardGems(Size size) {
  const inset = _FramePainter.thickness / 2;
  const radius = Radius.circular(28 - inset);
  final rect = (Offset.zero & size).deflate(inset);
  final path = Path()
    ..moveTo(rect.center.dx, rect.top)
    ..lineTo(rect.right - radius.x, rect.top)
    ..arcToPoint(Offset(rect.right, rect.top + radius.y), radius: radius)
    ..lineTo(rect.right, rect.bottom - radius.y)
    ..arcToPoint(Offset(rect.right - radius.x, rect.bottom), radius: radius)
    ..lineTo(rect.left + radius.x, rect.bottom)
    ..arcToPoint(Offset(rect.left, rect.bottom - radius.y), radius: radius)
    ..lineTo(rect.left, rect.top + radius.y)
    ..arcToPoint(Offset(rect.left + radius.x, rect.top), radius: radius)
    ..close();
  final metric = path.computeMetrics().first;
  final count = (metric.length / 28 / 2).round() * 2;
  return [
    for (var i = 0; i < count; i++)
      metric.getTangentForOffset(metric.length * i / count)!.position,
  ];
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.frame);

  static const thickness = 8.0;

  final MagicCardFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(bounds, const Radius.circular(28));
    canvas
      ..drawRRect(shape.shift(const Offset(0, 4)), Paint()..color = frame.edge)
      ..drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: frame.colors,
          ).createShader(bounds),
      );

    for (final (index, center) in magicCardGems(size).indexed) {
      canvas
        ..drawCircle(center, 5, Paint()..color = Colors.white)
        ..drawCircle(
          center,
          3.5,
          Paint()..color = index.isEven ? MagicColors.deepPink : frame.gem,
        );
    }
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) => oldDelegate.frame != frame;
}

/// 選中的角色從 [child] 後方探出上半身；只靠 [child] 遮住，不裁切素材。
class CharacterPeek extends StatelessWidget {
  const CharacterPeek({
    super.key,
    required this.characterHeight,
    required this.imageKey,
    required this.child,
  });

  final double characterHeight;
  final Key imageKey;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    // 把外層的寬度傳給 child，內容較短時卡片才不會縮窄偏左。
    fit: StackFit.passthrough,
    children: [
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SelectedCharacter(
          reaction: CharacterReaction.normal,
          imageKey: imageKey,
          height: characterHeight,
        ),
      ),
      Padding(
        padding: EdgeInsets.only(top: characterHeight * .48),
        child: child,
      ),
    ],
  );
}
