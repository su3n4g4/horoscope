/// 選択中の感受点の簡易表示。
///
/// 「必要な情報を必要なときに掘り下げられる」導線のうち、最初の一段。
/// サイン・度数・ハウスと、関連アスペクトだけを出す。
/// 詳細は後続のタスクで別画面にする。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/transit_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_point_ref.dart';
import '../../domain/model/horoscope_chart.dart';
import '../l10n/astrology_labels.dart';
import 'aspect_detail_sheet.dart';
import 'point_labels.dart';

class PointSummarySheet extends ConsumerWidget {
  const PointSummarySheet({
    required this.chart,
    required this.selected,
    super.key,
  });

  final HoroscopeChart chart;
  final ChartPointRef selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // **参照の種別とチャートの種別が一致しないときは何も出さない。**
    // 同じ ID の点が両方のチャートにあるので、黙って引くと
    // 「トランジットの太陽を選んだのにネイタルの度数が出る」ことになる。
    if (selected.chartType != chart.chartType) return const SizedBox.shrink();

    final point = chart.pointById(selected.pointId);
    if (point == null) return const SizedBox.shrink();

    final aspects = ref.watch(selectedPointRelatedAspectsProvider);
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    labelOfChartPoint(point),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: '選択を解除',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    ref.read(selectedChartPointProvider.notifier).state = null;
                  },
                ),
              ],
            ),
            Text(
              _positionText(point),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              aspects.isEmpty ? '関連アスペクトなし' : '関連アスペクト',
              style: theme.textTheme.labelMedium,
            ),
            if (aspects.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 132),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: aspects.length,
                  itemBuilder: (context, index) {
                    final aspect = aspects[index];
                    final counterpart = aspect.counterpartOf(selected);
                    final other = counterpart == null
                        ? null
                        : chart.pointById(counterpart.pointId);

                    // タップで詳細へ。円から 2 タップで掘り下げられる。
                    return InkWell(
                      onTap: () =>
                          showAspectDetailSheet(context, aspect: aspect),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '${other == null ? counterpart?.pointId ?? '?' : labelOfChartPoint(other)}'
                          '　${labelOfAspectType(aspect.type)}'
                          '　${Dms.fromDegrees(aspect.orb).toDegreeMinuteString()}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _positionText(ChartPoint point) {
    final dms = Dms.fromDegrees(point.degreeInSign);
    final house = point.house;
    final retrograde =
        point is MovingChartPoint && point.isRetrograde ? '　逆行' : '';
    return '${labelOfZodiacSign(point.sign)} ${dms.toDegreeMinuteString()}'
        '${house == null ? '' : '　第$houseハウス'}$retrograde';
  }
}
