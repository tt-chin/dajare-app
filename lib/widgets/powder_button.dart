import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/magic_theme.dart';

/// 粉餅的顏色；只用於裝飾，功能一律以圖示與文字說明。
enum PowderColor {
  pink(Color(0xFFFFC2DE), Color(0xFFFF9CCB)),
  aqua(Color(0xFFB5F0F6), Color(0xFF7FDDE9)),
  lilac(Color(0xFFE6DAFB), Color(0xFFCDB6F2)),
  milk(Color(0xFFFFEFF7), Color(0xFFFFD9EB)),
  gold(MagicColors.buttonTop, MagicColors.buttonBottom);

  const PowderColor(this.top, this.bottom);

  final Color top;
  final Color bottom;
}

/// 文字相對於粉餅的位置；[hidden] 時文字只用於提示與螢幕閱讀器。
enum PowderLabel { below, beside, hidden }

/// 次要操作用的圓形粉餅按鈕。主要操作使用 `PrimaryActionButton`。
///
/// 整個按鈕（粉餅與文字）都可以點。
class PowderButton extends StatelessWidget {
  const PowderButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.color = PowderColor.pink,
    this.labelPosition = PowderLabel.below,
    this.size = 68,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final PowderColor color;
  final PowderLabel labelPosition;

  /// 粉餅的高度，包含下緣的厚度。
  final double size;

  /// 以轉圈代替圖示。
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final button = TextButton(
      onPressed: onPressed,
      // 有 foregroundBuilder 時預設會裁切，會切掉焦點外框。
      clipBehavior: Clip.none,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size.square(48),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        overlayColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
      ).copyWith(foregroundBuilder: _buildContent),
      child: const SizedBox.shrink(),
    );
    return labelPosition == PowderLabel.hidden
        // 名稱由圖示提供，才會和按鈕在同一個節點；提示本身不再重複讀。
        ? Tooltip(message: label, excludeFromSemantics: true, child: button)
        : button;
  }

  Widget _buildContent(
    BuildContext context,
    Set<WidgetState> states,
    Widget? _,
  ) {
    final pan = _Pan(
      icon: icon,
      semanticLabel: labelPosition == PowderLabel.hidden ? label : null,
      color: color,
      size: size,
      busy: busy,
      states: states,
    );
    if (labelPosition == PowderLabel.hidden) return pan;

    final beside = labelPosition == PowderLabel.beside;
    final textTheme = Theme.of(context).textTheme;
    // 奶白底讓文字在天空、彩虹與雲上都清楚。
    final text = DecoratedBox(
      decoration: const BoxDecoration(
        color: MagicColors.milk,
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: beside ? 12 : 7,
          vertical: beside ? 6 : 2,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: (beside ? textTheme.titleSmall : textTheme.labelMedium)
              ?.copyWith(
                color: states.contains(WidgetState.disabled)
                    ? MagicColors.disabledText
                    : MagicColors.ink,
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
        ),
      ),
    );
    return Flex(
      direction: beside ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      spacing: beside ? 6 : 3,
      children: [
        pan,
        if (beside) Flexible(child: text) else text,
      ],
    );
  }
}

/// 粉餅本體：玫瑰粉外框、有光澤的粉面與下緣的厚度。按下時整顆下沉。
class _Pan extends StatelessWidget {
  const _Pan({
    required this.icon,
    required this.semanticLabel,
    required this.color,
    required this.size,
    required this.busy,
    required this.states,
  });

  static const _depth = 4.0;

  final IconData icon;
  final String? semanticLabel;
  final PowderColor color;
  final double size;
  final bool busy;
  final Set<WidgetState> states;

  @override
  Widget build(BuildContext context) {
    final disabled = states.contains(WidgetState.disabled);
    final sink = !disabled && states.contains(WidgetState.pressed)
        ? _depth - 1
        : 0.0;
    final diameter = size - _depth;
    final foreground = disabled ? MagicColors.disabledText : MagicColors.ink;

    return Padding(
      padding: const EdgeInsets.only(bottom: _depth),
      child: Transform.translate(
        offset: Offset(0, sink),
        child: Container(
          width: diameter,
          height: diameter,
          padding: EdgeInsets.all(diameter * .08),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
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
              BoxShadow(
                color: MagicColors.powderEdge,
                offset: Offset(0, _depth - sink),
              ),
            ],
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: disabled ? MagicColors.disabledFill : null,
              gradient: disabled
                  ? null
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [color.top, color.bottom],
                    ),
            ),
            child: CustomPaint(
              painter: disabled ? null : const PowderGlossPainter(),
              child: Center(
                child: busy
                    ? SizedBox.square(
                        dimension: diameter * .36,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: foreground,
                        ),
                      )
                    : Icon(
                        icon,
                        size: diameter * .48,
                        color: foreground,
                        semanticLabel: semanticLabel,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 左上角的弧形反光；圓形粉餅與膠囊形的主要按鈕共用。
class PowderGlossPainter extends CustomPainter {
  const PowderGlossPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // 放大文字使按鈕變高時，反光仍貼著左上角的弧。
    final diameter = math.min(size.height, 56.0);
    canvas.drawArc(
      (Offset.zero & Size.square(diameter)).deflate(diameter * .11),
      3.5,
      .8,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = diameter * .06
        ..color = Colors.white.withValues(alpha: .85),
    );
  }

  @override
  bool shouldRepaint(PowderGlossPainter oldDelegate) => false;
}
