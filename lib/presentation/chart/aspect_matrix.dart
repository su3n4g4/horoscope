/// 分析パネル「アスペクト」タブ。円と同じ表示条件の対角マトリクス。
///
/// - 対角線に天体、下三角にアスペクト記号。上三角は使わない領域として地を描かない
/// - 点と線は `visiblePointsProvider` / `visibleAspectsProvider`（円と同じ）
/// - 端点の照合は `ChartPointRef`（同じ ID の点が別チャートにもあるため）
/// - 交点・関連一覧の行は既存の `showAspectDetailSheet` を開く。選択は変えない
///
/// カテゴリの切替は円の線の条件（`aspectFilterProvider`）を変える。
/// 一覧専用のフィルタ（`aspectListFilterProvider`）と AI 出力範囲には触れない。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/aspect_category.dart';
import '../../domain/model/aspect_type.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_type.dart';
import '../l10n/astrology_labels.dart';
import 'analysis_common.dart';
import 'aspect_detail_sheet.dart';
import 'chart_symbols.dart';
import 'chart_theme.dart';
import 'point_labels.dart';

/// マトリクスの 1 マスの寸法。点が多いときは横にスクロールする。
const double matrixCellSize = 40.0;
const double _matrixGap = 3.0;

/// 同じペアに成立した候補を、主として出す順に並べる。
///
/// 一覧と同じくカテゴリ順 → オーブ順（`D-19`）。重複候補は捨てず、
/// 詳細で全部確認できる。
List<Aspect> _ordered(Iterable<Aspect> aspects) =>
    <Aspect>[...aspects]..sort((a, b) {
      final byCategory = a.category.priority.compareTo(b.category.priority);
      return byCategory != 0 ? byCategory : a.orb.compareTo(b.orb);
    });

class AspectMatrixTab extends ConsumerWidget {
  const AspectMatrixTab({this.scrollController, super.key});

  /// 分析シートのスクロール（シートの引き上げと連動する）。
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final points = ref.watch(visiblePointsProvider);
    final aspects = ref.watch(visibleAspectsProvider);
    final filter = ref.watch(aspectFilterProvider);

    return ListView(
      controller: scrollController,
      padding: panelHorizontalPadding.copyWith(bottom: 16),
      children: <Widget>[
        const SizedBox(height: 8),
        _CategoryChips(),
        const SizedBox(height: 8),
        if (points.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('円に表示中の天体がありません'),
          )
        else
          AspectMatrix(points: points, aspects: aspects),
        const SizedBox(height: 8),
        _Legend(
          types: <AspectType>[
            for (final category in AspectCategory.values)
              if (filter.allowsCategory(category))
                for (final type in AspectType.inCategory(category))
                  if (filter.allowsType(type)) type,
          ],
        ),
        const _RelatedAspects(),
      ],
    );
  }
}

class _CategoryChips extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(aspectFilterProvider);

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: <Widget>[
        for (final category in AspectCategory.values)
          FilterChip(
            label: Text(labelOfAspectCategory(category)),
            selected: filter.allowsCategory(category),
            showCheckmark: true,
            selectedColor: ChartColors.selectedFill,
            side: BorderSide(
              color: filter.allowsCategory(category)
                  ? ChartColors.accent
                  : ChartColors.border,
            ),
            onSelected: (enabled) {
              // 表示設定のシートと同じ更新のしかた（円とパネルに同じ条件）。
              final next = <AspectCategory>[
                for (final existing in AspectCategory.values)
                  if (existing == category
                      ? enabled
                      : filter.allowsCategory(existing))
                    existing,
              ];
              ref.read(aspectFilterProvider.notifier).state = filter
                  .withCategories(next);
            },
          ),
      ],
    );
  }
}

/// 対角マトリクス本体。
class AspectMatrix extends ConsumerWidget {
  const AspectMatrix({required this.points, required this.aspects, super.key});

