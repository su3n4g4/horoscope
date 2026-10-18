/// ハウス 1 件の詳細。カスプと在室している感受点。
///
/// **解釈は出さない**（CLAUDE.md）。「第 N ハウスが何を表すか」は書かない。
///
/// [houseChart] は**カスプを持っているチャート**。トランジットと progressed は
/// ネイタルのハウスで読む（`D-22`・`D-24`）ので、カスプはネイタルのもので、
/// 在室している点は [chart] 側のものになる。
library;

import 'package:flutter/material.dart';

import '../../core/angle.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/horoscope_chart.dart';
import '../../domain/model/house_cusp.dart';
import '../chart/point_labels.dart';
import '../l10n/astrology_labels.dart';
import 'point_detail_sheet.dart';
import 'point_sections.dart';

Future<void> showHouseDetailSheet(
  BuildContext context, {
  required HoroscopeChart chart,
  required HoroscopeChart houseChart,
  required HouseCusp cusp,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) =>
        HouseDetailSheet(chart: chart, houseChart: houseChart, cusp: cusp),
  );
}

class HouseDetailSheet extends StatelessWidget {
  const HouseDetailSheet({
    required this.chart,
    required this.houseChart,
    required this.cusp,
    super.key,
  });

  final HoroscopeChart chart;
  final HoroscopeChart houseChart;
  final HouseCusp cusp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = houseChart.cuspOf(cusp.house % houseCount + 1);
    var span = next.longitude - cusp.longitude;
    if (span <= 0) span += 360.0;

    // 在室している点は種別で分けて並べる（天体タブと同じ区切り）。
    final occupants = groupIntoSections(chart.pointsInHouse(cusp.house));

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: <Widget>[
            Text('第${cusp.house}ハウス', style: theme.textTheme.titleMedium),
            Text(
              '${labelOfChartType(houseChart.chartType)}のカスプ'
              '　／　${labelOfHouseSystem(houseChart.houseSystem)}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),

            _Section('カスプ'),
            _Row('サイン', labelOfZodiacSign(cusp.sign)),
            _Row(
              'サイン内度数',
              Dms.fromDegrees(cusp.degreeInSign).toDegreeMinuteSecondString(),
            ),
            _Row('黄経', '${cusp.longitude.toStringAsFixed(6)}°'),
            // ハウスの幅。方式によって大きく偏るので数値で出す。
            _Row('次のカスプまで', '${span.toStringAsFixed(6)}°'),

            const Divider(height: 24),
            _Section(
              chart.chartType == houseChart.chartType
                  ? '在室している感受点'
                  : '在室している${labelOfChartType(chart.chartType)}の感受点',
            ),
            if (chart.pointsInHouse(cusp.house).isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('なし', style: theme.textTheme.bodySmall),
              ),
            for (final entry in occupants.entries)
              if (entry.value.isNotEmpty) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 2),
                  child: Text(
                    entry.key.label,
                    style: theme.textTheme.labelMedium,
                  ),
                ),
                for (final point in entry.value)
                  _OccupantRow(chart: chart, point: point),
              ],
          ],
        ),
      ),
    );
  }
}

class _OccupantRow extends StatelessWidget {
  const _OccupantRow({required this.chart, required this.point});

  final HoroscopeChart chart;
  final ChartPoint point;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final moving = point is MovingChartPoint ? point as MovingChartPoint : null;

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(labelOfChartPoint(point)),
      subtitle: Text(
        '${labelOfZodiacSign(point.sign)} '
        '${Dms.fromDegrees(point.degreeInSign).toDegreeMinuteString()}'
        '${moving?.isRetrograde ?? false ? '　逆行' : ''}',
        style: theme.textTheme.bodySmall,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showPointDetailSheet(context, chart: chart, point: point),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 120,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
