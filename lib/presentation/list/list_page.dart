/// 一覧画面。天体 / アスペクト / ハウス / 区分の 4 タブ（D-29 の役割分担、D-32）。
///
/// **全件を比較する場所。** チャートのパネルは選択中の 1 点を掘り下げ、
/// ここは全点・全ペア・全 12 室を並べる。行からは個別の詳細を開き、閉じると
/// 同じ位置に戻る。一覧の中の絞り込みは円・AI 出力範囲に反映しない。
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

import '../../application/analysis_panel_providers.dart';
import '../../application/chart_providers.dart';
import '../../application/overlay_providers.dart';
import '../../core/angle.dart';
import '../../domain/calculation/chart_analysis.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/aspect_category.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_point_ref.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../../domain/model/house_cusp.dart';
import '../../domain/settings/aspect_filter.dart';
import '../chart/analysis_common.dart';
import '../chart/aspect_detail_sheet.dart';
import '../chart/aspect_matrix.dart';
import '../chart/display_filter_sheet.dart';
import '../chart/chart_theme.dart';
import '../chart/house_detail_tab.dart';
import '../chart/point_labels.dart';
import '../chart/sign_distribution_table.dart';
import '../l10n/astrology_labels.dart';
import 'point_detail_sheet.dart';
import 'point_sections.dart';

class ListPage extends ConsumerWidget {
  const ListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chartAsync = ref.watch(selectedChartProvider);

