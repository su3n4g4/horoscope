/// 黄道十二宮（サイン）。
///
/// トロピカル黄道を春分点から 30° ずつ 12 等分したもの。**幾何学的定義**であり、
/// 流派による違いはない（`astrology-reference` skill より）。
/// どのサインに入るかは黄経から一意に決まる。
///
/// [id] は JSON 出力・保存データで使う内部 ID。日本語表示名は presentation 層
/// （lib/presentation/l10n/astrology_labels.dart）にのみ置く。
library;

import '../../core/angle.dart';

enum ZodiacSign {
  aries('aries'),
  taurus('taurus'),
  gemini('gemini'),
  cancer('cancer'),
  leo('leo'),
  virgo('virgo'),
  libra('libra'),
  scorpio('scorpio'),
  sagittarius('sagittarius'),
  capricorn('capricorn'),
  aquarius('aquarius'),
  pisces('pisces');

  const ZodiacSign(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// 1 サインの幅。12 等分という定義をそのまま式で持つ。
  static const double degreesPerSign = fullCircleDegrees / 12;

  /// このサインが始まる黄経（0.0 以上 360.0 未満）。
  double get startLongitude => index * degreesPerSign;

  /// このサインが終わる黄経。pisces では 360.0 を返す（次のサインの始まり）。
  double get endLongitude => startLongitude + degreesPerSign;

  /// 黄経が属するサイン。
  ///
  /// **丸める前の値を渡すこと。** 度分秒へ丸めてから判定すると
  /// `29°59'59.6"` が `30°0'0"` へ桁上げされ、1 サインずれる。
  /// 丸めてよいのは表示の直前だけ。
  static ZodiacSign of(double longitude) =>
      values[_indexOf(normalizeDegrees(longitude))];

  /// サイン内度数（0.0 以上 30.0 未満）。
  ///
  /// 表示用の度分秒へ分解するのは呼び出し側の責務。
  /// ここでは丸めずに元の精度のまま返す。
  static double degreeInSign(double longitude) {
    final normalized = normalizeDegrees(longitude);
    final degree = normalized - _indexOf(normalized) * degreesPerSign;
    // 減算の丸めで極めて小さい負値が出た場合に 0 へ畳む。
    return degree < 0.0 ? 0.0 : degree;
  }

  /// この黄経がこのサインに属するか。
  ///
  /// 開始黄経は含み、終了黄経は含まない（境界はつねに次のサインのもの）。
  bool contains(double longitude) => of(longitude) == this;

  static ZodiacSign fromId(String id) => values.firstWhere(
        (sign) => sign.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知のサイン ID です'),
      );

  /// 正規化済みの黄経からサイン番号（0 = aries 〜 11 = pisces）を求める。
  ///
  /// [normalizeDegrees] が `[0, 360)` を保証するので通常は 0〜11 に収まるが、
  /// 倍精度の丸めで範囲外が出ても落ちないよう畳んでおく。
  static int _indexOf(double normalized) {
    final index = normalized ~/ degreesPerSign;
    if (index < 0) return 0;
    if (index >= values.length) return values.length - 1;
    return index;
  }
}
