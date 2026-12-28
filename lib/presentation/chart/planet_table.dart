/// 分析パネル「天体」タブ。円に表示中の点の位置を表で並べる。
///
/// 行は `visiblePointsProvider`（円と同じ表示条件）。表示条件を変えても
/// 計算結果は減らない。行を押すと円と同じ選択状態を更新する。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/sign_classification.dart';
import '../l10n/astrology_labels.dart';
import 'analysis_common.dart';
import 'chart_symbols.dart';
import 'chart_theme.dart';
import 'point_labels.dart';

class PlanetTable extends ConsumerWidget {
  const PlanetTable({this.scrollController, super.key});

  /// 分析シートのスクロール（シートの引き上げと連動する）。
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final points = ref.watch(visiblePointsProvider);
    final theme = Theme.of(context);
    final headStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      color: ChartColors.subtext,
    );

    if (points.isEmpty) {
      return ListView(
        controller: scrollController,
        padding: const EdgeInsets.all(24),
        children: const <Widget>[Text('円に表示中の天体がありません')],
      );
    }

    return ListView(
      controller: scrollController,
      padding: panelHorizontalPadding.copyWith(bottom: 16),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: _cells(
            Text('天体', style: headStyle),
            Text('サイン', style: headStyle),
            Text('度数', style: headStyle, textAlign: TextAlign.end),
            Text('在室', style: headStyle, textAlign: TextAlign.end),
          ),
        ),
        for (final point in points) _PlanetRow(point: point),
      ],
    );
  }
}

Widget _cells(Widget name, Widget sign, Widget degree, Widget house) {
  return Row(
    children: <Widget>[
      Expanded(flex: 5, child: name),
      Expanded(flex: 3, child: sign),
      Expanded(flex: 3, child: degree),
      Expanded(flex: 2, child: house),
    ],
  );
}

class _PlanetRow extends ConsumerWidget {
  const _PlanetRow({required this.point});

  final ChartPoint point;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final point = this.point;
    final selected = isNatalPointSelected(ref, point);
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 14,
      color: ChartColors.text,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final retrograde = point is MovingChartPoint && point.isRetrograde;
    final name = labelOfChartPoint(point);
    final house = point.house;

    return Semantics(
      button: true,
      selected: selected,
      label:
          '$name　${labelOfZodiacSign(point.sign)}'
          ' ${degreeMinuteText(point.degreeInSign)}'
          '${house == null ? '' : '　第$house室'}'
          '${retrograde ? '　逆行' : ''}'
          '${selected ? '（選択中）' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => selectNatalPoint(ref, point),
        child: Container(
          constraints: const BoxConstraints(minHeight: minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? ChartColors.selectedFill : null,
            border: Border(
              left: BorderSide(
                color: selected ? ChartColors.accent : Colors.transparent,
                width: 3,
              ),
              bottom: const BorderSide(color: ChartColors.border),
            ),
          ),
          child: _cells(
            Row(
              children: <Widget>[
                SizedBox(width: 28, child: PointGlyph(point)),
                Flexible(
                  child: Text(
                    retrograde ? '$name $retrogradeSymbol' : name,
                    style: style,
                  ),
                ),
              ],
            ),
            Text(
              labelOfZodiacSign(point.sign),
              style: style?.copyWith(
                color: ChartColors.ofElement(point.sign.element),
              ),
            ),
            Text(
              degreeMinuteText(point.degreeInSign),
              style: style,
              textAlign: TextAlign.end,
            ),
            Text(
              house == null ? '–' : '$house室',
              style: style,
              textAlign: TextAlign.end,
            ),
          ),
        ),
      ),
    );
  }
}
