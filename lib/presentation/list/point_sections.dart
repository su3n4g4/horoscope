/// 一覧画面の天体タブのセクション分け。
///
/// 1 つのタブに主要天体・感受点・小惑星をまとめ、**セクション見出しで
/// 区切る**（docs/decisions.md の `D-15`）。タブを増やすより往復が短い。
///
/// これは**表示上のまとめ方**で、占星術的な分類ではない。
/// ドメインの `ChartPointGroup`（表示フィルタの単位）とも別で、
/// あちらは「円に出すかどうか」を切り替える粒度。
library;

import '../../domain/model/chart_point.dart';
import '../../domain/settings/point_display_filter.dart';

enum ChartPointSection {
  majorPlanets('主要天体'),
  sensitivePoints('感受点'),
  asteroids('小惑星');

  const ChartPointSection(this.label);

  /// 見出しに出す日本語名。
  final String label;
}

/// この感受点を並べるセクション。
///
/// アングル（ASC / MC / DSC / IC）は [groupOf] が null を返す
/// （常に表示する骨格なので表示フィルタの単位を持たない）。
/// 一覧では感受点のセクションへ入れる。
ChartPointSection sectionOf(ChartPoint point) {
  return switch (groupOf(point)) {
    ChartPointGroup.majorPlanets => ChartPointSection.majorPlanets,
    ChartPointGroup.asteroids => ChartPointSection.asteroids,
    _ => ChartPointSection.sensitivePoints,
  };
}

/// セクションごとに分けた感受点。**順序は計算結果のまま**で並べ替えない。
Map<ChartPointSection, List<ChartPoint>> groupIntoSections(
  Iterable<ChartPoint> points,
) {
  final sections = <ChartPointSection, List<ChartPoint>>{
    for (final section in ChartPointSection.values) section: <ChartPoint>[],
  };
  for (final point in points) {
    sections[sectionOf(point)]!.add(point);
  }
  return sections;
}
