/// 小惑星の種別。
///
/// MVP では 4 大小惑星を扱う。いずれも**天文学的に実在する天体**で、
/// 計算には `seas_18.se1` が必要（`astrology-reference` skill）。
///
/// Chiron はケンタウルス族で占星術上も別扱いなので、ここには含めず
/// 専用の型で持つ。表示 ON/OFF も小惑星とは別の設定になる。
///
/// 将来の拡張候補は Psyche / Eros / Hygiea。これらは
/// `SE_AST_OFFSET + 小惑星番号` で指定する経路が要るため、
/// 足すときは [EphemerisBody] 側にも番号指定の仕組みが必要になる。
///
/// [id] は JSON 出力・保存データで使う内部 ID。日本語表示名は presentation 層。
library;

import '../ephemeris/ephemeris_body.dart';

enum AsteroidType {
  ceres('ceres', EphemerisBody.ceres),
  pallas('pallas', EphemerisBody.pallas),
  juno('juno', EphemerisBody.juno),
  vesta('vesta', EphemerisBody.vesta);

  const AsteroidType(this.id, this.body);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// 計算エンジンへの問い合わせ先。
  final EphemerisBody body;

  static AsteroidType fromId(String id) => values.firstWhere(
        (type) => type.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知の小惑星です'),
      );

  /// 計算エンジンの識別子から引く。小惑星でなければ null。
  static AsteroidType? fromBody(EphemerisBody body) {
    for (final type in values) {
      if (type.body == body) return type;
    }
    return null;
  }
}
