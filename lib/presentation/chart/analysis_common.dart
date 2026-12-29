/// 分析パネルの表で共通に使う部品。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import '../../application/chart_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_point_ref.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../list/point_detail_sheet.dart';
import 'chart_symbols.dart';
import 'chart_theme.dart';
import 'point_labels.dart';

/// 操作領域の最小寸法（Material の推奨）。
const double minTapTarget = 48.0;

/// 表の左右の余白（docs/ui/ui-design-spec.md「パネル」）。
const EdgeInsets panelHorizontalPadding = EdgeInsets.symmetric(horizontal: 14);

/// ネイタルの点を選ぶ。**表示状態だけを変え、計算データには触れない。**
void selectNatalPoint(WidgetRef ref, ChartPoint point) {
  ref.read(selectedChartPointProvider.notifier).state = point.refIn(
    ChartType.natal,
  );
}

/// [point]（[chartType] のチャートの点）が円の表示フィルタで隠れているか。
/// 隠れていても計算結果には残っている。
bool isHiddenOnWheel(
  WidgetRef ref,
  ChartPoint point, {
  ChartType chartType = ChartType.natal,
}) => !ref
    .read(visiblePointsOfTypeProvider(chartType))
    .any((visible) => visible.id == point.id);

/// パネルの表から点を開く（[chart] はその点が載っているチャート）。
///
/// 円で非表示の点は**円の設定を変えずに**天体の詳細シートを開く（選択しない）。
/// 表示中の点は選択して、円・要約・表を連動させる。
void openChartPoint(
  BuildContext context,
  WidgetRef ref,
  ChartPoint point,
  HoroscopeChart chart,
) {
  if (isHiddenOnWheel(ref, point, chartType: chart.chartType)) {
    showPointDetailSheet(context, chart: chart, point: point);
    return;
  }
  ref.read(selectedChartPointProvider.notifier).state = point.refIn(
    chart.chartType,
  );
}

/// ネイタルの点を開く（[openChartPoint] のネイタル版）。
void openNatalPoint(BuildContext context, WidgetRef ref, ChartPoint point) {
  final chart = ref.read(natalChartProvider).valueOrNull;
  if (chart == null) return;
  openChartPoint(context, ref, point, chart);
}

/// 円で点を押したとき（[hit] が null なら選択解除）。どちらの環の点でもよい。
///
/// ハウス詳細を見ていて**同じ室の点**を選んだときはタブを保つ（同室の比較）。
/// それ以外はアスペクトタブへ移り、関連行を出す。シートの高さは変えない。
/// 室はどちらの環の点もネイタルのカスプで判定してある（D-22・D-24）。
void pickPointOnWheel(WidgetRef ref, ChartPointRef? hit) {
  final before = ref.read(selectedPointDetailProvider)?.point.house;
  ref.read(selectedChartPointProvider.notifier).state = hit;
  if (hit == null) return;

  final after = ref.read(selectedPointDetailProvider)?.point.house;
  final keepHouse =
      ref.read(analysisTabProvider) == AnalysisTab.house &&
      before != null &&
      before == after;
  if (!keepHouse) {
    ref.read(analysisTabProvider.notifier).state = AnalysisTab.aspects;
  }
}

/// [point] がいまネイタルで選択中か。
bool isNatalPointSelected(WidgetRef ref, ChartPoint point) {
  final selected = ref.watch(selectedChartPointProvider);
  return selected != null &&
      selected.chartType == ChartType.natal &&
      selected.pointId == point.id;
}

/// 感受点の記号。同梱の記号フォントを当てる（chart_symbols.dart）。
class PointGlyph extends StatelessWidget {
  const PointGlyph(this.point, {this.size = 17, this.color, super.key});

  final ChartPoint point;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      symbolOfPoint(point),
      // 読み上げは外側の Semantics が天体名を持つ。
      semanticsLabel: '',
      style: TextStyle(
        fontFamily: symbolFontFamily,
        fontSize: size,
        height: 1.2,
        color: color,
      ),
    );
  }
}

/// サイン内の度分（`12°34′`）。丸めは表示だけで、サイン判定には使わない。
String degreeMinuteText(double degreeInSign) =>
    Dms.fromDegrees(degreeInSign).toDegreeMinuteString();

/// 記号だけのボタン（区分表・在室天体などのセル内）。
///
/// 選択中は地・枠・文字色をまとめて変え、色だけに頼らない。
class PointGlyphButton extends ConsumerWidget {
  const PointGlyphButton({
    required this.point,
    this.minSize = 44,
    this.opensDetail = false,
    this.detailChart,
    super.key,
  });

  final ChartPoint point;
  final double minSize;

  /// 押したときに選択せず、ネイタルの天体の詳細シートを開く（一覧で使う）。
  /// 一覧は選択を持たないので、選択中の見た目も出さない。
  final bool opensDetail;

  /// [opensDetail] で開く詳細のチャート。null ならネイタル。
  final HoroscopeChart? detailChart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = !opensDetail && isNatalPointSelected(ref, point);
    final label = labelOfChartPoint(point);

    void open() {
      final chart = detailChart ?? ref.read(natalChartProvider).valueOrNull;
      if (chart == null) return;
      showPointDetailSheet(context, chart: chart, point: point);
    }

    return Semantics(
      button: true,
      selected: selected,
      label: selected ? '$label（選択中）' : label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: opensDetail ? open : () => selectNatalPoint(ref, point),
        child: Container(
          constraints: BoxConstraints(minWidth: minSize, minHeight: minSize),
          decoration: selected
              ? BoxDecoration(
                  color: ChartColors.accent,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ChartColors.text, width: 1.5),
                )
              : null,
          // 記号の大きさに合わせる（Container の alignment は横幅いっぱいに
          // 広がり、Wrap の中で 1 行に 1 つずつ並んでしまう）。
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: PointGlyph(
              point,
              size: 18,
              color: selected ? ChartColors.background : ChartColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

/// 表の見出しの文字。
class PanelHeading extends StatelessWidget {
  const PanelHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontSize: 15, color: ChartColors.text),
      ),
    );
  }
}