    // チャートと同じ配色（マトリクス・区分表を同じ見た目で出す）。
    return Theme(
      data: chartThemeOf(Theme.of(context)),
      child: DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('一覧'),
            bottom: const TabBar(
              tabs: <Widget>[
                Tab(text: '天体'),
                Tab(text: 'アスペクト'),
                Tab(text: 'ハウス'),
                Tab(text: '区分'),
              ],
            ),
          ),
          body: Column(
            children: <Widget>[
              const _ChartTypeBar(),
              Expanded(
                child: chartAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => _Notice('計算できませんでした。\n$error'),
                  data: (chart) => chart == null
                      ? const _Notice('出生情報が未設定です。\n設定タブで入力してください。')
                      : TabBarView(
                          children: <Widget>[
                            _PointsTab(chart: chart),
                            _AspectsTab(chart: chart),
                            _HousesTab(chart: chart),
                            _SignsTab(chart: chart),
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
///
/// **円で非表示の点も並べる。** 行で度分秒・黄経・速度・逆行を比べる（L-02）。
class _PointsTab extends ConsumerWidget {
  const _PointsTab({required this.chart});

  final HoroscopeChart chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final follow = ref.watch(listFollowDisplayProvider);
    final points = follow
        ? ref.watch(pointDisplayFilterProvider).apply(chart.points)
        : chart.points.toList(growable: false);
    final sections = groupIntoSections(points);

    return ListView(
      key: const PageStorageKey<String>('list-points'),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        const _FollowDisplaySwitch(),
        _Caption(
          follow
              ? '表示設定の ${points.length} 件（計算した全件は ${chart.points.length} 件）'
              : '全計算点 ${chart.points.length} 件（円で非表示の点を含む）',
        ),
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

/// 天体の 1 行。左に天体・サイン・度分秒・ハウス、右揃えで黄経と速度。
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
    final small = theme.textTheme.bodySmall?.copyWith(
      color: ChartColors.subtext,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final numbers = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    return InkWell(
      onTap: () => showPointDetailSheet(context, chart: chart, point: point),
      child: Container(
        constraints: const BoxConstraints(minHeight: minTapTarget),
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: ChartColors.border)),
        ),
        child: Row(
          children: <Widget>[
            SizedBox(width: 28, child: PointGlyph(point)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(labelOfChartPoint(point)),
                  Text(
                    '${labelOfZodiacSign(point.sign)} '
                    '${Dms.fromDegrees(point.degreeInSign).toDegreeMinuteSecondString()}'
                    '${house == null ? '' : '　${labelOfHouse(house, reference: chart.houseReference, ownChartType: chart.chartType)}'}',
                    style: small,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text('${point.longitude.toStringAsFixed(4)}°', style: numbers),
                if (moving != null)
                  Text(
                    '${moving.longitudeSpeedPerDay.toStringAsFixed(4)}°/日',
                    style: small,
                  ),
              ],
            ),
            SizedBox(
              width: 40,
              child: retrograde
                  ? Text(
                      '逆行',
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// アスペクトタブ。カテゴリ順 → オーブ順で並べる（`D-19`）。
///
/// 既定は表示設定（円と同じ種別・感受点の絞り込み）に合わせる。「全件」に
/// すると計算した全件から、一覧だけのカテゴリと感受点どうしのペアの絞り込みを
/// 使う。感受点どうしは初期は隠す（主要天体のペアが埋もれるため）。
/// 行とマトリクスを切り替えられる（L-03・L-04）。ネイタルは対角マトリクス、
/// 二重円の種別はネイタル × その種別の表（チャートの間のアスペクトだけ）。
class _AspectsTab extends ConsumerWidget {
  const _AspectsTab({required this.chart});

  final HoroscopeChart chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final natal = ref.watch(natalChartProvider).valueOrNull;
    final categories = ref.watch(listAspectCategoriesProvider);
    final isNatal = chart.chartType == ChartType.natal;
    final matrix =
        (isNatal || natal != null) && ref.watch(listAspectMatrixProvider);
    final includeSensitive = ref.watch(listIncludeSensitivePairsProvider);
    final follow = ref.watch(listFollowDisplayProvider);
    final pointFilter = ref.watch(pointDisplayFilterProvider);
    final displayAspects = ref.watch(aspectFilterProvider);
    // 表示設定に合わせるときは円と同じ条件（種別と、両端が表示中の点）。
    final shownIds = <ChartType, Set<String>>{
      for (final c in <HoroscopeChart?>[natal, chart])
        if (c != null)
          c.chartType: pointFilter.apply(c.points).map((p) => p.id).toSet(),
    };
    bool shownPoint(ChartPointRef end) =>
        shownIds[end.chartType]?.contains(end.pointId) ?? false;
    bool allowed(Aspect aspect) => follow
        ? displayAspects.allows(aspect) &&
              shownPoint(aspect.from) &&
              shownPoint(aspect.to)
        : categories.contains(aspect.category) &&
              (includeSensitive || !isSensitivePointPair(aspect));
    List<ChartPoint> pointsOf(HoroscopeChart c) =>
        follow ? pointFilter.apply(c.points) : c.points.toList(growable: false);
    final sameChart = _sorted(chart.aspects.where(allowed));
    final crossChart = _sorted(chart.crossChartAspects.where(allowed));
    final total = chart.aspects.length + chart.crossChartAspects.length;
    final shown = sameChart.length + crossChart.length;

    return ListView(
      key: const PageStorageKey<String>('list-aspects'),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        const _FollowDisplaySwitch(),
        // 一覧だけの絞り込みは全件のときに使う（表示設定に合わせるときは
        // 表示設定のシートで変える）。
        if (!follow) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: AspectCategoryChips(
              isSelected: categories.contains,
              onChanged: (category, enabled) {
                ref.read(listAspectCategoriesProvider.notifier).state = {
                  for (final existing in AspectCategory.values)
                    if (existing == category
                        ? enabled
                        : categories.contains(existing))
                      existing,
                };
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('感受点どうしも出す'),
                tooltip: 'ノード・ASC・パート・オブ・フォーチュンなど、主要 10 天体を含まないペア',
                selected: includeSensitive,
                selectedColor: ChartColors.selectedFill,
                onSelected: (enabled) =>
                    ref.read(listIncludeSensitivePairsProvider.notifier).state =
                        enabled,
              ),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: _Caption(
                  shown == total
                      ? '$total 件（計算した全件）'
                      : follow
                      ? '表示設定の $shown 件（計算した全件は $total 件）'
                      : '$shown 件を表示（計算した全件は $total 件）',
                ),
              ),
              if (isNatal || natal != null)
                SegmentedButton<bool>(
                  segments: const <ButtonSegment<bool>>[
                    ButtonSegment<bool>(value: false, label: Text('行')),
                    ButtonSegment<bool>(value: true, label: Text('マトリクス')),
                  ],
                  selected: <bool>{matrix},
                  showSelectedIcon: false,
                  onSelectionChanged: (next) =>
                      ref.read(listAspectMatrixProvider.notifier).state =
                          next.first,
                ),
            ],
          ),
        ),
        if (matrix && !isNatal) ...<Widget>[
          _Caption(
            '行は${labelOfChartType(ChartType.natal)}、'
            '列は${labelOfChartType(chart.chartType)}。'
            '${labelOfChartType(chart.chartType)}の中のアスペクトは行で見られます',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
            child: CrossAspectMatrix(
              rowPoints: pointsOf(natal!),
              rowChartType: ChartType.natal,
              columnPoints: pointsOf(chart),
              columnChartType: chart.chartType,
              aspects: crossChart,
              onRowPointTap: (point) =>
                  showPointDetailSheet(context, chart: natal, point: point),
              onColumnPointTap: (point) =>
                  showPointDetailSheet(context, chart: chart, point: point),
            ),
          ),
        ] else if (matrix)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: AspectMatrix(
              points: pointsOf(chart),
              aspects: sameChart,
              chartType: chart.chartType,
              onPointTap: (point) =>
                  showPointDetailSheet(context, chart: chart, point: point),
            ),
          )
        else ...<Widget>[
          if (shown == 0) const _Caption('該当するペアはありません'),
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
      ],
    );
  }

  static List<Aspect> _sorted(Iterable<Aspect> aspects) {
    return <Aspect>[...aspects]..sort((a, b) {
      final byCategory = a.category.priority.compareTo(b.category.priority);
      return byCategory != 0 ? byCategory : a.orb.compareTo(b.orb);
    });
  }
}

/// ハウスタブ。12 のカスプと在室している感受点を並べる。
///
/// ネイタルは 12 室を折りたたみで並べ、見出しに「支配星名 → 在室先」と
/// 在室数を出す（L-05・L-06）。二重円の種別は従来どおり詳細シートを開く（U-04）。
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

    // 12 室はネイタルの支配星表で並べる。二重円の種別では、その種別の
    // 天体もネイタルの室へ入れて並べる（D-22・D-24）。
    final rows = ref.watch(houseRulersProvider);
    final overlay = chart.chartType == ChartType.natal ? null : chart;
    return ListView(
      key: PageStorageKey<String>('list-houses-${chart.chartType.id}'),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (overlay != null && houseChart.chartType != overlay.chartType)
          _Caption(
            '${labelOfChartType(houseChart.chartType)}のハウスで読んでいます'
            '（${labelOfChartType(overlay.chartType)}自身のハウス分割は使いません）',
          ),
        // 在室天体も天体・アスペクトのタブと同じく表示設定に合わせる。
        const _FollowDisplaySwitch(),
        _Caption('ハウス方式: ${labelOfHouseSystem(houseChart.houseSystem)}'),
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: RulershipSchemeSelector(),
          ),
        ),
        for (final row in rows)
          _NatalHouseTile(chart: houseChart, row: row, overlay: overlay),
      ],
    );
  }
}

/// 1 室（カスプと支配星はネイタル）。見出しで開閉し、別の室を開いたら前の室を閉じる。
class _NatalHouseTile extends ConsumerWidget {
  const _NatalHouseTile({required this.chart, required this.row, this.overlay});

  final HoroscopeChart chart;
  final HouseRulerRow row;

  /// 重ねたチャート（トランジット・プログレス）。その天体も室に並べる。
  final HoroscopeChart? overlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final house = row.cusp.house;
    final open = ref.watch(listExpandedHouseProvider) == house;
    final ruler = row.rulerPosition;
    final rulerName = ruler == null
        ? labelOfBody(row.ruler)
        : labelOfChartPoint(ruler);
    final destination = row.rulerHouse == null ? '未取得' : '${row.rulerHouse}室';
    final small = theme.textTheme.bodySmall?.copyWith(
      color: ChartColors.subtext,
    );
    // 在室天体は表示設定に合わせる（「全件」なら計算した全件）。支配星は
    // 室の性質なので絞らない。
    final follow = ref.watch(listFollowDisplayProvider);
    final pointFilter = ref.watch(pointDisplayFilterProvider);
    List<ChartPoint> shown(List<ChartPoint> points) => inLongitudeOrderFrom(
      row.cusp,
      follow ? pointFilter.apply(points) : points,
    );
    final occupants = shown(row.occupants);
    final outerOccupants = overlay == null
        ? const <ChartPoint>[]
        : shown(overlay!.pointsInHouse(house));
    final overlayCount = outerOccupants.length;
    final occupancy = overlay == null
        ? '在室 ${occupants.length}'
        : '在室 ${labelOfChartType(ChartType.natal)} ${occupants.length}'
              '・${labelOfChartType(overlay!.chartType)} $overlayCount';

    void toggle() {
      ref.read(listExpandedHouseProvider.notifier).state = open ? null : house;
      if (!open) {
        // 開いた室の見出しを上に寄せる（前の室が閉じて位置がずれるため）。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 200),
          );
        });
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: open,
          label:
              '第$houseハウス　支配星 $rulerName → $destination'
              '　$occupancy',
          excludeSemantics: true,
          child: InkWell(
            key: ValueKey<String>('list-house-$house'),
            onTap: toggle,
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              decoration: BoxDecoration(
                color: open ? ChartColors.selectedFill : null,
                border: const Border(
                  bottom: BorderSide(color: ChartColors.border),
                ),
              ),
              child: Row(
                children: <Widget>[
                  SizedBox(width: 96, child: Text('第$houseハウス')),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${labelOfZodiacSign(row.cusp.sign)} '
                          '${degreeMinuteText(row.cusp.degreeInSign)}',
                        ),
                        Text('支配星 $rulerName → $destination', style: small),
                        if (overlay != null) Text(occupancy, style: small),
                      ],
                    ),
                  ),
                  if (overlay == null) Text(occupancy, style: small),
                  Icon(open ? Icons.expand_less : Icons.expand_more),
                ],
              ),
            ),
          ),
        ),
        if (open)
          _NatalHouseBody(
            chart: chart,
            row: row,
            overlay: overlay,
            occupants: occupants,
            outerOccupants: outerOccupants,
          ),
      ],
    );
  }
}

