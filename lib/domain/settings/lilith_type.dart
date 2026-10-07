/// Black Moon Lilith の計算方式。
///
/// 月の軌道の遠地点。方式によって**最大 30° 程度ずれる**ため、
/// どれを使ったかを保存データと AI 出力に必ず含める。
/// ノードとは独立した設定として管理する（`astrology-reference` skill）。
///
/// 既定は [meanLilith]（docs/decisions.md の D-04）。
library;

import '../ephemeris/ephemeris_body.dart';

enum LilithType {
  /// 平滑化された遠地点。一定速度で順行する。
  meanLilith('meanLilith', EphemerisBody.meanLilith),

  /// 瞬間の軌道要素から求めた遠地点。振動が大きく、逆行することもある。
  /// 一般に「True Lilith」と呼ばれるもの。
  osculatingLilith('osculatingLilith', EphemerisBody.osculatingLilith),

  /// 上記 2 つの中間的な方式。将来の切替用に配線だけしてある。
  interpolatedLilith('interpolatedLilith', EphemerisBody.interpolatedLilith);

  const LilithType(this.id, this.body);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// この方式に対応する計算エンジンへの問い合わせ先。
  final EphemerisBody body;

  /// MVP の既定値（docs/decisions.md の D-04）。
  static const LilithType defaultType = LilithType.meanLilith;

  /// MVP で設定画面に出す方式。
  ///
  /// 補間遠地点は配線だけして UI には出さない（初回要件定義では
  /// Mean と True の切替が必須、補間は将来用）。
  static const List<LilithType> selectableInMvp = <LilithType>[
    LilithType.meanLilith,
    LilithType.osculatingLilith,
  ];

  static LilithType fromId(String id) => values.firstWhere(
        (type) => type.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知の Lilith 方式です'),
      );
}
