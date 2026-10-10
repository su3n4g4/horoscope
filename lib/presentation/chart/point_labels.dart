/// 感受点の日本語表示名。
///
/// 型ごとの表示名は [astrology_labels] の対応表から引く。
/// ここは「どの感受点がどの対応表を使うか」の振り分けだけを持つ。
library;

import '../../domain/model/chart_point.dart';
import '../l10n/astrology_labels.dart';

/// チャート上の感受点の日本語表示名。
String labelOfChartPoint(ChartPoint point) {
  return switch (point) {
    PlanetPosition(:final body) => labelOfBody(body),
    AsteroidPosition(:final asteroidType) => labelOfBody(asteroidType.body),
    ChironPosition() => labelOfBody(ChironPosition.body),
    AnglePosition(:final kind) => labelOfAngleKind(kind),
    LunarNodePosition(:final direction) => labelOfLunarNodeDirection(direction),
    LilithPosition(:final type) => labelOfLilithType(type),
    PartOfFortunePosition() => 'パート・オブ・フォーチュン',
  };
}
