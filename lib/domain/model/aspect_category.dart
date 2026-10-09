/// アスペクトの占星術的な分類。
///
/// **幾何学的な角度とは別の軸。** 同じ角度に複数の分類が割り当たることがある
/// （120° は Trine でもあり Trinovile でもある）。
///
/// [priority] は重複解決の優先度（docs/decisions.md の D-06）。
/// 小さいほど優先され、同一ペアに複数成立したときの「主」を決める。
/// 候補そのものは破棄しない。
library;

enum AspectCategory {
  major('major', 0),
  minor('minor', 1),
  harmonic5('harmonic5', 2),
  harmonic7('harmonic7', 3),
  harmonic9('harmonic9', 4);

  const AspectCategory(this.id, this.priority);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// 重複解決の優先度。小さいほど優先。
  final int priority;

  static AspectCategory fromId(String id) => values.firstWhere(
        (category) => category.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知の分類です'),
      );
}
