/// アングルの種別。
///
/// ASC / MC / DSC / IC / Vertex / Anti-Vertex。いずれも**幾何学的定義**で、
/// 流派による違いはない（`astrology-reference` skill より）。
///
/// [id] は JSON 出力・保存データで使う内部 ID。日本語表示名は presentation 層
/// （lib/presentation/l10n/astrology_labels.dart）にのみ置く。
library;

enum AngleKind {
  /// 東の地平線と黄道の交点。計算エンジンが返す。
  ascendant('ascendant'),

  /// 天球子午線と黄道の交点。計算エンジンが返す。
  midheaven('midheaven'),

  /// ASC の 180° 反対。エンジンへ問い合わせず導出する。
  descendant('descendant'),

  /// MC の 180° 反対。エンジンへ問い合わせず導出する。
  ic('ic'),

  /// 西の地平線と黄道の交点。ASC の反対ではない。計算エンジンが返す。
  vertex('vertex'),

  /// Vertex の 180° 反対。エンジンへ問い合わせず導出する。
  antiVertex('antiVertex');

  const AngleKind(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// エンジンの戻り値ではなく、別のアングルから 180° で導出した点か。
  ///
  /// 導出点は独立した情報を持たないため、アスペクト計算では
  /// 元のアングルとの組み合わせを除外する（常に 180° で意味がない）。
  bool get isDerived =>
      this == descendant || this == ic || this == antiVertex;

  /// 180° 反対にあたるアングル。
  AngleKind get opposite => switch (this) {
        ascendant => descendant,
        descendant => ascendant,
        midheaven => ic,
        ic => midheaven,
        vertex => antiVertex,
        antiVertex => vertex,
      };

  /// ハウス方式によらず定義から決まる在室ハウス番号。持たないものは null。
  ///
  /// ASC は第 1 ハウスの起点、DSC はその 180° 反対なので第 7 ハウスの起点。
  /// これは**どのハウス方式でも成立する**。在室判定を通すと浮動小数の丸めで
  /// 「ASC が第 12 ハウスにある」という自己矛盾した出力が起こりうるため、
  /// 定義値を使う（docs/decisions.md の D-02）。
  ///
  /// **MC と IC はここに含めない。** 第 10 / 第 4 ハウスのカスプと一致するのは
  /// Placidus のような四分割方式だけで、Whole Sign では MC が第 9〜11 ハウスの
  /// どこかに来るし、Equal House でも ASC から 30° 等分するため一致しない。
  /// 方式に依存する判断なので docs/decisions.md の D-18 で扱う。
  ///
  /// Vertex と Anti-Vertex も定義上のハウスを持たないので、
  /// 他の感受点と同じ在室判定を通す。
  int? get definitionalHouse => switch (this) {
        ascendant => 1,
        descendant => 7,
        midheaven || ic || vertex || antiVertex => null,
      };

  static AngleKind fromId(String id) => values.firstWhere(
        (kind) => kind.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知のアングル種別です'),
      );
}
