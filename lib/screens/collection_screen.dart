import 'package:flutter/material.dart';

import '../models/character_presentation.dart';
import '../models/dajare_entry.dart';
import '../services/dajare_collection_service.dart';
import '../theme/magic_theme.dart';
import '../widgets/magic_card.dart';
import '../widgets/magic_effects.dart';
import '../widgets/magic_scaffold.dart';
import '../widgets/primary_action_button.dart';

typedef DajareEntriesLoader = Future<List<DajareEntry>> Function();

class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key, this.loadEntries});

  final DajareEntriesLoader? loadEntries;

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  late Future<List<DajareEntry>> _entries;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final loader =
        widget.loadEntries ?? const DajareCollectionService().loadEntries;
    _entries = loader();
  }

  void _retry() {
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    return MagicScaffold(
      title: 'ダジャレ図鑑',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: MagicColors.milk,
                borderRadius: BorderRadius.all(Radius.circular(16)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Text(
                  'ダジャレ図鑑には、新しいものから100件まで保存されます。',
                  key: const Key('collection_retention_notice'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<DajareEntry>>(
              future: _entries,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const _CollectionLoading();
                }
                if (snapshot.hasError) {
                  return _CollectionError(onRetry: _retry);
                }

                final entries = snapshot.data ?? const [];
                if (entries.isEmpty) {
                  return _CollectionEmpty(
                    onCreate: () => Navigator.of(context).pop(),
                  );
                }

                return ListView.separated(
                  key: const Key('collection_list'),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, index) =>
                      _DajareEntryCard(entry: entries[index], index: index),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DajareEntryCard extends StatelessWidget {
  const _DajareEntryCard({required this.entry, required this.index});

  final DajareEntry entry;
  final int index;

  @override
  Widget build(BuildContext context) {
    final reaction = CharacterPresentation.reactionForLevel(entry.level);
    final date = '${entry.createdAt.month}/${entry.createdAt.day}';

    final textTheme = Theme.of(context).textTheme;
    final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final gem = _ScoreGem(score: entry.score, size: 84 * textScale.clamp(1, 2));
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (reaction == CharacterReaction.legend)
          ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  const Icon(Icons.star_rounded, color: MagicColors.gemEdge),
              ],
            ),
          ),
        Text(entry.submittedText, style: textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(
          CharacterPresentation.reactionLabel(reaction),
          style: textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: MagicColors.deepPink,
          ),
        ),
        const SizedBox(height: 6),
        Text(entry.comment, style: textTheme.bodyLarge),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            date,
            key: Key('collection_entry_date_$index'),
            style: textTheme.bodyMedium,
          ),
        ),
      ],
    );

    return MagicCard(
      key: Key('collection_entry_$index'),
      frame: switch (reaction) {
        CharacterReaction.legend => MagicCardFrame.gold,
        CharacterReaction.genius => MagicCardFrame.aqua,
        _ => MagicCardFrame.pink,
      },
      padding: const EdgeInsets.all(14),
      // 放大文字時改成直排，詞句才有足夠寬度。
      child: textScale > 1.3
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: gem),
                details,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                gem,
                const SizedBox(width: 12),
                Expanded(child: details),
              ],
            ),
    );
  }
}

/// 顯示分數的小愛心寶石。
class _ScoreGem extends StatelessWidget {
  const _ScoreGem({required this.score, required this.size});

  final int score;
  final double size;

  @override
  Widget build(BuildContext context) => HeartGem(
    size: size,
    child: Padding(
      // 愛心的視覺中心比方形中心高；左右留白避免 100 点碰到金框。
      padding: EdgeInsets.fromLTRB(size * .14, 0, size * .14, size * .14),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$score点',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: Colors.white,
            // 深粉描邊，讓白字在淺色切面上也清楚。
            shadows: [
              for (final offset in const [
                Offset(-1.5, 0),
                Offset(1.5, 0),
                Offset(0, -1.5),
                Offset(0, 1.5),
                Offset(-1, -1),
                Offset(1, -1),
                Offset(-1, 1),
                Offset(1, 1),
              ])
                Shadow(color: MagicColors.deepPink, offset: offset),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CollectionLoading extends StatelessWidget {
  const _CollectionLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: MagicCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('ダジャレ図鑑をよみこみ中！', textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

class _CollectionEmpty extends StatelessWidget {
  const _CollectionEmpty({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: CharacterPeek(
            characterHeight: MediaQuery.sizeOf(context).height < 700
                ? 130
                : 220,
            imageKey: const Key('collection_empty_character_asset'),
            child: MagicCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.auto_stories_rounded,
                      size: 64,
                      color: MagicColors.deepPink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'まだダジャレがないよ！\nひとつ作ってみよう！',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 20),
                  PrimaryActionButton(
                    label: 'ダジャレを作る',
                    icon: Icons.edit_rounded,
                    onPressed: onCreate,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionError extends StatelessWidget {
  const _CollectionError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: MagicCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'ダジャレ図鑑をよみこめなかったみたい。\nもういちどためしてみてね！',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 24),
                PrimaryActionButton(
                  label: 'もういちどよみこむ',
                  icon: Icons.refresh_rounded,
                  onPressed: onRetry,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
