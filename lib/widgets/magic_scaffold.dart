import 'package:flutter/material.dart';

import '../theme/magic_theme.dart';
import 'magic_effects.dart';
import 'powder_button.dart';

/// 次要畫面共用的外框：魔法天空、星星與白色標題。
///
/// 天空是亮粉色，[child] 裡的一般文字要放在 `MagicCard` 等淺色底上。
class MagicScaffold extends StatelessWidget {
  const MagicScaffold({super.key, this.title, required this.child});

  /// 為 null 時不顯示標題列，用於第一次啟動的選角色。
  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    // 從變身鏡打開時才有返回按鈕。
    final canGoBack = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    return Stack(
      children: [
        const Positioned.fill(child: MagicBackground()),
        if (title != null) const _TitleShade(),
        const Positioned.fill(child: MagicSparkles()),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: title == null
              ? null
              : AppBar(
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  leadingWidth: 72,
                  leading: canGoBack
                      ? Center(
                          child: PowderButton(
                            key: const Key('back_to_mirror'),
                            label: 'もどる',
                            icon: Icons.home_rounded,
                            color: PowderColor.milk,
                            labelPosition: PowderLabel.hidden,
                            size: 48,
                            onPressed: () => Navigator.maybePop(context),
                          ),
                        )
                      : null,
                  title: Text(
                    title,
                    style: const TextStyle(
                      shadows: [
                        Shadow(
                          color: MagicColors.deepPink,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
          body: SafeArea(child: child),
        ),
      ],
    );
  }
}

/// 標題列後方的深粉色，讓白色標題的對比達 4.5:1。
class _TitleShade extends StatelessWidget {
  const _TitleShade();

  static const _fade = 96.0;

  @override
  Widget build(BuildContext context) {
    final barHeight = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final shade = MagicColors.deepPink.withValues(alpha: .5);
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: barHeight + _fade,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            // 標題列維持同樣深度，往下才淡出。
            colors: [shade, shade, shade.withValues(alpha: 0)],
            stops: [0, barHeight / (barHeight + _fade), 1],
          ),
        ),
      ),
    );
  }
}
