/// 成立したアスペクト 1 件。
///
/// **同一チャート内かクロスチャートかは [from] と [to] の所属から決まる。**
/// 型を 2 つに分けず、[isCrossChart] で判別する。[ChartPointRef] が
/// チャート種別を運んでいるので、所属がデータから失われることはない。
///
/// 分類・harmonic number・理論角度は [AspectType] から導出する。
/// 別フィールドとして持つと食い違いが起こりうるため保持しない。
library;

import 'aspect_category.dart';
import 'aspect_type.dart';
import 'chart_point_ref.dart';

/// 分離角の上限（度）。方向を持たないので 0〜180 に収まる。
const double maxSeparationDegrees = 180.0;

class Aspect {
  Aspect({
    required this.from,
    required this.to,
    required this.type,
    required this.actualSeparation,
  }) {
    if (from == to) {
      throw ArgumentError.value(to, 'to', '同じ点どうしはアスペクトになりません');
    }
    if (!actualSeparation.isFinite ||
        actualSeparation < 0.0 ||
        actualSeparation > maxSeparationDegrees) {
      throw ArgumentError.value(
        actualSeparation,
        'actualSeparation',
        '分離角は 0〜180 です',
      );
    }
  }

  /// 起点。クロスチャートでは内側（ネイタル）を [from] に置く。
  final ChartPointRef from;

  /// 終点。クロスチャートでは外側（トランジット／プログレス）を [to] に置く。
  final ChartPointRef to;

  final AspectType type;

  /// 実際の分離角（0〜180）。方向を持たない。
  final double actualSeparation;

  /// 占星術的な分類。[type] から導出する。
  AspectCategory get category => type.category;

  /// harmonic number。[type] から導出する。
  int get harmonic => type.harmonic;

  /// 理論角度。[type] から導出する。
  double get exactAngle => type.exactAngle;

  /// 理論角度からのずれ（度）。常に 0 以上。
  double get orb => (actualSeparation - exactAngle).abs();

  /// 別のチャートに属する点どうしのアスペクトか。
  bool get isCrossChart => !from.isSameChartAs(to);

  /// 指定の点が関わるアスペクトか。
  ///
  /// チャート上で天体をタップしたときの絞り込みに使う。
  bool involves(ChartPointRef ref) => from == ref || to == ref;

  /// [ref] の相手側。関わっていなければ null。
  ChartPointRef? counterpartOf(ChartPointRef ref) {
    if (from == ref) return to;
    if (to == ref) return from;
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Aspect &&
          other.from == from &&
          other.to == to &&
          other.type == type &&
          other.actualSeparation == actualSeparation;

  @override
  int get hashCode => Object.hash(from, to, type, actualSeparation);

  @override
  String toString() =>
      '$from ${type.id} $to '
      '(orb ${orb.toStringAsFixed(4)}°)';
}
