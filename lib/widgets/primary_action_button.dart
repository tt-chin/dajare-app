import 'package:flutter/material.dart';

import '../theme/magic_theme.dart';

class PrimaryActionButton extends StatelessWidget {
  const PrimaryActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.isPrimary = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(56)),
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
        RoundedRectangleBorder(borderRadius: magicButtonRadius),
      ),
    );

    if (isPrimary) {
      return FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: style.copyWith(
          backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? MagicColors.disabledText
                : MagicColors.ink,
          ),
          elevation: const WidgetStatePropertyAll(0),
          backgroundBuilder: _buildRaisedBackground,
        ),
        // 有 backgroundBuilder 時預設會裁切，會切掉按鈕下緣的厚度。
        clipBehavior: Clip.none,
      );
    }

    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: style,
    );
  }

  static const _depth = 5.0;

  /// 黃色立體按鈕；按下時整顆下沉，停用時變成沒有厚度的灰粉色。
  static Widget _buildRaisedBackground(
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
        decoration: ShapeDecoration(
          shape: RoundedRectangleBorder(
            borderRadius: magicButtonRadius,
            side: states.contains(WidgetState.focused)
                ? const BorderSide(color: MagicColors.deepPink, width: 3)
                : BorderSide.none,
          ),
          color: disabled ? MagicColors.disabledFill : null,
          gradient: disabled
              ? null
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [MagicColors.buttonTop, MagicColors.buttonBottom],
                ),
          shadows: disabled
              ? null
              : [
                  BoxShadow(
                    color: MagicColors.buttonEdge,
                    offset: Offset(0, _depth - sink),
                  ),
                ],
        ),
        child: child,
      ),
    );
  }
}
