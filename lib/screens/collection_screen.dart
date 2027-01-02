import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/character_presentation.dart';
import '../models/dajare_entry.dart';
import '../services/dajare_collection_service.dart';
import '../theme/magic_theme.dart';
import '../widgets/magic_card.dart';
import '../widgets/magic_effects.dart';
import '../widgets/magic_scaffold.dart';
import '../widgets/powder_button.dart';
import '../widgets/primary_action_button.dart';

typedef DajareEntriesLoader = Future<List<DajareEntry>> Function();

enum _CollectionSort {
  newest('新しい順'),
  oldest('古い順'),
  highestScore('点数が高い順'),
  lowestScore('点数が低い順');

  const _CollectionSort(this.label);

  final String label;

  int _compare(DajareEntry a, DajareEntry b) {
    final newestFirst = b.createdAt.compareTo(a.createdAt);
    final byScore = a.score.compareTo(b.score);
    return switch (this) {
      newest => newestFirst,
      oldest => -newestFirst,
      // 同分時，日期較新的在前。
      highestScore => byScore != 0 ? -byScore : newestFirst,
      lowestScore => byScore != 0 ? byScore : newestFirst,
    };
  }

  /// 回傳排序後的新清單；[List.sort] 不保證穩定，所以完全相同時比較原本的位置。
  List<DajareEntry> apply(List<DajareEntry> entries) {
    final indexed = entries.indexed.toList()
      ..sort((a, b) {
        final order = _compare(a.$2, b.$2);
        return order != 0 ? order : a.$1.compareTo(b.$1);
      });
    return [for (final (_, entry) in indexed) entry];
  }
}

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
      child: FutureBuilder<List<DajareEntry>>(
        future: _entries,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const _BelowNotice(child: _CollectionLoading());
          }
          if (snapshot.hasError) {
            return _BelowNotice(child: _CollectionError(onRetry: _retry));
          }

          final entries = snapshot.data ?? const [];
          if (entries.isEmpty) {
            return _BelowNotice(
              child: _CollectionEmpty(
                onCreate: () => Navigator.of(context).pop(),
              ),
            );
          }

          return _CollectionCarousel(entries: entries);
        },
      ),
    );
  }
}

/// 保存件數的說明、[action]，以及填滿剩下高度的 [child]。
///
/// 橫向或放大文字而空間不足時，整個區域可以捲動。
class _BelowNotice extends StatefulWidget {
  const _BelowNotice({required this.child, this.action});

  final Widget? action;
  final Widget child;

  @override
  State<_BelowNotice> createState() => _BelowNoticeState();
}

class _BelowNoticeState extends State<_BelowNotice> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// [child] 裡的內容捲到底後，接著捲動整個區域；Flutter 不會自動接續。
  bool _continueScroll(OverscrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical) {
      final position = _scroll.position;
      _scroll.jumpTo(
        (position.pixels + notification.overscroll).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
    controller: _scroll,
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: MagicColors.milk,
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                'ダジャレ図鑑には、新しいものから100件まで保存されます。',
                key: const Key('collection_retention_notice'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
      ),
      if (widget.action case final action?)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(child: action),
          ),
        ),
      SliverLayoutBuilder(
        builder: (context, constraints) {
          final screen = constraints.viewportMainAxisExtent;
          return SliverToBoxAdapter(
            child: SizedBox(
              height: math.max(
                screen - constraints.precedingScrollExtent,
                // 不超過可見高度，捲到底時才能看到完整的卡片。
                math.min(MediaQuery.textScalerOf(context).scale(280), screen),
              ),
              child: NotificationListener<OverscrollNotification>(
                onNotification: _continueScroll,
                child: widget.child,
              ),
            ),
          );
        },
      ),
    ],
  );
}

/// 左右滑動的收藏卡。不自動輪播，讓孩子照自己的速度讀。
class _CollectionCarousel extends StatefulWidget {
  const _CollectionCarousel({required this.entries});

  final List<DajareEntry> entries;

  @override
  State<_CollectionCarousel> createState() => _CollectionCarouselState();
}

class _CollectionCarouselState extends State<_CollectionCarousel> {
  PageController? _controller;
  double? _width;
  int _index = 0;
  var _sort = _CollectionSort.newest;
  late List<DajareEntry> _entries = _sort.apply(widget.entries);

