/// アスペクト一覧の Bottom Sheet。カテゴリフィルタ付き。
///
/// **円の線とは別のフィルタを持つ。** 円は読めることを優先してメジャーだけを
/// 既定にしている（D-10）が、一覧は「絞り込んでいない素の状態」から始める。
/// 一覧でカテゴリを切り替えても、後ろの円の線は変わらない。
///
/// 一方 **感受点は既定で円の表示に揃える**（D-20）。「円に表示中の天体だけ」を
/// 切れば、円から外した点のアスペクトも並ぶ。
///
/// 並びは **カテゴリ順、その中でオーブの狭い順**（D-19）。これは表示上の
/// 選択であって占星術的な強さの断定ではない。
///
/// ここで隠すのは表示だけで、計算結果は減らない。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/aspect_category.dart';
import '../../domain/model/horoscope_chart.dart';
import '../l10n/astrology_labels.dart';
import 'aspect_detail_sheet.dart';
import 'point_labels.dart';

Future<void> showAspectListSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const AspectListSheet(),
  );
}

class AspectListSheet extends ConsumerWidget {
  const AspectListSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chart = ref.watch(natalChartProvider).valueOrNull;
    if (chart == null) return const SizedBox.shrink();

    final aspects = ref.watch(listedAspectsProvider);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const _SheetHeader(),
            const _CategoryChips(),
            const _ScopeSwitches(),
            const Divider(height: 1),
            Expanded(
              child: aspects.isEmpty
                  ? const _EmptyBody()
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 16),
                      itemCount: aspects.length,
                      itemBuilder: (context, index) => _AspectRow(
                        chart: chart,
                        aspect: aspects[index],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetHeader extends ConsumerWidget {
  const _SheetHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(listedAspectsProvider).length;
    final total = ref.watch(natalChartProvider).valueOrNull?.aspects.length ?? 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'アスペクト',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          // 全件のうち何件を出しているか。隠しているだけで
          // 計算結果が減っていないことが分かる。
          Text(
            '$count / $total 件',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

/// カテゴリの切替。メジャー／マイナー／ハーモニックの見比べが目的なので、
/// 一段の操作で切り替えられるようにチップで並べる。
class _CategoryChips extends ConsumerWidget {
  const _CategoryChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(aspectListFilterProvider);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          for (final category in AspectCategory.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FilterChip(
                label: Text(labelOfAspectCategory(category)),
                selected: filter.allowsCategory(category),
                onSelected: (enabled) {
                  final next = <AspectCategory>[
                    for (final existing in AspectCategory.values)
                      if (existing == category
                          ? enabled
                          : filter.allowsCategory(existing))
                        existing,
                  ];
                  ref.read(aspectListFilterProvider.notifier).state =
                      filter.withCategories(next);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ScopeSwitches extends ConsumerWidget {
  const _ScopeSwitches();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(aspectListFilterProvider);
    final selected = ref.watch(selectedChartPointProvider);
    final chart = ref.watch(natalChartProvider).valueOrNull;
    final selectedPoint = selected == null || chart == null
        ? null
        : chart.pointById(selected.pointId);

    return Column(
      children: <Widget>[
        if (selectedPoint != null)
          SwitchListTile(
            dense: true,
            title: Text('${labelOfChartPoint(selectedPoint)}に関わるものだけ'),
            value: ref.watch(aspectListSelectedOnlyProvider),
            onChanged: (enabled) {
              ref.read(aspectListSelectedOnlyProvider.notifier).state = enabled;
            },
          ),
        // 円から外した点のアスペクトを一覧から外す。既定は ON（D-20）。
        // 円に出ていない点を一覧で数えてしまうのを避けるため。
        SwitchListTile(
          dense: true,
          title: const Text('円に表示中の天体だけ'),
          value: ref.watch(aspectListVisibleOnlyProvider),
          onChanged: (enabled) {
            ref.read(aspectListVisibleOnlyProvider.notifier).state = enabled;
          },
        ),
        SwitchListTile(
          dense: true,
          title: const Text('感受点どうしのアスペクト'),
          value: filter.includeSensitivePointPairs,
          onChanged: (enabled) {
            ref.read(aspectListFilterProvider.notifier).state =
                filter.withSensitivePointPairs(enabled);
          },
        ),
      ],
    );
  }
}

/// 一覧の 1 行。タップで詳細を開く。
class _AspectRow extends ConsumerWidget {
  const _AspectRow({required this.chart, required this.aspect});

  final HoroscopeChart chart;
  final Aspect aspect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final from = chart.pointById(aspect.from.pointId);
    final to = chart.pointById(aspect.to.pointId);

    return ListTile(
      dense: true,
      title: Text(
        '${from == null ? aspect.from.pointId : labelOfChartPoint(from)}'
        '　${labelOfAspectType(aspect.type)}　'
        '${to == null ? aspect.to.pointId : labelOfChartPoint(to)}',
      ),
      subtitle: Text(
        '${labelOfAspectCategory(aspect.category)}'
        '　オーブ ${Dms.fromDegrees(aspect.orb).toDegreeMinuteString()}'
        '　分離角 ${aspect.actualSeparation.toStringAsFixed(2)}°',
        style: theme.textTheme.bodySmall,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showAspectDetailSheet(context, aspect: aspect),
    );
  }
}

class _EmptyBody extends StatelessWidget {
  const _EmptyBody();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          '条件に合うアスペクトがありません。\nカテゴリを足すと増えます。',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
