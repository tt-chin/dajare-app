import 'package:flutter/material.dart';

import '../theme/magic_theme.dart';
import 'powder_button.dart';

/// 主要操作用的短膠囊按鈕，置中顯示。次要操作使用 `PowderButton`。
///
/// 放大文字時會變寬、變高或換行，不鎖定尺寸。
class PrimaryActionButton extends StatelessWidget {
  const PrimaryActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(220, 60)),
      textStyle: WidgetStatePropertyAll(
        Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
      // 固定邊距與圓角，放大文字換行時才不會超出按鈕的弧角。
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      ),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: _radius),
      ),
    );

    final button = FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label, textAlign: TextAlign.center),
      style: style.copyWith(
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? MagicColors.disabledText
              : MagicColors.ink,
        ),
        elevation: const WidgetStatePropertyAll(0),
        backgroundBuilder: _buildBackground,
      ),
      // 有 backgroundBuilder 時預設會裁切，會切掉按鈕下緣的厚度。
      clipBehavior: Clip.none,
    );
    return Center(heightFactor: 1, child: button);
  }

  static const _radius = BorderRadius.all(Radius.circular(30));
  static const _rim = 5.0;
  static const _depth = 5.0;

  /// 黃色粉面與玫瑰粉外框；按下時整顆下沉，停用時變成沒有厚度的灰粉色。
  static Widget _buildBackground(
    BuildContext context,
    Set<WidgetState> states,
    Widget? child,
  ) {
    final disabled = states.contains(WidgetState.disabled);
    final sink = !disabled && states.contains(WidgetState.pressed)
        ? _depth - 1
        : 0.0;

    return Transform.translate(
      offset: Offset(0, sink),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: _radius,
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [MagicColors.powderRimTop, MagicColors.powderRimBottom],
          ),
          boxShadow: [
            // 焦點外框要連下緣的厚度一起包住。
            if (states.contains(WidgetState.focused))
              for (final y in [0.0, _depth - sink])
                BoxShadow(
                  color: MagicColors.ink,
                  offset: Offset(0, y),
                  spreadRadius: 3,
                ),
            if (!disabled)
              BoxShadow(
                color: MagicColors.powderEdge,
                offset: Offset(0, _depth - sink),
              ),
          ],
        ),
        child: Stack(
          // 讓文字填滿按鈕的最小尺寸，才會置中。
          fit: StackFit.passthrough,
          children: [
            // 粉面只是背景，不影響文字的位置與可以點的範圍。
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(_rim),
                child: DecoratedBox(
                  key: const Key('primary_button_face'),
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.all(
                      Radius.circular(30 - _rim),
                    ),
                    color: disabled ? MagicColors.disabledFill : null,
                    gradient: disabled
                        ? null
                        : const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              MagicColors.buttonTop,
                              MagicColors.buttonBottom,
                            ],
                          ),
                  ),
                  child: CustomPaint(
                    painter: disabled ? null : const PowderGlossPainter(),
                  ),
                ),
              ),
            ),
            ?child,
          ],
        ),
      ),
    );
  }
}
