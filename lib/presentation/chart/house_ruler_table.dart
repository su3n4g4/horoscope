/// 分析パネル「ハウス」タブ。12 室の支配星と、その在室先（`D-30`）。
///
/// カスプ・在室はチャートが持つ計算済みの値をそのまま使う。支配方式の
/// 切替は表示状態（保存しない）で、支配星と飛び先だけが変わる。
/// 支配星か飛び先を押すと、その天体を選んでアスペクトタブへ移る。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import '../../domain/calculation/chart_analysis.dart';
import '../../domain/model/rulership.dart';
import '../../domain/model/sign_classification.dart';
import '../l10n/astrology_labels.dart';
import 'analysis_common.dart';
import 'chart_theme.dart';
import 'point_labels.dart';

class HouseRulerTable extends ConsumerWidget {
  const HouseRulerTable({this.scrollController, super.key});

  /// 分析シートのスクロール（シートの引き上げと連動する）。
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(houseRulersProvider);
    final scheme = ref.watch(rulershipSchemeProvider);
    final theme = Theme.of(context);
    final headStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      color: ChartColors.subtext,
    );

    return ListView(
      controller: scrollController,
      padding: panelHorizontalPadding.copyWith(bottom: 16),
      children: <Widget>[
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<RulershipScheme>(
            segments: <ButtonSegment<RulershipScheme>>[
              for (final value in RulershipScheme.values)
                ButtonSegment<RulershipScheme>(
                  value: value,
                  label: Text(labelOfRulershipScheme(value)),
                ),
            ],
            selected: <RulershipScheme>{scheme},
            onSelectionChanged: (next) {
              ref.read(rulershipSchemeProvider.notifier).state = next.first;
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: _cells(
            Text('室', style: headStyle),
            Text('カスプ', style: headStyle),
            Text('支配星', style: headStyle),
            Text('在室先', style: headStyle),
            Text('在室天体', style: headStyle),
          ),
        ),
        if (rows.isEmpty) const Text('カスプがありません'),
        for (final row in rows) _HouseRow(row: row),
      ],
    );
  }
}

Widget _cells(
  Widget house,
  Widget cusp,
  Widget ruler,
  Widget destination,
  Widget occupants,
) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: <Widget>[
      Expanded(flex: 2, child: house),
      Expanded(flex: 4, child: cusp),
      Expanded(flex: 5, child: ruler),
      Expanded(flex: 4, child: destination),
      Expanded(flex: 5, child: occupants),
    ],
  );
}

class _HouseRow extends ConsumerWidget {
  const _HouseRow({required this.row});

  final HouseRulerRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 14,
      color: ChartColors.text,
    );
    final small = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      color: ChartColors.subtext,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final position = row.rulerPosition;
    final selected = position != null && isNatalPointSelected(ref, position);
    final rulerName = position == null
        ? labelOfBody(row.ruler)
        : labelOfChartPoint(position);

    void follow() {
      if (position == null) return;
      selectNatalPoint(ref, position);
      // 選んだ天体のアスペクトへ。関連が 0 件でも選択は残す。
      ref.read(analysisTabProvider.notifier).state = AnalysisTab.aspects;
    }

    return Container(
      decoration: BoxDecoration(
        color: selected ? ChartColors.selectedFill : null,
        border: const Border(bottom: BorderSide(color: ChartColors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: _cells(
        Text('${row.house}', style: body),
        // 狭い幅でも読めるよう、度分はサインの下に置く。
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              labelOfZodiacSign(row.cusp.sign),
              style: body?.copyWith(
                color: ChartColors.ofElement(row.cusp.sign.element),
              ),
            ),
            Text(degreeMinuteText(row.cusp.degreeInSign), style: small),
          ],
        ),
        Semantics(
          button: position != null,
          selected: selected,
          label:
              '第${row.house}室の支配星 $rulerName'
              '${selected ? '（選択中）' : ''}',
          excludeSemantics: true,
          child: InkWell(
            onTap: position == null ? null : follow,
            child: Container(
              constraints: const BoxConstraints(minHeight: minTapTarget),
              alignment: Alignment.centerLeft,
              child: Row(
                children: <Widget>[
                  if (position != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: PointGlyph(position, size: 16),
                    ),
                  Flexible(
                    child: Text(
                      rulerName,
                      style: body?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Semantics(
          button: row.rulerHouse != null,
          label: row.rulerHouse == null
              ? '$rulerNameの在室先は未取得'
              : '$rulerNameの在室先 第${row.rulerHouse}室',
          excludeSemantics: true,
          child: InkWell(
            onTap: row.rulerHouse == null ? null : follow,
            child: Container(
              constraints: const BoxConstraints(minHeight: minTapTarget),
              alignment: Alignment.centerLeft,
              child: Text(
                // 位置が無いときは別方式で補完せず、未取得と書く。
                row.rulerHouse == null ? '未取得' : '→ ${row.rulerHouse}室',
                style: body?.copyWith(
                  color: row.rulerHouse == null
                      ? ChartColors.subtext
                      : ChartColors.accent,
                ),
              ),
            ),
          ),
        ),
        row.occupants.isEmpty
            ? Text('–', style: small)
            : Wrap(
                children: <Widget>[
                  for (final point in row.occupants)
                    Semantics(
                      label: labelOfChartPoint(point),
                      child: PointGlyph(point, size: 15),
                    ),
                ],
              ),
      ),
    );
  }
}
