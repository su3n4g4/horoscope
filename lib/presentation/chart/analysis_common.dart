/// 分析パネルの表で共通に使う部品。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_type.dart';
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
  const PointGlyphButton({required this.point, this.minSize = 44, super.key});

  final ChartPoint point;
  final double minSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = isNatalPointSelected(ref, point);
    final label = labelOfChartPoint(point);

    return Semantics(
      button: true,
      selected: selected,
      label: selected ? '$label（選択中）' : label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => selectNatalPoint(ref, point),
        child: Container(
          constraints: BoxConstraints(minWidth: minSize, minHeight: minSize),
          alignment: Alignment.center,
          decoration: selected
              ? BoxDecoration(
                  color: ChartColors.accent,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ChartColors.text, width: 1.5),
                )
              : null,
          child: PointGlyph(
            point,
            size: 18,
            color: selected ? ChartColors.background : ChartColors.text,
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