/// 開いた室の中身。精密なカスプ、支配星と在室先の 1 行、在室天体（黄経順）。
class _NatalHouseBody extends StatelessWidget {
  const _NatalHouseBody({
    required this.chart,
    required this.row,
    required this.occupants,
    required this.outerOccupants,
    this.overlay,
  });

  final HoroscopeChart chart;
  final HouseRulerRow row;
  final HoroscopeChart? overlay;

  /// 並べる在室天体（黄経順、表示設定に合わせて絞ったもの）。
  final List<ChartPoint> occupants;
  final List<ChartPoint> outerOccupants;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cusp = row.cusp;
    final next = chart.cuspOf(cusp.house % houseCount + 1);
    var span = next.longitude - cusp.longitude;
    if (span <= 0) span += 360.0;
    final ruler = row.rulerPosition;
    final outer = overlay;

    Widget occupantRow(ChartPoint point, HoroscopeChart owner, String key) =>
        _OpenRow(
          key: ValueKey<String>(key),
          leading: PointGlyph(point),
          title: labelOfChartPoint(point),
          trailing:
              '${labelOfZodiacSign(point.sign)} '
              '${degreeMinuteText(point.degreeInSign)}'
              '${point is MovingChartPoint && point.isRetrograde ? '　逆行' : ''}',
          onTap: () =>
              showPointDetailSheet(context, chart: owner, point: point),
        );
    final none = Text(
      '在室天体なし',
      style: theme.textTheme.bodySmall?.copyWith(color: ChartColors.subtext),
    );

