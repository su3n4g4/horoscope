/// 角度に関する純粋な数学ユーティリティ。
///
/// このファイルは占星術上の意味を一切持たない。
/// 「アスペクト」「サイン」などの概念は domain 層が担当する。
library;

/// 全周。
const double fullCircleDegrees = 360.0;

/// 半周。
const double halfCircleDegrees = 180.0;

/// 任意の角度を `0.0 <= x < 360.0` に正規化する。
///
/// Dart の `%` は除数が正なら非負を返すが、`-1e-15 % 360.0` のように
/// 極めて小さい負値では倍精度の丸めにより結果が `360.0` になりうる。
/// 黄経 0°/360° 境界で破綻しないよう明示的にガードする。
double normalizeDegrees(double degrees) {
  if (!degrees.isFinite) {
    throw ArgumentError.value(degrees, 'degrees', '有限の数値である必要があります');
  }
  final result = degrees % fullCircleDegrees;
  if (result >= fullCircleDegrees || result < 0.0) return 0.0;
  return result;
}

/// 角度を `-180.0 < x <= 180.0` に正規化する。
double normalizeSignedDegrees(double degrees) {
  final normalized = normalizeDegrees(degrees);
  return normalized > halfCircleDegrees
      ? normalized - fullCircleDegrees
      : normalized;
}

/// 2 つの黄経の分離角（0.0 〜 180.0）。方向を持たない。
///
/// アスペクト判定はこの値を用いる。
double separationDegrees(double a, double b) {
  final diff = normalizeDegrees(a - b);
  return diff > halfCircleDegrees ? fullCircleDegrees - diff : diff;
}

/// [from] から [to] への符号付き差分（-180.0 < x <= 180.0）。
///
/// 黄道十二宮の進行方向（反時計回り）を正とする。
/// アプライング／セパレーティング判定など、方向が要る場面で使う。
double signedDifferenceDegrees(double from, double to) =>
    normalizeSignedDegrees(to - from);

/// 度・分・秒への分解結果。
///
/// 表示専用の値であり、計算には常に元の double を用いること。
class Dms {
  const Dms({
    required this.degrees,
    required this.minutes,
    required this.seconds,
    required this.source,
  });

  /// 非負の角度を秒単位で四捨五入して分解する。
  ///
  /// 59.6 秒が 60 秒に繰り上がるようなケースは分・度へ桁上げする。
  /// 例: 29.99999° は 30°0'0" になる。サイン境界の跨ぎを避けたい呼び出し側は
  /// 分解前に自前で丸める必要がある（domain 層の責務）。
  factory Dms.fromDegrees(double value) {
    if (value < 0) {
      throw ArgumentError.value(value, 'value', '非負である必要があります');
    }
    final totalSeconds = (value * 3600).round();
    return Dms(
      degrees: totalSeconds ~/ 3600,
      minutes: (totalSeconds % 3600) ~/ 60,
      seconds: totalSeconds % 60,
      source: value,
    );
  }

  final int degrees;
  final int minutes;
  final int seconds;

  /// 分解元の値。丸めの影響を受けない生の角度。
  final double source;

  /// 秒を切り捨てた表記。例: `18°32'`
  String toDegreeMinuteString() =>
      "$degrees°${minutes.toString().padLeft(2, '0')}'";

  /// 秒まで含む表記。例: `18°32'18"`
  String toDegreeMinuteSecondString() =>
      '${toDegreeMinuteString()}${seconds.toString().padLeft(2, '0')}"';

  @override
  String toString() => toDegreeMinuteSecondString();
}
