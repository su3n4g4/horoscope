/// 一覧「区分」タブ。四区分×三区分と二区分（`D-31`、D-32 で一覧へ移した）。
///
/// 集計は**フィルタ前の計算結果**（`signDistributionProvider`）。円で非表示の
/// 天体も数える。記号を押すと天体の詳細を開く。円の表示設定は変えない。
/// 件数を並べるだけで、偏りの意味づけ（解釈）は出さない。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import '../../domain/calculation/chart_analysis.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/horoscope_chart.dart';
import '../../domain/model/sign_classification.dart';
import '../../domain/model/zodiac_sign.dart';
import '../l10n/astrology_labels.dart';
import 'analysis_common.dart';
import 'chart_theme.dart';

class SignDistributionTable extends ConsumerWidget {
  const SignDistributionTable({this.scrollController, this.chart, super.key});

  /// 外側のスクロールと連動させるとき。
  final ScrollController? scrollController;

  /// 集計するチャート。null ならネイタル。トランジット・プログレスでは
  /// そのチャートの天体で数える（ASC・MC が無いチャートは欠けとして出す）。
  final HoroscopeChart? chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = chart;
    final distribution = target == null
        ? ref.watch(signDistributionProvider)
        : SignDistribution.of(target);
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      color: ChartColors.subtext,
    );
    if (distribution == null) return const SizedBox.shrink();

    return ListView(
      controller: scrollController,
      padding: panelHorizontalPadding.copyWith(bottom: 16),
      children: <Widget>[
        PanelHeading('四区分 × 三区分'),
        Text('主要10天体 ＋ ASC・MC（各1点）', style: small),
        if (!distribution.isComplete) _MissingNotice(distribution),
        const SizedBox(height: 8),
        _CrossTable(distribution: distribution, detailChart: target),
        PanelHeading('二区分'),
        for (final polarity in SignPolarity.values)
          _PolarityRow(
            detailChart: target,
            polarity: polarity,
            points: distribution.pointsWithPolarity(polarity),
          ),
      ],
    );
  }
}

class _MissingNotice extends StatelessWidget {
  const _MissingNotice(this.distribution);

  final SignDistribution distribution;

  @override
  Widget build(BuildContext context) {
    final names = <String>[
      ...distribution.missingBodies.map(labelOfBody),
      ...distribution.missingAngles.map(labelOfAngleKind),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        '取得できた点 ${distribution.points.length} / '
        '${SignDistribution.targetCount}　不足: ${names.join('、')}',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }
}

class _CrossTable extends StatelessWidget {
  const _CrossTable({required this.distribution, this.detailChart});

  final SignDistribution distribution;
  final HoroscopeChart? detailChart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final head = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      color: ChartColors.subtext,
    );
    final total = theme.textTheme.bodyMedium?.copyWith(
      color: ChartColors.accent,
      fontWeight: FontWeight.w700,
    );

    return Table(
      columnWidths: const <int, TableColumnWidth>{
        0: FlexColumnWidth(0.8),
        1: FlexColumnWidth(2),
        2: FlexColumnWidth(2),
        3: FlexColumnWidth(2),
        4: FlexColumnWidth(0.8),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: <TableRow>[
        TableRow(
          children: <Widget>[
            const SizedBox.shrink(),
            for (final modality in SignModality.values)
              _Pad(
                Text(
                  labelOfSignModality(modality),
                  style: head,
                  textAlign: TextAlign.center,
                ),
              ),
            _Pad(Text('計', style: head, textAlign: TextAlign.center)),
          ],
        ),
        for (final element in SignElement.values)
          TableRow(
            children: <Widget>[
              _Pad(
                Text(
                  labelOfSignElement(element),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: ChartColors.ofElement(element),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              // 同じ行のセルは行の高さにそろえる（点の数で上下にずれない）。
              for (final modality in SignModality.values)
                TableCell(
                  verticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
                  child: _SignCell(
                    detailChart: detailChart,
                    sign: ZodiacSign.values.firstWhere(
                      (s) => s.element == element && s.modality == modality,
                    ),
                    distribution: distribution,
                  ),
                ),
              _Pad(
                Text(
                  '${distribution.countOfElement(element)}',
                  style: total,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        TableRow(
          children: <Widget>[
            _Pad(Text('計', style: head, textAlign: TextAlign.center)),
            for (final modality in SignModality.values)
              _Pad(
                Text(
                  '${distribution.countOfModality(modality)}',
                  style: total,
                  textAlign: TextAlign.center,
                ),
              ),
            _Pad(
              Text(
                '${distribution.points.length}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Pad extends StatelessWidget {
  const _Pad(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: child);
}

/// サイン 1 つぶんのセル。サイン名と、そこにある点の記号。
class _SignCell extends StatelessWidget {
  const _SignCell({
    required this.sign,
    required this.distribution,
    this.detailChart,
  });

  final HoroscopeChart? detailChart;

  final ZodiacSign sign;
  final SignDistribution distribution;

  @override
  Widget build(BuildContext context) {
    final points = distribution.pointsIn(sign);
    return Container(
      key: ValueKey<String>('sign-cell-${sign.id}'),
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: ChartColors.cell,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: <Widget>[
          Text(
            labelOfZodiacSign(sign),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 12,
              color: ChartColors.subtext,
            ),
            textAlign: TextAlign.center,
          ),
          if (points.isEmpty)
            const SizedBox(
              height: 44,
              child: Center(
                child: Text('–', style: TextStyle(color: ChartColors.subtext)),
              ),
            )
          else
            Wrap(
              alignment: WrapAlignment.center,
              children: <Widget>[
                for (final point in points)
                  PointGlyphButton(
                    point: point,
                    opensDetail: true,
                    detailChart: detailChart,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PolarityRow extends StatelessWidget {
  const _PolarityRow({
    required this.polarity,
    required this.points,
    this.detailChart,
  });

  final HoroscopeChart? detailChart;

  final SignPolarity polarity;
  final List<ChartPoint> points;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ChartColors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 56,
            child: Text(
              '${labelOfSignPolarity(polarity)} ${points.length}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: ChartColors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              children: <Widget>[
                for (final point in points)
                  PointGlyphButton(
                    point: point,
                    opensDetail: true,
                    detailChart: detailChart,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
