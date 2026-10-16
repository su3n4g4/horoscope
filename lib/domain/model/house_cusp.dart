/// ハウスのカスプ（ハウスの起点となる黄経）。
///
/// カスプの黄経はハウス方式によって変わる。ASC と MC は方式に依存しないが、
/// 中間カスプは方式ごとに異なる（`astrology-reference` skill より）。
///
/// サインとサイン内度数は黄経から導出する。[ChartPoint] と同じ方針で、
/// 別フィールドとして保持して食い違うことがないようにしている。
library;

import '../../core/angle.dart';
import 'zodiac_sign.dart';

/// ハウス番号の下限・上限。
const int minHouseNumber = 1;
const int maxHouseNumber = 12;

/// 1 周に含まれるハウスの数。
const int houseCount = 12;

class HouseCusp {
  HouseCusp({required this.house, required double longitude})
    : longitude = normalizeDegrees(longitude) {
    if (house < minHouseNumber || house > maxHouseNumber) {
      throw ArgumentError.value(house, 'house', 'ハウス番号は 1〜12 です');
    }
  }

  /// ハウス番号（1〜12）。
  final int house;

  /// カスプの黄経（0.0 以上 360.0 未満）。
  final double longitude;

  /// カスプが属するサイン。
  ZodiacSign get sign => ZodiacSign.of(longitude);

  /// サイン内度数（0.0 以上 30.0 未満）。
  double get degreeInSign => ZodiacSign.degreeInSign(longitude);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HouseCusp &&
          other.house == house &&
          other.longitude == longitude;

  @override
  int get hashCode => Object.hash(house, longitude);

  @override
  String toString() => 'HouseCusp($house, ${sign.id} $degreeInSign°)';
}