    return Container(
      color: ChartColors.panel,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // 3 つのまとまりに見出しを付けて分ける（カスプ・支配星・在室天体）。
          const _BodyHeading('カスプ'),
          _ValueLine(
            '位置',
            '${labelOfZodiacSign(cusp.sign)} '
                '${Dms.fromDegrees(cusp.degreeInSign).toDegreeMinuteSecondString()}',
          ),
          _ValueLine('黄経', '${cusp.longitude.toStringAsFixed(6)}°'),
          // ハウスの幅。方式によって大きく偏るので数値で出す。
          _ValueLine('次のカスプまで', '${span.toStringAsFixed(6)}°'),
          const _BodyHeading('支配星'),
          // 支配星は枠で囲み、下の在室天体の行と見分けられるようにする。
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: ChartColors.cell,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: ChartColors.border),
            ),
            child: _OpenRow(
              key: ValueKey<String>('list-house-ruler-${cusp.house}'),
              leading: ruler == null ? null : PointGlyph(ruler),
              title: ruler == null
                  ? labelOfBody(row.ruler)
                  : labelOfChartPoint(ruler),
              trailing: row.rulerHouse == null
                  ? '未取得'
                  : '在室 第${row.rulerHouse}室',
              showDivider: false,
              onTap: ruler == null
                  ? null
                  : () => showPointDetailSheet(
                      context,
                      chart: chart,
                      point: ruler,
                    ),
            ),
          ),
          _BodyHeading(
            outer == null
                ? '在室天体（${occupants.length}）'
                : '${labelOfChartType(ChartType.natal)}の在室天体'
                      '（${occupants.length}）',
            note: '黄経順',
          ),
          if (occupants.isEmpty) none,
          for (final point in occupants)
            occupantRow(point, chart, 'list-house-occupant-${point.id}'),
          if (outer != null) ...<Widget>[
            _BodyHeading(
              '${labelOfChartType(outer.chartType)}の在室天体'
              '（${outerOccupants.length}）',
              note: '黄経順',
            ),
            if (outerOccupants.isEmpty) none,
            for (final point in outerOccupants)
              occupantRow(
                point,
                outer,
                'list-house-occupant-${outer.chartType.id}-${point.id}',
              ),
          ],
        ],
      ),
    );
  }
}