  /// 進行中的箭頭動畫數；連續點按時以目標張數為準，不受途中經過的卡片影響。
  int _arrowMoves = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final width = MediaQuery.sizeOf(context).width;
    if (width == _width) return;
    _width = width;
    final old = _controller;
    // 兩側露出前後卡片的邊緣；平板與橫向時卡片不會過寬。
    _controller = PageController(
      initialPage: _index,
      viewportFraction: (400 / width).clamp(.3, .8),
    );
    if (old == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old.dispose();
      // 移動途中旋轉時，動畫仍以舊尺寸計算目的地，所以直接對齊。
      if (mounted) _controller!.jumpToPage(_index);
    });
  }

  @override
  void dispose() {
    _controller!.dispose();
    super.dispose();
  }

  void _changeSort(_CollectionSort sort) {
    if (sort == _sort) return;
    setState(() {
      _sort = sort;
      _entries = sort.apply(widget.entries);
      _index = 0;
    });
    // 同時中止進行中的滑動或箭頭動畫。
    _controller!.jumpToPage(0);
  }

  Future<void> _move(int step) async {
    final controller = _controller!;
    final target = _index + step;
    setState(() => _index = target);
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpToPage(target);
      return;
    }
    _arrowMoves++;
    await controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
    _arrowMoves--;
    // 動畫途中被手指停住時，改以實際停留的卡片為準。
    if (mounted && _arrowMoves == 0) {
      setState(() => _index = _controller!.page!.round());
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    final count = _entries.length;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Column(
      children: [
        Expanded(
          child: _BelowNotice(
            action: _SortButton(sort: _sort, onSelected: _changeSort),
            child: PageView.builder(
              key: const Key('collection_carousel'),
              controller: controller,
              itemCount: count,
              onPageChanged: (index) {
                if (_arrowMoves == 0) setState(() => _index = index);
              },
              itemBuilder: (context, index) {
                final card = Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  // 螢幕閱讀器只讀中間的卡片，其他卡片用箭頭或滑動切換。
                  child: ExcludeSemantics(
                    excluding: index != _index,
                    child: _DajareEntryCard(
                      // 換成別筆資料時，卡片內的捲動位置要重新開始。
                      key: ObjectKey(_entries[index]),
                      entry: _entries[index],
                      index: index,
                    ),
                  ),
                );
                if (reduceMotion) return card;
                return AnimatedBuilder(
                  animation: controller,
                  child: RepaintBoundary(child: card),
                  builder: (context, child) {
                    final page = controller.position.haveDimensions
                        ? controller.page!
                        : _index.toDouble();
                    final offset = (index - page).clamp(-1.0, 1.0);
                    return Transform(
                      key: Key('collection_transform_$index'),
                      // 以靠近中間的一側為軸心，兩側的卡片才會留在畫面內。
                      alignment: offset > 0
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .0012)
                        ..rotateY(-offset * .5)
                        ..scaleByDouble(
                          1 - offset.abs() * .12,
                          1 - offset.abs() * .12,
                          1,
                          1,
                        ),
                      child: child,
                    );
                  },
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PowderButton(
                key: const Key('collection_previous'),
                icon: Icons.arrow_back_rounded,
                label: 'まえのダジャレ',
                labelPosition: PowderLabel.hidden,
                color: PowderColor.gold,
                size: 56,
                onPressed: _index > 0 ? () => _move(-1) : null,
              ),
              Flexible(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: const BoxDecoration(
                    color: MagicColors.milk,
                    borderRadius: BorderRadius.all(Radius.circular(20)),
                  ),
                  // 換卡片後，螢幕閱讀器會讀出目前張數。
                  child: Semantics(
                    liveRegion: true,
                    // 維持一行，放大文字時才不會擠掉卡片的高度。
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${_index + 1} / $count',
                        key: const Key('collection_position'),
                        semanticsLabel: '$countまいのうち、${_index + 1}まいめ',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                ),
              ),
              PowderButton(
                key: const Key('collection_next'),
                icon: Icons.arrow_forward_rounded,
                label: 'つぎのダジャレ',
                labelPosition: PowderLabel.hidden,
                color: PowderColor.gold,
                size: 56,
                onPressed: _index < count - 1 ? () => _move(1) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SortButton extends StatefulWidget {
  const _SortButton({required this.sort, required this.onSelected});

  final _CollectionSort sort;
  final ValueChanged<_CollectionSort> onSelected;

  @override
  State<_SortButton> createState() => _SortButtonState();
}

class _SortButtonState extends State<_SortButton> {
  final _menu = GlobalKey<PopupMenuButtonState<_CollectionSort>>();

  @override
  Widget build(BuildContext context) => PopupMenuButton<_CollectionSort>(
    key: _menu,
    // 點擊由裡面的粉餅按鈕處理，才有按下與焦點的樣式；這裡只負責選單。
    enabled: false,
    tooltip: '',
    position: PopupMenuPosition.under,
    color: MagicColors.milk,
    onSelected: widget.onSelected,
    itemBuilder: (context) => [
      for (final option in _CollectionSort.values)
        CheckedPopupMenuItem(
          key: Key('collection_sort_${option.name}'),
          value: option,
          checked: option == widget.sort,
          child: Text(option.label),
        ),
    ],
    child: PowderButton(
      key: const Key('collection_sort'),
      label: '並び替え：${widget.sort.label}',
      icon: Icons.swap_vert_rounded,
      labelPosition: PowderLabel.beside,
      size: 48,
      onPressed: () => _menu.currentState!.showButtonMenu(),
    ),
  );
}

class _DajareEntryCard extends StatefulWidget {
  const _DajareEntryCard({super.key, required this.entry, required this.index});

  final DajareEntry entry;
  final int index;

  @override
  State<_DajareEntryCard> createState() => _DajareEntryCardState();
}

class _DajareEntryCardState extends State<_DajareEntryCard> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final reaction = CharacterPresentation.reactionForLevel(entry.level);
    final textTheme = Theme.of(context).textTheme;
    final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;

    return Center(
      child: ConstrainedBox(
        // 一般文字時卡片同高；放大文字時用滿高度。
        constraints: BoxConstraints(maxHeight: 460 * textScale),
        child: MagicCard(
          key: Key('collection_entry_${widget.index}'),
          frame: switch (reaction) {
            CharacterReaction.legend => MagicCardFrame.gold,
            CharacterReaction.genius => MagicCardFrame.aqua,
            _ => MagicCardFrame.pink,
          },
          padding: EdgeInsets.zero,
          child: LayoutBuilder(
            builder: (context, constraints) => Scrollbar(
              // 內容放不下時顯示捲軸，才知道下面還有文字。
              controller: _scroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 32,
                    minWidth: double.infinity,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _DateTag(
                        key: Key('collection_entry_date_${widget.index}'),
                        date: entry.createdAt,
                      ),
                      const SizedBox(height: 12),
                      if (reaction == CharacterReaction.legend)
                        ExcludeSemantics(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < 3; i++)
                                const Icon(
                                  Icons.star_rounded,
                                  size: 32,
                                  color: MagicColors.gemEdge,
                                ),
                            ],
                          ),
                        ),
                      _ScoreGem(
                        score: entry.score,
                        size: (132 * textScale).clamp(
                          0,
                          constraints.maxWidth - 32,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        entry.submittedText,
                        textAlign: TextAlign.center,
                        style: textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        CharacterPresentation.reactionLabel(reaction),
                        textAlign: TextAlign.center,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: MagicColors.deepPink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        entry.comment,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 日曆標籤：以手機當地的日期顯示完整年月日。
class _DateTag extends StatelessWidget {
  const _DateTag({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final local = date.toLocal();
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: MagicColors.softPink,
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            // 沒有 semanticLabel 的圖示不會被朗讀。
            const Icon(
              Icons.calendar_month_rounded,
              size: 20,
              color: MagicColors.deepPink,
            ),
            Flexible(
              child: Text(
                '${local.year}年${local.month}月${local.day}日',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 愛心寶石與分數。
///
/// 分數放在深粉色膠囊上，對比不受寶石切面影響；放大文字時膠囊可以比愛心寬。
class _ScoreGem extends StatelessWidget {
  const _ScoreGem({required this.score, required this.size});

  final int score;
  final double size;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      HeartGem(size: size),
      Padding(
        // 愛心的視覺中心比方形中心高。
        padding: EdgeInsets.only(bottom: size * .14),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: DecoratedBox(
            key: const Key('collection_score'),
            decoration: const ShapeDecoration(
              color: MagicColors.deepPink,
              // 圓角固定，放大時才不會切到數字。
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(18)),
                side: BorderSide(color: MagicColors.gemRim, width: 2),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Text(
                '$score点',
                style: Theme.of(
                  context,
                ).textTheme.headlineMedium?.copyWith(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _CollectionLoading extends StatelessWidget {
  const _CollectionLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SingleChildScrollView(
        physics: ClampingScrollPhysics(),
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
        physics: const ClampingScrollPhysics(),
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
        physics: const ClampingScrollPhysics(),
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
