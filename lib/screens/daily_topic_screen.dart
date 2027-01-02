import 'package:flutter/material.dart';

import '../data/daily_topics.dart';
import '../models/daily_topic.dart';
import '../theme/magic_theme.dart';
import '../widgets/magic_card.dart';
import '../widgets/magic_effects.dart';
import '../widgets/magic_scaffold.dart';
import '../widgets/powder_button.dart';
import '../widgets/primary_action_button.dart';

class DailyTopicScreen extends StatefulWidget {
  const DailyTopicScreen({super.key, this.topic});

  final DailyTopic? topic;

  @override
  State<DailyTopicScreen> createState() => _DailyTopicScreenState();
}

class _DailyTopicScreenState extends State<DailyTopicScreen> {
  late final DailyTopic _topic;
  bool _showHint = false;

  @override
  void initState() {
    super.initState();
    _topic = widget.topic ?? selectDailyTopic(DateTime.now());
  }

  /// 帶著題目回到既有的變身鏡。
  void _createDajare() => Navigator.of(context).pop(_topic.word);

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final shortScreen = MediaQuery.sizeOf(context).height < 700;
    return MagicScaffold(
      title: '今日のお題',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CharacterPeek(
                  characterHeight: shortScreen ? 130 : 220,
                  imageKey: const Key('daily_topic_character_asset'),
                  child: MagicCard(
                    child: Column(
                      children: [
                        Text(
                          'きょうは、このことば！',
                          textAlign: TextAlign.center,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: MagicColors.deepPink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _Ribbon(
                          child: Text(
                            _topic.category,
                            key: const Key('daily_topic_category'),
                            textAlign: TextAlign.center,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const HeartGem(size: 56),
                        Text(
                          _topic.word,
                          key: const Key('daily_topic_word'),
                          textAlign: TextAlign.center,
                          style: textTheme.displaySmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _topic.description,
                          key: const Key('daily_topic_description'),
                          textAlign: TextAlign.center,
                          style: textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showHint) ...[
                  const SizedBox(height: 16),
                  MagicCard(
                    frame: MagicCardFrame.aqua,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const ExcludeSemantics(
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            color: MagicColors.gemEdge,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _topic.hint,
                              key: const Key('daily_topic_hint'),
                              style: textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                PrimaryActionButton(
                  key: const Key('create_dajare_button'),
                  label: 'ダジャレを作る',
                  icon: Icons.edit_rounded,
                  onPressed: _createDajare,
                ),
                const SizedBox(height: 16),
                Center(
                  child: PowderButton(
                    key: const Key('show_hint_button'),
                    label: 'ヒントをみる',
                    icon: Icons.lightbulb_outline_rounded,
                    color: PowderColor.milk,
                    onPressed: _showHint
                        ? null
                        : () => setState(() => _showHint = true),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 兩端有缺口的緞帶標籤。
class _Ribbon extends StatelessWidget {
  const _Ribbon({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const _RibbonClipper(),
    child: ColoredBox(
      color: MagicColors.deepPink,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 6),
        child: child,
      ),
    ),
  );
}

class _RibbonClipper extends CustomClipper<Path> {
  const _RibbonClipper();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width - 12, size.height / 2)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..lineTo(12, size.height / 2)
    ..close();

  @override
  bool shouldReclip(_RibbonClipper oldClipper) => false;
}
