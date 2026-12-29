/// チャートのパネル「ハウス詳細」タブ。選択中の点の在室ハウスをたどる。
///
/// 主語を付けて 3 つを区別する（D-29 の役割分担）。
///
/// 1. 「太陽の在室ハウス　第6室」とそのカスプ
/// 2. 「第6室の支配星」と、その支配星自身の在室ハウス（押すと支配星へ移る）
/// 3. 「第6室にいる天体」を黄経順に 1 行ずつ（押すと選択。タブと位置は保つ）
///
/// カスプ・在室はチャートが持つ計算済みの値をそのまま使う。支配方式の
/// 切替は表示状態（保存しない。一覧と共有）で、支配星と在室先だけが変わる。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import '../../application/chart_providers.dart';
import '../../application/overlay_providers.dart';
import '../../domain/calculation/chart_analysis.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../../domain/model/house_cusp.dart';
import '../../domain/model/rulership.dart';
import '../l10n/astrology_labels.dart';
import 'analysis_common.dart';
import 'chart_theme.dart';
import 'point_labels.dart';

/// カスプから黄経順に並べる（室の中での並び）。
List<ChartPoint> occupantsInLongitudeOrder(HouseRulerRow row) =>
    inLongitudeOrderFrom(row.cusp, row.occupants);

/// [points] を [cusp] から黄経順に並べる。
List<ChartPoint> inLongitudeOrderFrom(HouseCusp cusp, List<ChartPoint> points) {
  double offset(ChartPoint point) => (point.longitude - cusp.longitude) % 360.0;
  return <ChartPoint>[...points]
    ..sort((a, b) => offset(a).compareTo(offset(b)));
}

/// 支配方式の切替（伝統式・現代式）。チャートと一覧で同じ状態を使う。
class RulershipSchemeSelector extends ConsumerWidget {
  const RulershipSchemeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(rulershipSchemeProvider);
    return SegmentedButton<RulershipScheme>(
      segments: <ButtonSegment<RulershipScheme>>[
        for (final value in RulershipScheme.values)
          ButtonSegment<RulershipScheme>(
            value: value,
            label: Text(labelOfRulershipScheme(value)),
          ),
      ],
      selected: <RulershipScheme>{scheme},
      showSelectedIcon: false,
      onSelectionChanged: (next) {
        ref.read(rulershipSchemeProvider.notifier).state = next.first;
      },
    );
  }
}

class HouseDetailTab extends ConsumerWidget {
  const HouseDetailTab({this.scrollController, super.key});

  /// 分析シートのスクロール（シートの引き上げと連動する）。
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(selectedPointDetailProvider);
    final rows = ref.watch(houseRulersProvider);
    final overlayType = ref.watch(overlayChartTypeProvider);
    final overlayChart = overlayType == null
        ? null
        : ref.watch(chartOfTypeProvider(overlayType));
    final natal = ref.watch(natalChartProvider).valueOrNull;
    final theme = Theme.of(context);
    final note = theme.textTheme.bodySmall?.copyWith(
      color: ChartColors.subtext,
    );
    final point = detail?.point;
    final house = point?.house;

    Widget message(String text) => ListView(
      controller: scrollController,
      padding: panelHorizontalPadding.copyWith(top: 16, bottom: 16),
      children: <Widget>[Text(text, style: note)],
    );

    if (point == null) return message('円の天体を選ぶと、その天体の在室ハウスをたどれます');
    if (house == null || rows.length < house) {
      return message('${labelOfChartPoint(point)}の在室ハウスはありません');
    }

    final row = rows[house - 1];
    final chart = detail!.chart;
    // 二重円では外側の点もネイタルのカスプで読む（D-22・D-24）。主語にどの
    // チャートの点か、室にどのチャートのハウスかを書く。
    final name = overlayType == null
        ? labelOfChartPoint(point)
        : '${labelOfChartType(chart.chartType)}の${labelOfChartPoint(point)}';
    final room = '第$house室';
    final roomOfPoint = chart.houseReference == chart.chartType
        ? room
        : '${labelOfChartType(chart.houseReference)}の$room';
    final ruler = row.rulerPosition;
    final rulerName = ruler == null
        ? labelOfBody(row.ruler)
        : labelOfChartPoint(ruler);
    // 在室天体は円と同じ表示設定で絞る（一覧の「表示設定に合わせる」と同じ）。
    // 選択中の点だけは、隠していても主語なので残す（「円で非表示」の印つき）。
    final selected = ref.watch(selectedChartPointProvider);
    List<ChartPoint> shown(List<ChartPoint> points, ChartType type) {
      final visible = ref
          .watch(visiblePointsOfTypeProvider(type))
          .map((p) => p.id)
          .toSet();
      return points
          .where((p) => visible.contains(p.id) || selected == p.refIn(type))
          .toList(growable: false);
    }

