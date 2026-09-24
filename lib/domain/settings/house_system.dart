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

  static HouseSystem fromId(String id) =>
      values.firstWhere((system) => system.id == id);

  /// MVP の既定値。
  static const HouseSystem defaultSystem = HouseSystem.placidus;
}
