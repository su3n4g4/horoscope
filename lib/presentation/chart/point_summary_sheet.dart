/// 選択中の感受点の簡易表示。
///
/// 「必要な情報を必要なときに掘り下げられる」導線のうち、最初の一段。
/// サイン・度数・ハウスと、関連アスペクトだけを出す。
/// 詳細は後続のタスクで別画面にする。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/overlay_providers.dart';
import '../../application/transit_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_point_ref.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../../domain/model/sign_classification.dart';
import '../l10n/astrology_labels.dart';
import 'aspect_detail_sheet.dart';
import 'aspect_list_sheet.dart';
import 'point_labels.dart';
import 'target_date_controls.dart';

class PointSummarySheet extends ConsumerWidget {
  const PointSummarySheet({
    required this.chart,
    required this.selected,
    super.key,
  });

  /// 要約がとる高さの上限（px）。
  ///
  /// 円の領域を残すために固定する。アスペクトが何件あっても超えない。
  static const double maxHeight = 180.0;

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

    final aspects = ref.watch(selectedPointAspectsProvider);
    final crossChart = ref.watch(selectedPointCrossChartAspectsProvider);
    final theme = Theme.of(context);

    // 区分表などからは円で非表示の点も選べる。表示設定は変えずに、
    // 非表示であることだけを示す。
    final visible = selected.chartType == ChartType.natal
        ? ref.watch(visiblePointsProvider)
        : ref.watch(visibleOverlayPointsProvider);
    final hiddenOnWheel = !visible.any((p) => p.id == point.id);

    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: ConstrainedBox(
        // **円の領域を圧迫しない高さで止める。** アスペクトが多い天体を
        // 選ぶと中身が伸びて円が潰れるので、上限を固定して中をスクロール
        // させる。件数の多い点はここで眺めるより一覧で見るほうが読みやすい
        // ので、下の「一覧で見る」へ送る。
        constraints: const BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // 見出しと位置は常に見える。スクロールするのは下の一覧だけ。
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      labelOfChartPoint(point),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  // 件数が多い天体はここで眺めるより一覧のほうが読みやすい。
                  IconButton(
                    tooltip: '${labelOfChartPoint(point)}のアスペクトを一覧で見る',
                    icon: const Icon(Icons.list_alt_outlined),
                    onPressed: () {
                      // 一覧を選択中の点で絞った状態で開く。
                      ref.read(aspectListSelectedOnlyProvider.notifier).state =
                          true;
                      showAspectListSheet(context);
                    },
                  ),
                  IconButton(
                    tooltip: '選択を解除',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      ref.read(selectedChartPointProvider.notifier).state =
                          null;
                    },
                  ),
                ],
              ),
              Text(
                _positionText(chart, point),
                style: theme.textTheme.bodyMedium,
              ),
              Text(
                '${labelOfSignElement(point.sign.element)}'
                '・${labelOfSignModality(point.sign.modality)}'
                '${hiddenOnWheel ? '　円では非表示' : ''}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      // 同じチャートの中のアスペクト。
                      //
                      // トランジットの点を選んだときは出さない。この一覧は
                      // ネイタル内のアスペクトなので、相手が居ないのが当然で、
                      // 「関連アスペクトなし」と書くと誤解を招く。
                      if (selected.chartType == ChartType.natal)
                        _AspectSection(
                          title: '関連アスペクト',
                          emptyTitle: '関連アスペクトなし',
                          aspects: aspects,
                          selected: selected,
                          counterpartChart: chart,
                        ),
                      // **もう一方のチャートとのアスペクトは別の見出しにする。**
                      // 相手がどちらのチャートの点かが混ざると度数を読み違える。
                      if (crossChart.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        _CrossChartSectionTitle(selected: selected),
                        _AspectSection(
                          title: null,
                          emptyTitle: null,
                          aspects: crossChart,
                          selected: selected,
                          counterpartChart:
                              selected.chartType == ChartType.natal
                              ? ref.watch(transitChartProvider).valueOrNull
                              : chart,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _positionText(HoroscopeChart chart, ChartPoint point) {
    final dms = Dms.fromDegrees(point.degreeInSign);
    final house = point.house;
    final retrograde = point is MovingChartPoint && point.isRetrograde
        ? '　逆行'
        : '';
    // ハウス番号はどちらのチャートのカスプで判定したものかを添える（D-22）。
    final houseText = house == null
        ? ''
        : '　${labelOfHouse(house, reference: chart.houseReference, ownChartType: chart.chartType)}';
    return '${labelOfZodiacSign(point.sign)} ${dms.toDegreeMinuteString()}'
        '$houseText$retrograde';
  }
}

/// アスペクトの並び 1 まとまり。
///
/// [counterpartChart] は**相手の点を引くチャート**。クロスチャートでは
/// 相手がトランジット側にいるので、ネイタルから引くと同じ ID の別の点を
/// 掴んでしまう。
class _AspectSection extends StatelessWidget {
  const _AspectSection({
    required this.title,
    required this.emptyTitle,
    required this.aspects,
    required this.selected,
    required this.counterpartChart,
  });

  final String? title;
  final String? emptyTitle;
  final List<Aspect> aspects;
  final ChartPointRef selected;
  final HoroscopeChart? counterpartChart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = aspects.isEmpty ? emptyTitle : title;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (heading != null) Text(heading, style: theme.textTheme.labelMedium),
        // 外側がスクロールするので、ここは素直に積む。
        for (final aspect in aspects)
          Builder(
            builder: (context) {
              final counterpart = aspect.counterpartOf(selected);
              final other = counterpart == null
                  ? null
                  : counterpartChart?.pointById(counterpart.pointId);

              // タップで詳細へ。円から 2 タップで掘り下げられる。
              return InkWell(
                onTap: () => showAspectDetailSheet(context, aspect: aspect),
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
      ],
    );
  }
}

/// クロスチャートの見出し。**どの日時の配置かを必ず書く。**
///
/// 対象日時を書かないと、いつの配置に対するアスペクトなのか分からない。
///
/// 見出しは**相手側のチャート**を指す。ネイタルの天体を選んだなら相手は
/// 重ねているチャート（トランジット / progressed）、その逆ならネイタル。
class _CrossChartSectionTitle extends ConsumerWidget {
  const _CrossChartSectionTitle({required this.selected});

  final ChartPointRef selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final birthData = ref.watch(birthDataProvider);
    final targetUtc = ref.watch(targetDateTimeProvider);

    final when = birthData == null
        ? ''
        : '（${formatTargetDateTime(targetUtc: targetUtc, zoneId: birthData.timeZoneId)} 時点）';
    // 相手はもう一方の環にいる。ネイタルを選んだなら重ねているチャート。
    final overlayType = ref.watch(overlayChartTypeProvider);
    if (overlayType == null) return const SizedBox.shrink();
    final counterpart = labelOfChartType(
      selected.chartType == ChartType.natal ? overlayType : ChartType.natal,
    );

    return Text('$counterpartとのアスペクト$when', style: theme.textTheme.labelMedium);
  }
}
