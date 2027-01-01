import 'package:flutter/material.dart';

import '../theme/magic_theme.dart';
import 'magic_effects.dart';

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
    return Stack(
      children: [
        const Positioned.fill(child: MagicBackground()),
        const Positioned.fill(child: MagicSparkles()),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: title == null
              ? null
              : AppBar(
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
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
