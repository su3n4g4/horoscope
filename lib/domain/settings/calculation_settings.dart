/// 計算方式の設定をまとめたもの。
///
/// **どれも結果の数値を変える。** 表示の設定（フィルタ・選択状態）とは
/// 別物で、こちらを変えたときだけチャートを計算し直す。
///
/// `HoroscopeChart` は計算に使った方式を自分で同梱するので、
/// ここは「次に計算するときに何を使うか」を持つ。
library;

import '../ephemeris/ephemeris_gateway.dart';
import 'house_system.dart';
import 'lilith_type.dart';
import 'lunar_node_type.dart';
import 'orb_profile.dart';
import 'part_of_fortune_formula.dart';
import 'progression_year_length.dart';

class CalculationSettings {
  const CalculationSettings({
    required this.houseSystem,
    required this.lunarNodeType,
    required this.lilithType,
    required this.partOfFortuneFormula,
    required this.orbProfiles,
    this.zodiac = Zodiac.tropical,
    this.progressionYearLength = ProgressionYearLength.defaultLength,
  });

  /// docs/decisions.md で確定した既定値。
  factory CalculationSettings.defaults() => CalculationSettings(
    houseSystem: HouseSystem.defaultSystem,
    lunarNodeType: LunarNodeType.defaultType,
    lilithType: LilithType.defaultType,
    partOfFortuneFormula: PartOfFortuneFormula.defaultFormula,
    orbProfiles: OrbProfiles.defaults(),
  );

  final HouseSystem houseSystem;
  final LunarNodeType lunarNodeType;
  final LilithType lilithType;
  final PartOfFortuneFormula partOfFortuneFormula;
  final OrbProfiles orbProfiles;
  final Zodiac zodiac;

  /// セカンダリー・プログレスの 1 年の長さ（`D-13`、既定は恒星年）。
  final ProgressionYearLength progressionYearLength;

  CalculationSettings copyWith({
    HouseSystem? houseSystem,
    LunarNodeType? lunarNodeType,
    LilithType? lilithType,
    PartOfFortuneFormula? partOfFortuneFormula,
    OrbProfiles? orbProfiles,
    Zodiac? zodiac,
    ProgressionYearLength? progressionYearLength,
  }) {
    return CalculationSettings(
      houseSystem: houseSystem ?? this.houseSystem,
      lunarNodeType: lunarNodeType ?? this.lunarNodeType,
      lilithType: lilithType ?? this.lilithType,
      partOfFortuneFormula: partOfFortuneFormula ?? this.partOfFortuneFormula,
      orbProfiles: orbProfiles ?? this.orbProfiles,
      zodiac: zodiac ?? this.zodiac,
      progressionYearLength:
          progressionYearLength ?? this.progressionYearLength,
    );
  }
}