    final occupants = shown(occupantsInLongitudeOrder(row), ChartType.natal);
    final outerOccupants = overlayChart == null
        ? const <ChartPoint>[]
        : shown(
            inLongitudeOrderFrom(row.cusp, overlayChart.pointsInHouse(house)),
            overlayChart.chartType,
          );
    final body = theme.textTheme.bodyMedium?.copyWith(color: ChartColors.text);

    return ListView(
      controller: scrollController,
      padding: panelHorizontalPadding.copyWith(top: 4, bottom: 16),
      children: <Widget>[
        // 1. 選択中の点の在室ハウス。
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          // 文字拡大・狭い幅ではカスプを次の行へ送る。
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: <Widget>[
              Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(text: '$nameの在室ハウス　'),
                    TextSpan(
                      text: roomOfPoint,
                      style: const TextStyle(
                        color: ChartColors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                style: body?.copyWith(fontSize: 15),
              ),
              Text(
                'カスプ ${labelOfZodiacSign(row.cusp.sign)}'
                ' ${degreeMinuteText(row.cusp.degreeInSign)}',
                style: note,
              ),
            ],
          ),
        ),
        // 2. この室の支配星と、支配星自身の在室ハウス。
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          decoration: BoxDecoration(
            color: ChartColors.cell,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ChartColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(child: Text('$roomの支配星', style: body)),
                  if (ruler != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: PointGlyph(ruler, size: 16),
                    ),
                  Flexible(child: Text(rulerName, style: body)),
                ],
              ),
              const SizedBox(height: 6),
              const RulershipSchemeSelector(),
              Semantics(
                button: ruler != null && row.rulerHouse != null,
                label: row.rulerHouse == null
                    ? '$rulerNameの在室ハウスは未取得'
                    : '$rulerNameの在室ハウス 第${row.rulerHouse}室',
                excludeSemantics: true,
                child: InkWell(
                  key: const ValueKey<String>('house-detail-ruler'),
                  onTap: ruler == null || row.rulerHouse == null
                      ? null
                      : () => openNatalPoint(context, ref, ruler),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: minTapTarget),
                    child: Row(
                      children: <Widget>[
                        Expanded(child: Text('$rulerNameの在室ハウス', style: body)),
                        // 位置が無いときは別方式で補完せず、未取得と書く。
                        Text(
                          row.rulerHouse == null
                              ? '未取得'
                              : '第${row.rulerHouse}室',
                          style: body?.copyWith(
                            color: row.rulerHouse == null
                                ? ChartColors.subtext
                                : ChartColors.accent,
                          ),
                        ),
                        if (row.rulerHouse != null)
                          const Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // 3. この室にいる天体。二重円ではチャートごとに分ける。
        PanelHeading(
          overlayChart == null
              ? '$roomにいる天体（${occupants.length}）'
              : '$roomにいる${labelOfChartType(ChartType.natal)}の天体'
                    '（${occupants.length}）',
        ),
        if (occupants.isEmpty) Text('在室天体なし', style: note),
        if (natal != null)
          for (final occupant in occupants)
            _OccupantRow(point: occupant, chart: natal),
        if (overlayChart != null) ...<Widget>[
          PanelHeading(
            '$roomにいる${labelOfChartType(overlayChart.chartType)}の天体'
            '（${outerOccupants.length}）',
          ),
          if (outerOccupants.isEmpty) Text('在室天体なし', style: note),
          for (final occupant in outerOccupants)
            _OccupantRow(point: occupant, chart: overlayChart),
        ],
      ],
    );
  }
}

class _OccupantRow extends ConsumerWidget {
  const _OccupantRow({required this.point, required this.chart});

  final ChartPoint point;

  /// [point] が載っているチャート（ネイタルか、重ねたチャート）。
  final HoroscopeChart chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = chart.chartType;
    final selected = ref.watch(selectedChartPointProvider) == point.refIn(type);
    ref.watch(visiblePointsOfTypeProvider(type));
    final hidden = isHiddenOnWheel(ref, point, chartType: type);
    final theme = Theme.of(context);
    final name = labelOfChartPoint(point);
    final position =
        '${labelOfZodiacSign(point.sign)} ${degreeMinuteText(point.degreeInSign)}';
    final tag = hidden
        ? '円で非表示'
        : selected
        ? '選択中'
        : null;

    return Semantics(
      button: true,
      selected: selected,
      label: '$name　$position${tag == null ? '' : '　$tag'}',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey<String>('house-occupant-${type.id}-${point.id}'),
        onTap: () => openChartPoint(context, ref, point, chart),
        child: Container(
          constraints: const BoxConstraints(minHeight: minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 6),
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
          child: Row(
            children: <Widget>[
              SizedBox(width: 28, child: PointGlyph(point)),
              Expanded(
                child: Text(
                  name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: ChartColors.text,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: position),
                      if (tag != null)
                        TextSpan(
                          text: '　$tag',
                          style: TextStyle(
                            fontSize: 11,
                            color: selected && !hidden
                                ? ChartColors.accent
                                : ChartColors.subtext,
                          ),
                        ),
                    ],
                  ),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: ChartColors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
