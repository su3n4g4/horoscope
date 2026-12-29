/// アスペクトの対角マトリクスと、カテゴリ切替・記号の色。
///
/// - 対角線に天体、下三角にアスペクト記号。上三角は使わない領域として地を描かない
/// - 端点の照合は `ChartPointRef`（同じ ID の点が別チャートにもあるため）
/// - 交点は既存の `showAspectDetailSheet` を開く
///
/// マトリクスは一覧（全件）で使う（D-29 の役割分担）。どの点・アスペクトを
/// 並べるか、対角線を押したら何をするかは呼び出し側が決める。
library;

import 'package:flutter/material.dart';

import '../../domain/model/aspect.dart';
import '../../domain/model/aspect_category.dart';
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

/// 記号の色。カテゴリで分ける（円の線の色分けと同じ考え方）。
Color aspectSymbolColor(Aspect aspect) => switch (aspect.category) {
  AspectCategory.major => ChartColors.accent,
  AspectCategory.minor => const Color(0xFF77C9CB),
  AspectCategory.harmonic5 ||
  AspectCategory.harmonic7 ||
  AspectCategory.harmonic9 => const Color(0xFFC6AFF3),
};

/// カテゴリの切替（メジャー・マイナー・5・7・9 ハーモニック）。
///
/// どの状態を変えるかは呼び出し側が決める（チャートは円の条件、一覧は一覧だけ）。
class AspectCategoryChips extends StatelessWidget {
  const AspectCategoryChips({
    required this.isSelected,
    required this.onChanged,
    super.key,
  });

  final bool Function(AspectCategory category) isSelected;
  final void Function(AspectCategory category, bool enabled) onChanged;

  @override
  Widget build(BuildContext context) {
    // 横スクロールの 1 行にまとめ、下の行（関連・全件）に縦の幅を残す。
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (final category in AspectCategory.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                label: Text(labelOfAspectCategory(category)),
                selected: isSelected(category),
                showCheckmark: true,
                selectedColor: ChartColors.selectedFill,
                side: BorderSide(
                  color: isSelected(category)
                      ? ChartColors.accent
                      : ChartColors.border,
                ),
                onSelected: (enabled) => onChanged(category, enabled),
              ),
            ),
        ],
      ),
    );
  }
}

/// 対角マトリクス本体。
class AspectMatrix extends StatelessWidget {
  const AspectMatrix({
    required this.points,
    required this.aspects,
    required this.chartType,
    required this.onPointTap,
    super.key,
  });

  final List<ChartPoint> points;
  final List<Aspect> aspects;

  /// [points] が載っているチャート。端点の照合に使う。
  final ChartType chartType;

  /// 対角線（天体）を押したとき。
  final ValueChanged<ChartPoint> onPointTap;

  @override
  Widget build(BuildContext context) {
    // ペアごとの候補。同じチャートの中のアスペクトだけを扱う。
    final byPair = <(int, int), List<Aspect>>{};
    final indexOfRef = {
      for (var i = 0; i < points.length; i++) points[i].refIn(chartType): i,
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
                              onTap: () => onPointTap(points[row]),
                            )
                          : _PairCell(
                              rowPoint: points[row],
                              columnPoint: points[column],
                              candidates: _ordered(
                                byPair[(row, column)] ?? const <Aspect>[],
                              ),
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

/// 二重円のマトリクス。行にネイタル、列に重ねたチャートの点を並べる。
///
/// 別のチャートどうしなので三角ではなく全マスを使う（同じ名前の点どうしも
/// ペアになる。例: ネイタルの太陽とトランジットの太陽）。
class CrossAspectMatrix extends StatelessWidget {
  const CrossAspectMatrix({
    required this.rowPoints,
    required this.rowChartType,
    required this.columnPoints,
    required this.columnChartType,
    required this.aspects,
    required this.onRowPointTap,
    required this.onColumnPointTap,
    super.key,
  });

  final List<ChartPoint> rowPoints;
  final ChartType rowChartType;
  final List<ChartPoint> columnPoints;
  final ChartType columnChartType;

  /// 2 つのチャートの間のアスペクト。向きはどちらでもよい。
  final List<Aspect> aspects;

  final ValueChanged<ChartPoint> onRowPointTap;
  final ValueChanged<ChartPoint> onColumnPointTap;

  @override
  Widget build(BuildContext context) {
    final rowIndex = {
      for (var i = 0; i < rowPoints.length; i++)
        rowPoints[i].refIn(rowChartType): i,
    };
    final columnIndex = {
      for (var i = 0; i < columnPoints.length; i++)
        columnPoints[i].refIn(columnChartType): i,
    };
    final byPair = <(int, int), List<Aspect>>{};
    for (final aspect in aspects) {
      final r = rowIndex[aspect.from] ?? rowIndex[aspect.to];
      final c = columnIndex[aspect.to] ?? columnIndex[aspect.from];
      if (r == null || c == null) continue;
      (byPair[(r, c)] ??= <Aspect>[]).add(aspect);
    }

    Widget gap(Widget child) => Padding(
      padding: const EdgeInsets.only(right: _matrixGap),
      child: child,
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // 見出し行（重ねたチャートの点）。
          Padding(
            padding: const EdgeInsets.only(bottom: _matrixGap),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                gap(const SizedBox.square(dimension: matrixCellSize)),
                for (final point in columnPoints)
                  gap(
                    _DiagonalCell(
                      point: point,
                      keyPrefix: 'matrix-column',
                      outlined: true,
                      onTap: () => onColumnPointTap(point),
                    ),
                  ),
              ],
            ),
          ),
          for (var row = 0; row < rowPoints.length; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: _matrixGap),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  gap(
                    _DiagonalCell(
                      point: rowPoints[row],
                      keyPrefix: 'matrix-row',
                      onTap: () => onRowPointTap(rowPoints[row]),
                    ),
                  ),
                  for (var column = 0; column < columnPoints.length; column++)
                    gap(
                      _PairCell(
                        rowPoint: rowPoints[row],
                        columnPoint: columnPoints[column],
                        candidates: _ordered(
                          byPair[(row, column)] ?? const <Aspect>[],
                        ),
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

class _DiagonalCell extends StatelessWidget {
  const _DiagonalCell({
    required this.point,
    required this.onTap,
    this.keyPrefix = 'matrix-diagonal',
    this.outlined = false,
  });

  final ChartPoint point;
  final VoidCallback onTap;
  final String keyPrefix;

  /// 重ねたチャートの点は枠だけにして、ネイタルの点と見分ける。
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: labelOfChartPoint(point),
      excludeSemantics: true,
      child: Material(
        color: outlined ? Colors.transparent : ChartColors.border,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: outlined
              ? const BorderSide(color: ChartColors.border)
              : BorderSide.none,
        ),
        child: InkWell(
          key: ValueKey<String>('$keyPrefix-${point.id}'),
          borderRadius: BorderRadius.circular(5),
          onTap: onTap,
          child: SizedBox.square(
            dimension: matrixCellSize,
            child: Center(
              child: PointGlyph(point, size: 16, color: ChartColors.text),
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
  });

  final ChartPoint rowPoint;
  final ChartPoint columnPoint;

  /// 主として出す順に並んだ候補。空なら不成立。
  final List<Aspect> candidates;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(5),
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
                      color: aspectSymbolColor(primary),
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