/// 開いた室の中のまとまりの見出し。上に余白と罫線を置いて区切る。
class _BodyHeading extends StatelessWidget {
  const _BodyHeading(this.text, {this.note});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 4),
      padding: const EdgeInsets.only(bottom: 4),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ChartColors.accent)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.titleSmall?.copyWith(
                color: ChartColors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (note != null)
            Text(
              note!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: ChartColors.subtext,
              ),
            ),
        ],
      ),
    );
  }
}

class _ValueLine extends StatelessWidget {
  const _ValueLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: ChartColors.subtext,
              ),
            ),
          ),
          // 文字拡大・狭い幅では折り返す。
          Flexible(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 押すと詳細を開く 1 行（支配星・在室天体）。
class _OpenRow extends StatelessWidget {
  const _OpenRow({
    required this.title,
    required this.trailing,
    required this.onTap,
    this.leading,
    this.showDivider = true,
    super.key,
  });

  final Widget? leading;

  /// 行の下に罫線を引くか（枠で囲むときは引かない）。
  final bool showDivider;
  final String title;
  final String trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: minTapTarget),
        decoration: showDivider
            ? const BoxDecoration(
                border: Border(bottom: BorderSide(color: ChartColors.border)),
              )
            : null,
        child: Row(
          children: <Widget>[
            SizedBox(width: 28, child: leading),
            Expanded(child: Text(title)),
            Flexible(
              child: Text(
                trailing,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall,
              ),
            ),
            if (onTap != null) const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
  }
}

class _SignsTab extends StatelessWidget {
  const _SignsTab({required this.chart});

  final HoroscopeChart chart;

  @override
  Widget build(BuildContext context) {
    // 選んでいる種別の天体で数える（二重円の種別ではその瞬間の配置）。
    if (chart.chartType != ChartType.natal) {
      return SignDistributionTable(
        key: PageStorageKey<String>('list-signs-${chart.chartType.id}'),
        chart: chart,
      );
    }
    return const SignDistributionTable(
      key: PageStorageKey<String>('list-signs'),
    );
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

/// 一覧を表示設定に合わせるか、計算した全件を出すか。天体とアスペクトのタブで共用。
class _FollowDisplaySwitch extends ConsumerWidget {
  const _FollowDisplaySwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final follow = ref.watch(listFollowDisplayProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: true, label: Text('表示設定に合わせる')),
              ButtonSegment<bool>(value: false, label: Text('全件')),
            ],
            selected: <bool>{follow},
            showSelectedIcon: false,
            onSelectionChanged: (next) =>
                ref.read(listFollowDisplayProvider.notifier).state = next.first,
          ),
          if (follow)
            TextButton(
              onPressed: () => showDisplayFilterSheet(context),
              child: const Text('表示設定を変える'),
            ),
        ],
      ),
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
