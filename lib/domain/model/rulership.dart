/// サインの支配星。
///
/// **占星術的慣習で、流派が分かれる**（`D-30`）。伝統式は七天体だけを使い、
/// 現代式は蠍座・水瓶座・魚座を冥王星・天王星・海王星に置き換える。
/// 対応表は `astrology-reference` skill「支配星」をそのまま写している。
///
/// 初期表示は伝統式（`D-30`）。切り替えは表示状態であり、計算結果を変えない。
library;

import '../ephemeris/ephemeris_body.dart';
import 'zodiac_sign.dart';

enum RulershipScheme {
  traditional('traditional'),
  modern('modern');

  const RulershipScheme(this.id);

  /// 内部 ID（英語固定）。
  final String id;

  /// [sign] の支配星。
  EphemerisBody rulerOf(ZodiacSign sign) => switch (this) {
    RulershipScheme.traditional => _traditional[sign]!,
    RulershipScheme.modern => _modernOverrides[sign] ?? _traditional[sign]!,
  };

  static const Map<ZodiacSign, EphemerisBody> _traditional = {
    ZodiacSign.aries: EphemerisBody.mars,
    ZodiacSign.taurus: EphemerisBody.venus,
    ZodiacSign.gemini: EphemerisBody.mercury,
    ZodiacSign.cancer: EphemerisBody.moon,
    ZodiacSign.leo: EphemerisBody.sun,
    ZodiacSign.virgo: EphemerisBody.mercury,
    ZodiacSign.libra: EphemerisBody.venus,
    ZodiacSign.scorpio: EphemerisBody.mars,
    ZodiacSign.sagittarius: EphemerisBody.jupiter,
    ZodiacSign.capricorn: EphemerisBody.saturn,
    ZodiacSign.aquarius: EphemerisBody.saturn,
    ZodiacSign.pisces: EphemerisBody.jupiter,
  };

  /// 現代式で伝統式から置き換わる 3 サイン。
  static const Map<ZodiacSign, EphemerisBody> _modernOverrides = {
    ZodiacSign.scorpio: EphemerisBody.pluto,
    ZodiacSign.aquarius: EphemerisBody.uranus,
    ZodiacSign.pisces: EphemerisBody.neptune,
  };
}
