/// 選択要約（見出しと補足の 2 段）。分析シートの最上段に置く。
///
/// 記号・天体名・サイン・度分・室・区分・逆行と、解除の操作だけ。
/// **関連アスペクトの一覧はここに出さない。** 分析シートのアスペクトタブに
/// 一本化した（要約が途中で切れてスクロールになるのを避けるため。D-29 の補足）。
/// 二重円では外側の点も選べる。どのチャートの点かを補足に書く。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import '../../application/chart_providers.dart';
import '../../application/overlay_providers.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/sign_classification.dart';
import '../l10n/astrology_labels.dart';
import 'analysis_common.dart';
import 'chart_theme.dart';
import 'point_labels.dart';

class SelectionBar extends ConsumerWidget {
  const SelectionBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(selectedPointDetailProvider);
    final theme = Theme.of(context);
    final point = detail?.point;
    final chart = detail?.chart;

    if (point == null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: minTapTarget),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '円の天体を選択してください',
            style: theme.textTheme.bodySmall?.copyWith(
              color: ChartColors.subtext,
            ),
          ),
        ),
      );
    }

    final visible = ref.watch(visiblePointsOfTypeProvider(chart!.chartType));
    final hiddenOnWheel = !visible.any((p) => p.id == point.id);
    // 二重円ではどちらの環の点かを先頭に書く（同じ名前の点が両方にある）。
    final overlay = ref.watch(overlayChartTypeProvider) != null;
    final retrograde = point is MovingChartPoint && point.isRetrograde;
    final house = point.house;
    final name = labelOfChartPoint(point);
    final position =
        '${labelOfZodiacSign(point.sign)} ${degreeMinuteText(point.degreeInSign)}';
    final notes = <String>[
      if (overlay) labelOfChartType(chart.chartType),
      if (house != null)
        labelOfHouse(
          house,
          reference: chart.houseReference,
          ownChartType: chart.chartType,
        ),
      '${labelOfSignElement(point.sign.element)}'
          '・${labelOfSignModality(point.sign.modality)}',
      if (retrograde) '逆行',
      if (hiddenOnWheel) '円では非表示',
    ].join('　');

    // 見出し（天体名・位置）と補足の 2 段に固定する。文字数で折り返し位置が
    // 変わると段の構成が毎回変わり、読みにくい。
    return Row(
      children: <Widget>[
        SizedBox(
          width: 32,
          child: PointGlyph(point, size: 22, color: ChartColors.accent),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: '$name　',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ChartColors.accent,
                        ),
                      ),
                      TextSpan(text: position),
                    ],
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 15,
                    color: ChartColors.text,
                  ),
                ),
                Text(
                  notes,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: ChartColors.subtext,
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: '選択を解除',
          icon: const Icon(Icons.close, size: 20),
          onPressed: () =>
              ref.read(selectedChartPointProvider.notifier).state = null,
        ),
      ],
    );
  }
}
