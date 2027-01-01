import 'package:flutter/material.dart';

import '../models/character_presentation.dart';
import '../theme/magic_theme.dart';
import 'selected_character.dart';

enum MagicCardFrame {
  gold([MagicColors.sun, Color(0xFFE8960F)], MagicColors.gemEdge),
  pink([MagicColors.softPink, MagicColors.pink], MagicColors.deepPink),
  aqua([MagicColors.softAqua, MagicColors.aqua], Color(0xFF2391A3));

  const MagicCardFrame(this.colors, this.edge);

  final List<Color> colors;
  final Color edge;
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

    // 上下邊框中央各三顆寶石。
    final middle = bounds.deflate(thickness / 2);
    for (final y in [middle.top, middle.bottom]) {
      for (final (index, offset) in const [-28.0, 0.0, 28.0].indexed) {
        final center = Offset(middle.center.dx + offset, y);
        canvas
          ..drawCircle(center, 5, Paint()..color = Colors.white)
          ..drawCircle(
            center,
            3.5,
            Paint()
              ..color = index == 1 ? MagicColors.deepPink : MagicColors.aqua,
          );
      }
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
