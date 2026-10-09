/// 同一ペアに複数のアスペクトが成立したとき、どれを「主」とするか。
///
/// **どの方針でも候補は破棄しない**（docs/decisions.md の D-06）。
/// 「Trine でもあり Trinovile でもある」という事実自体に意味があるため、
/// 主を決めるのは表示の都合であって、計算結果を減らすことではない。
library;

enum AspectOverlapPolicy {
  /// 分類の優先度が高い側を主とする（メジャー > マイナー > ハーモニック）。
  ///
  /// 同じ分類ならオーブが狭い側。D-06 で選んだ既定。
  categoryPriority('categoryPriority'),

  /// オーブが狭い側を主とする。同じオーブなら分類の優先度が高い側。
  narrowestOrb('narrowestOrb');

  const AspectOverlapPolicy(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// MVP の既定値（docs/decisions.md の D-06）。
  static const AspectOverlapPolicy defaultPolicy =
      AspectOverlapPolicy.categoryPriority;

  static AspectOverlapPolicy fromId(String id) => values.firstWhere(
        (policy) => policy.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知の重複解決方針です'),
      );
}
