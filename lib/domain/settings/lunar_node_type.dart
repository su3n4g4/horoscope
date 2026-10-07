/// 月のノードの計算方式。
///
/// 黄道と白道の交点は**天文学的な実体**だが、求め方が 2 つある。
/// どちらが正しいという話ではないので設定で切り替える。
/// 両者の差は最大 2° 程度（`astrology-reference` skill）。
///
/// 既定は [trueNode]。初回要件定義が明示している。
library;

import '../ephemeris/ephemeris_body.dart';

enum LunarNodeType {
  /// 瞬間の実際の交点。振動する。稀に順行することがある。
  trueNode('trueNode', EphemerisBody.trueNode),

  /// 振動を平滑化した平均値。**常に逆行する**（天文学的事実）。
  meanNode('meanNode', EphemerisBody.meanNode);

  const LunarNodeType(this.id, this.body);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// この方式に対応する計算エンジンへの問い合わせ先。
  final EphemerisBody body;

  /// MVP の既定値。
  static const LunarNodeType defaultType = LunarNodeType.trueNode;

  static LunarNodeType fromId(String id) => values.firstWhere(
        (type) => type.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知のノード方式です'),
      );
}
