/// ハウスシステム。
///
/// 計算層をひとつの方式に固定しないためのドメイン列挙。
/// Swiss Ephemeris のハウスコード（'P' など）への対応付けは infrastructure 層が持ち、
/// ドメインはエンジン固有の表現を知らない。
library;

enum HouseSystem {
  placidus('placidus'),
  wholeSign('wholeSign'),
  equal('equal'),
  koch('koch'),
  campanus('campanus'),
  regiomontanus('regiomontanus'),
  porphyry('porphyry');

  const HouseSystem(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// ASC と MC を四分円の起点として分割する方式か。
  ///
  /// 四分割方式では MC が第 10 ハウスのカスプ、IC が第 4 ハウスのカスプと
  /// **定義上一致する**。非四分割方式では一致しない。
  ///
  /// - `wholeSign` はサインがそのままハウスなので、MC は第 9〜11 ハウスの
  ///   どこかに来る
  /// - `equal` は ASC から 30° ずつ等分するので、MC は第 10 カスプと一致しない
  ///
  /// この区別は MC / IC の在室ハウス決定に使う（docs/decisions.md の D-18）。
  bool get isQuadrant =>
      this != HouseSystem.wholeSign && this != HouseSystem.equal;

  static HouseSystem fromId(String id) =>
      values.firstWhere((system) => system.id == id);

  /// MVP の既定値。
  static const HouseSystem defaultSystem = HouseSystem.placidus;
}
