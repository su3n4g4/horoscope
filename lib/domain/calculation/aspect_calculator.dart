/// アスペクトの算出。
///
/// 判定は `separationDegrees`（方向を持たない 0〜180）と理論角度の差で行う。
/// **オーブ境界は含む**（`<=`）。
///
/// **成立した候補を破棄しない。** 同一ペアに複数の種別が成立したら
/// すべて返す（120° は Trine でもあり Trinovile でもある）。
/// どれを「主」として表示するかは重複解決ポリシーの仕事で、
/// 計算の段階では落とさない（docs/decisions.md の D-06）。
///
/// 感受点どうしのアスペクトもここでは計算する。既定で見せないのは
/// フィルタの役目であって、計算を省く理由にはならない（D-07）。
library;

import '../../core/angle.dart';
import '../model/aspect.dart';
import '../model/aspect_type.dart';
import '../model/chart_point.dart';
import '../model/chart_type.dart';
import '../model/horoscope_chart.dart';

/// 同一チャート内のアスペクト。
class AspectCalculator {
  const AspectCalculator();

  /// [chart] の感受点どうしのアスペクトをすべて返す。
  ///
  /// [types] を絞ると計算対象の種別を限定できる。既定は全種別。
  List<Aspect> calculate({
    required HoroscopeChart chart,
    required OrbLookup orbs,
    Iterable<AspectType> types = AspectType.values,
  }) {
    final points = chart.points.toList(growable: false);
    final result = <Aspect>[];

    for (var i = 0; i < points.length; i++) {
      for (var j = i + 1; j < points.length; j++) {
        final from = points[i];
        final to = points[j];

        if (isDerivedPair(from, to)) continue;

        final separation = separationDegrees(from.longitude, to.longitude);
        for (final type in matchingTypes(separation, orbs, types)) {
          result.add(
            Aspect(
              from: from.refIn(chart.chartType),
              to: to.refIn(chart.chartType),
              type: type,
              actualSeparation: separation,
            ),
          );
        }
      }
    }

    return result;
  }
}

/// 2 つのチャート間のアスペクト。
///
/// [inner] を `from`、[outer] を `to` に置く。チャート上で内側に描くほうが
/// [inner]（通常はネイタル）。
class CrossChartAspectCalculator {
  const CrossChartAspectCalculator();

  List<Aspect> calculate({
    required HoroscopeChart inner,
    required HoroscopeChart outer,
    required OrbLookup orbs,
    Iterable<AspectType> types = AspectType.values,
  }) {
    if (inner.chartType == outer.chartType) {
      throw ArgumentError.value(
        outer.chartType,
        'outer',
        'クロスチャートには異なる種別のチャートが要ります',
      );
    }

    final result = <Aspect>[];

    // 導出関係の除外は行わない。ネイタル ASC とトランジット DSC のように
    // 別チャートの点どうしは 180° で固定されず、独立した情報を持つ。
    for (final from in inner.points) {
      for (final to in outer.points) {
        final separation = separationDegrees(from.longitude, to.longitude);
        for (final type in matchingTypes(separation, orbs, types)) {
          result.add(
            Aspect(
              from: from.refIn(inner.chartType),
              to: to.refIn(outer.chartType),
              type: type,
              actualSeparation: separation,
            ),
          );
        }
      }
    }

    return result;
  }
}

/// 種別ごとのオーブを引く関数。
///
/// `OrbProfile.orbFor` をそのまま渡せる形にしてある。計算層が設定の型に
/// 直接依存しないので、テストで任意のオーブを差し込める。
typedef OrbLookup = double Function(AspectType type);

/// 分離角に対して成立する種別をすべて返す。
///
/// **オーブ境界は含む。** 候補は絞らず、成立したものをすべて返す。
Iterable<AspectType> matchingTypes(
  double separation,
  OrbLookup orbs,
  Iterable<AspectType> types,
) {
  return types.where((type) {
    final orb = (separation - type.exactAngle).abs();
    return orb <= orbs(type);
  });
}

/// 一方が他方から導出された点どうしか。
///
/// ASC と DSC、MC と IC、Vertex と Anti-Vertex、ノースノードとサウスノードは
/// **常に 180° 離れている**ので、アスペクトとして見ても情報がない。
/// 同一チャート内の計算から除外する。
///
/// 除外リストを直書きせず、各型が持つ「対向」の定義から導く。
/// 新しい導出点が増えても、その型に対向の定義があれば自動的に除外される。
bool isDerivedPair(ChartPoint a, ChartPoint b) {
  if (a is AnglePosition && b is AnglePosition) {
    return a.kind.opposite == b.kind;
  }
  if (a is LunarNodePosition && b is LunarNodePosition) {
    return a.direction.opposite == b.direction;
  }
  return false;
}

/// チャート種別の組み合わせが有効か。
///
/// クロスチャートは内側と外側が別種別である必要がある。
bool isValidCrossChartPair(ChartType inner, ChartType outer) => inner != outer;
