/// 天文計算エンジンに問い合わせる天体・計算点の識別子。
///
/// これは「天文計算上の対象」であり、占星術上の分類（天体／感受点／小惑星）とは
/// 別概念。占星術側の分類は domain/model 側の ChartPoint 系が担当する。
///
/// [id] は JSON 出力・保存データで使う内部 ID。日本語表示名は presentation 層に置く。
library;

enum EphemerisBody {
  sun('sun'),
  moon('moon'),
  mercury('mercury'),
  venus('venus'),
  mars('mars'),
  jupiter('jupiter'),
  saturn('saturn'),
  uranus('uranus'),
  neptune('neptune'),
  pluto('pluto'),

  /// 平均交点（ミーンノード）。
  meanNode('meanNode'),

  /// 真交点（トゥルーノード）。
  trueNode('trueNode'),

  /// 平均遠地点 = ミーン・ブラックムーン・リリス。
  meanLilith('meanLilith'),

  /// 接触遠地点 = トゥルー／オスキュレーティング・リリス。
  osculatingLilith('osculatingLilith'),

  /// 補間遠地点。将来 Lilith の第 3 方式として選べるよう予約。
  interpolatedLilith('interpolatedLilith'),

  chiron('chiron'),
  ceres('ceres'),
  pallas('pallas'),
  juno('juno'),
  vesta('vesta');

  const EphemerisBody(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  static EphemerisBody fromId(String id) =>
      values.firstWhere((body) => body.id == id);
}
