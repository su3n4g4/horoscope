/// アスペクトが感受点を指すための軽い識別子。
///
/// 位置の値は持たない。チャート種別と感受点の内部 ID の組だけを持つ。
/// これにより「ネイタルの太陽」と「トランジットの太陽」を別物として扱える。
///
/// クロスチャートアスペクトではこの型が所属チャートを運ぶ。
/// 色やセクション分けだけで区別してデータから落とすと、AI 出力を受け取った側が
/// どちらのチャートの天体か判別できなくなる。
///
/// JSON 表現は docs/ai-export-spec.md の `{ "chartType": ..., "pointId": ... }`。
library;

import '../ephemeris/ephemeris_body.dart';
import 'chart_type.dart';

class ChartPointRef {
  /// 感受点の内部 ID を直接指定する。
  ///
  /// [pointId] は英語固定の内部 ID。アングルや導出点（`descendant`、`southNode`、
  /// `partOfFortune` など）は対応する型が実装され次第、そちらの ID を渡す。
  ///
  /// 空文字の検査は [assert] にとどめる。この型はアスペクト計算が内部で大量に
  /// 生成するものであり、利用者入力を受け取る [BirthData] とは検証の性格が違う。
  /// 「内部 ID に日本語を混ぜない」規約はテストで機械的に検査する。
  const ChartPointRef({
    required this.chartType,
    required this.pointId,
  }) : assert(pointId != '', 'pointId は空にできません');

  /// 計算エンジンに問い合わせる天体から組み立てる。
  ///
  /// ノードと Lilith は方式ごとに別の [EphemerisBody] があるが、
  /// チャート上の感受点としては 1 つに集約される。それらの参照は
  /// 対応する位置の型が実装されてから、そちらの ID で組み立てる。
  ChartPointRef.body(this.chartType, EphemerisBody body) : pointId = body.id;

  /// どのチャートに属する点か。
  final ChartType chartType;

  /// 感受点の内部 ID（英語固定）。
  final String pointId;

  /// 同じチャートに属する点か。
  ///
  /// クロスチャートアスペクトかどうかの判定に使う。
  bool isSameChartAs(ChartPointRef other) => chartType == other.chartType;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChartPointRef &&
          other.chartType == chartType &&
          other.pointId == pointId;

  @override
  int get hashCode => Object.hash(chartType, pointId);

  @override
  String toString() => '${chartType.id}:$pointId';
}
