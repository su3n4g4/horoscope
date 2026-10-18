/// 一覧画面。天体 / ハウス / アスペクトの 3 タブ。
///
/// **円では読み取れない数値をここで読む。** 円は配置の見通しを優先して
/// 度分までしか出さないので、度分秒・黄経・速度はこちらで出す。
///
/// 円の表示フィルタは掛けない。**一覧は計算した全件を並べる**
/// （`PointDisplayFilter.all()` が「一覧画面の既定」と書いてあるとおり）。
/// 円から外した点もここには出る。
///
/// 対象は**いま見ているチャート**（チャート画面の種別セレクタと同じ状態）。
/// 種別はこの画面でも切り替えられる。2 つの画面で別の種別を見ていると
/// 「どのチャートの数値か」が分からなくなる。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/overlay_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../../domain/model/house_cusp.dart';
import '../chart/aspect_detail_sheet.dart';
import '../chart/point_labels.dart';
import '../l10n/astrology_labels.dart';
import 'house_detail_sheet.dart';
import 'point_detail_sheet.dart';
import 'point_sections.dart';

class ListPage extends ConsumerWidget {
  const ListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chartAsync = ref.watch(selectedChartProvider);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('一覧'),
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(text: '天体'),
              Tab(text: 'ハウス'),
              Tab(text: 'アスペクト'),
            ],
          ),
        ),
        body: Column(
          children: <Widget>[
            const _ChartTypeBar(),
            Expanded(
              child: chartAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _Notice('計算できませんでした。\n$error'),
                data: (chart) => chart == null
                    ? const _Notice('出生情報が未設定です。\n設定タブで入力してください。')
                    : TabBarView(
                        children: <Widget>[
                          _PointsTab(chart: chart),
                          _HousesTab(chart: chart),
                          _AspectsTab(chart: chart),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// どのチャートの一覧かを出し、切り替えられるようにする。
///
/// チャート画面と同じ状態を使う（`selectedChartTypeProvider`）。
class _ChartTypeBar extends ConsumerWidget {
  const _ChartTypeBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedChartTypeProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: SegmentedButton<ChartType>(
        segments: <ButtonSegment<ChartType>>[
          for (final type in ChartType.values)
            ButtonSegment<ChartType>(
              value: type,
              label: Text(labelOfChartType(type)),
            ),
        ],
        selected: <ChartType>{selected},
        showSelectedIcon: false,
        onSelectionChanged: (next) {
          if (next.first == selected) return;
          ref.read(selectedChartTypeProvider.notifier).state = next.first;
          // 選択は種別ごとの参照なので持ち越せない（チャート画面と同じ理由）。
          ref.read(selectedChartPointProvider.notifier).state = null;
        },
      ),
    );
  }
}

/// 天体タブ。主要天体 / 感受点 / 小惑星をセクションで区切る（`D-15`）。
class _PointsTab extends StatelessWidget {
  const _PointsTab({required this.chart});

  final HoroscopeChart chart;

  @override
  Widget build(BuildContext context) {
    final sections = groupIntoSections(chart.points);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        for (final entry in sections.entries)
          if (entry.value.isNotEmpty) ...<Widget>[
            _SectionHeading(entry.key.label),
            for (final point in entry.value)
              _PointRow(chart: chart, point: point),
          ],
      ],
    );
  }
}

/// 天体の 1 行。サイン・度分・ハウス・逆行を出す。
///
/// **逆行は文字で明示する。** 記号だけだと見落とす（Phase 7 の完了条件）。
class _PointRow extends StatelessWidget {
  const _PointRow({required this.chart, required this.point});

  final HoroscopeChart chart;
  final ChartPoint point;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final moving = point is MovingChartPoint ? point as MovingChartPoint : null;
    final retrograde = moving?.isRetrograde ?? false;
    final house = point.house;

    return ListTile(
      dense: true,
      title: Text(labelOfChartPoint(point)),
      subtitle: Text(
        '${labelOfZodiacSign(point.sign)} '
        '${Dms.fromDegrees(point.degreeInSign).toDegreeMinuteString()}'
        '${house == null ? '' : '　${labelOfHouse(house, reference: chart.houseReference, ownChartType: chart.chartType)}'}',
        style: theme.textTheme.bodySmall,
      ),
      trailing: retrograde
          ? Text(
              '逆行',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            )
          : null,
      onTap: () => showPointDetailSheet(context, chart: chart, point: point),
    );
  }
}