  final List<ChartPoint> points;
  final List<Aspect> aspects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedChartPointProvider);
    final selectedIndex =
        selected == null || selected.chartType != ChartType.natal
        ? -1
        : points.indexWhere((point) => point.id == selected.pointId);

    // ペアごとの候補。ネイタル内のアスペクトだけを扱う。
    final byPair = <(int, int), List<Aspect>>{};
    final indexOfRef = {
      for (var i = 0; i < points.length; i++)
        points[i].refIn(ChartType.natal): i,
    };
    for (final aspect in aspects) {
      final a = indexOfRef[aspect.from];
      final b = indexOfRef[aspect.to];
      if (a == null || b == null || a == b) continue;
      final key = a > b ? (a, b) : (b, a);
      (byPair[key] ??= <Aspect>[]).add(aspect);
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (var row = 0; row < points.length; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: _matrixGap),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var column = 0; column <= row; column++)
                    Padding(
                      padding: const EdgeInsets.only(right: _matrixGap),
                      child: column == row
                          ? _DiagonalCell(
                              point: points[row],
                              selected: row == selectedIndex,
                            )
                          : _PairCell(
                              rowPoint: points[row],
                              columnPoint: points[column],
                              candidates: _ordered(
                                byPair[(row, column)] ?? const <Aspect>[],
                              ),
                              highlighted:
                                  row == selectedIndex ||
                                  column == selectedIndex,
                            ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DiagonalCell extends ConsumerWidget {
  const _DiagonalCell({required this.point, required this.selected});

  final ChartPoint point;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = labelOfChartPoint(point);
    return Semantics(
      button: true,
      selected: selected,
      label: selected ? '$label（選択中）' : label,
      excludeSemantics: true,
      child: Material(
        color: selected ? ChartColors.accent : ChartColors.border,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: selected
              ? const BorderSide(color: ChartColors.text, width: 2)
              : BorderSide.none,
        ),
        child: InkWell(
          key: ValueKey<String>('matrix-diagonal-${point.id}'),
          borderRadius: BorderRadius.circular(5),
          onTap: () => selectNatalPoint(ref, point),
          child: SizedBox.square(
            dimension: matrixCellSize,
            child: Center(
              child: PointGlyph(
                point,
                size: 16,
                color: selected ? ChartColors.background : ChartColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PairCell extends StatelessWidget {
  const _PairCell({
    required this.rowPoint,
    required this.columnPoint,
    required this.candidates,
    required this.highlighted,
  });

  final ChartPoint rowPoint;
  final ChartPoint columnPoint;

  /// 主として出す順に並んだ候補。空なら不成立。
  final List<Aspect> candidates;

  /// 選択中の天体の行・列。
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(5),
      side: highlighted
          ? const BorderSide(color: ChartColors.accent)
          : BorderSide.none,
    );

    if (candidates.isEmpty) {
      return Material(
        color: ChartColors.cell.withValues(alpha: 0.55),
        shape: shape,
        child: const SizedBox.square(dimension: matrixCellSize),
      );
    }

    final primary = candidates.first;
    final names =
        '${labelOfChartPoint(rowPoint)}と${labelOfChartPoint(columnPoint)}';
    final types = candidates.map((a) => labelOfAspectType(a.type)).join('・');

    return Semantics(
      button: true,
      label: '$names　$types',
      excludeSemantics: true,
      child: Material(
        color: ChartColors.cell,
        shape: shape,
        child: InkWell(
          key: ValueKey<String>('matrix-pair-${rowPoint.id}-${columnPoint.id}'),
          borderRadius: BorderRadius.circular(5),
          onTap: () => showAspectDetailSheet(context, aspect: primary),
          child: SizedBox.square(
            dimension: matrixCellSize,
            child: Stack(
              children: <Widget>[
                Center(
                  child: Text(
                    symbolOfAspectType(primary.type),
                    style: TextStyle(
                      fontFamily: symbolFontFamily,
                      fontSize: 16,
                      color: _aspectColor(primary),
                    ),
                  ),
                ),
                // 同じペアに他の候補もある（120° は Trine でも Trinovile でもある）。
                if (candidates.length > 1)
                  Positioned(
                    right: 3,
                    top: 1,
                    child: Text(
                      '+${candidates.length - 1}',
                      style: const TextStyle(
                        fontSize: 9,
                        color: ChartColors.subtext,
                      ),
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

/// 記号の色。カテゴリで分ける（円の線の色分けと同じ考え方）。
Color _aspectColor(Aspect aspect) => switch (aspect.category) {
  AspectCategory.major => ChartColors.accent,
  AspectCategory.minor => const Color(0xFF77C9CB),
  AspectCategory.harmonic5 ||
  AspectCategory.harmonic7 ||
  AspectCategory.harmonic9 => const Color(0xFFC6AFF3),
};

class _Legend extends StatelessWidget {
  const _Legend({required this.types});

  final List<AspectType> types;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: 12, color: ChartColors.subtext);
    if (types.isEmpty) {
      return Text('表示中のアスペクト種別がありません', style: style);
    }
    return Wrap(
      spacing: 12,
      runSpacing: 2,
      children: <Widget>[
        for (final type in types)
          Text.rich(
            TextSpan(
              children: <InlineSpan>[
                TextSpan(
                  text: symbolOfAspectType(type),
                  style: const TextStyle(fontFamily: symbolFontFamily),
                ),
                TextSpan(text: ' ${labelOfAspectType(type)}'),
              ],
            ),
            style: style,
          ),
      ],
    );
  }
}

/// 選択中の天体の関連アスペクト（円と同じ表示条件）。
class _RelatedAspects extends ConsumerWidget {
  const _RelatedAspects();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedChartPointProvider);
    final theme = Theme.of(context);
    final chart = ref.watch(natalChartProvider).valueOrNull;

    if (selected == null || selected.chartType != ChartType.natal) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          '対角線の天体を選ぶと、その天体のアスペクトを一覧します',
          style: theme.textTheme.bodySmall?.copyWith(
            color: ChartColors.subtext,
          ),
        ),
      );
    }

    final point = chart?.pointById(selected.pointId);
    final related = _sortedByOrb(ref.watch(selectedPointAspectsProvider));
    final name = point == null ? selected.pointId : labelOfChartPoint(point);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PanelHeading('$nameのアスペクト　${related.length}件'),
        if (related.isEmpty)
          Text(
            '表示中の種別・天体では成立していません',
            style: theme.textTheme.bodySmall?.copyWith(
              color: ChartColors.subtext,
            ),
          ),
        for (final aspect in related)
          Builder(
            builder: (context) {
              final counterpart = aspect.counterpartOf(selected);
              final other = counterpart == null
                  ? null
                  : chart?.pointById(counterpart.pointId);
              final otherName = other == null
                  ? counterpart?.pointId ?? '?'
                  : labelOfChartPoint(other);
              return InkWell(
                onTap: () => showAspectDetailSheet(context, aspect: aspect),
                child: Container(
                  constraints: const BoxConstraints(minHeight: minTapTarget),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: ChartColors.border),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 28,
                        child: Text(
                          symbolOfAspectType(aspect.type),
                          style: TextStyle(
                            fontFamily: symbolFontFamily,
                            fontSize: 16,
                            color: _aspectColor(aspect),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '$otherName　${labelOfAspectType(aspect.type)}',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      Text(
                        'オーブ ${degreeMinuteText(aspect.orb)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: ChartColors.subtext,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  static List<Aspect> _sortedByOrb(List<Aspect> aspects) =>
      <Aspect>[...aspects]..sort((a, b) => a.orb.compareTo(b.orb));
}