/// ハウスタブ。12 のカスプと在室している感受点を並べる。
class _HousesTab extends ConsumerWidget {
  const _HousesTab({required this.chart});

  final HoroscopeChart chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // **番号の基準になっているカスプで並べる。** トランジットと progressed は
    // ネイタルのハウスで読む（`D-22`・`D-24`）ので、自分のカスプではなく
    // ネイタルのカスプが並ぶ。
    final houseChart = ref.watch(houseReferenceChartProvider);
    if (houseChart == null) {
      return const _Notice('ハウスの基準になるチャートがまだありません。');
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (houseChart.chartType != chart.chartType)
          _Caption(
            '${labelOfChartType(houseChart.chartType)}のハウスで読んでいます'
            '（${labelOfChartType(chart.chartType)}自身のハウス分割は使いません）',
          ),
        _Caption('ハウス方式: ${labelOfHouseSystem(houseChart.houseSystem)}'),
        for (final cusp in houseChart.cusps)
          _HouseRow(chart: chart, houseChart: houseChart, cusp: cusp),
      ],
    );
  }
}

class _HouseRow extends StatelessWidget {
  const _HouseRow({
    required this.chart,
    required this.houseChart,
    required this.cusp,
  });

  final HoroscopeChart chart;
  final HoroscopeChart houseChart;
  final HouseCusp cusp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final occupants = chart.pointsInHouse(cusp.house);

    return ListTile(
      dense: true,
      title: Text('第${cusp.house}ハウス'),
      subtitle: Text(
        '${labelOfZodiacSign(cusp.sign)} '
        '${Dms.fromDegrees(cusp.degreeInSign).toDegreeMinuteString()}'
        '${occupants.isEmpty ? '' : '　${occupants.map(labelOfChartPoint).join('・')}'}',
        style: theme.textTheme.bodySmall,
      ),
      trailing: occupants.isEmpty
          ? null
          : Text('${occupants.length}', style: theme.textTheme.labelMedium),
      onTap: () => showHouseDetailSheet(
        context,
        chart: chart,
        houseChart: houseChart,
        cusp: cusp,
      ),
    );
  }
}

/// アスペクトタブ。**計算した全件**をカテゴリ順 → オーブ順で並べる（`D-19`）。
///
/// 円のフィルタもアスペクト一覧シートのフィルタも掛けない。
/// 絞って見るのは円の上の導線の役目で、ここは全件を確かめる場所。
class _AspectsTab extends ConsumerWidget {
  const _AspectsTab({required this.chart});

  final HoroscopeChart chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final natal = ref.watch(natalChartProvider).valueOrNull;
    final sameChart = _sorted(chart.aspects);
    final crossChart = _sorted(chart.crossChartAspects);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        _Caption('${sameChart.length + crossChart.length} 件（計算した全件）'),
        if (sameChart.isNotEmpty) ...<Widget>[
          _SectionHeading('${labelOfChartType(chart.chartType)}の中'),
          for (final aspect in sameChart)
            _AspectRow(aspect: aspect, from: chart, to: chart),
        ],
        if (crossChart.isNotEmpty) ...<Widget>[
          _SectionHeading('ネイタルとの間'),
          for (final aspect in crossChart)
            _AspectRow(aspect: aspect, from: natal, to: chart),
        ],
      ],
    );
  }

  static List<Aspect> _sorted(List<Aspect> aspects) {
    return <Aspect>[...aspects]..sort((a, b) {
      final byCategory = a.category.priority.compareTo(b.category.priority);
      return byCategory != 0 ? byCategory : a.orb.compareTo(b.orb);
    });
  }
}

class _AspectRow extends StatelessWidget {
  const _AspectRow({
    required this.aspect,
    required this.from,
    required this.to,
  });

  final Aspect aspect;
  final HoroscopeChart? from;
  final HoroscopeChart? to;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fromPoint = from?.pointById(aspect.from.pointId);
    final toPoint = to?.pointById(aspect.to.pointId);

    return ListTile(
      dense: true,
      title: Text(
        '${fromPoint == null ? aspect.from.pointId : labelOfChartPoint(fromPoint)}'
        '　${labelOfAspectType(aspect.type)}　'
        '${toPoint == null ? aspect.to.pointId : labelOfChartPoint(toPoint)}',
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

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Text(text, style: theme.textTheme.labelLarge),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}
