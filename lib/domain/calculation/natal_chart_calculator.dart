/// 出生情報からネイタルチャートを組み立てる。
///
/// 時刻の流れは次のとおり。壁時計時刻を直接エンジンへ渡す経路はない。
///
/// ```
/// BirthData.localWallClock（壁時計時刻）
///   → TimeZoneService.resolve()  … 出生地の IANA タイムゾーンで UTC へ
///   → JulianDay.fromUtc()        … UT 基準のユリウス日へ
///   → EphemerisGateway           … 天体位置とハウス
/// ```
///
/// **ここが受け持つのは「出生時刻の解決」だけ。** 天体位置・ハウス・感受点・
/// アスペクトの組み立ては [ChartAssembler] が行い、トランジット
/// （[TransitChartCalculator]）とプログレスも同じ組み立てを使う。
library;

import '../../core/julian_day.dart';
import '../../core/time_zone.dart';
import '../ephemeris/ephemeris_gateway.dart';
import '../model/aspect_type.dart';
import '../model/birth_data.dart';
import '../model/chart_type.dart';
import '../model/horoscope_chart.dart';
import '../settings/house_system.dart';
import '../settings/lilith_type.dart';
import '../settings/lunar_node_type.dart';
import '../settings/orb_profile.dart';
import '../settings/part_of_fortune_formula.dart';
import 'chart_assembler.dart';
import 'house_calculator.dart';
import 'point_calculator.dart';

class NatalChartCalculator {
  const NatalChartCalculator({
    required EphemerisGateway gateway,
    HouseCalculator houseCalculator = const HouseCalculator(),
    PointCalculator pointCalculator = const PointCalculator(),
  })  : _gateway = gateway,
        _houseCalculator = houseCalculator,
        _pointCalculator = pointCalculator;

  final EphemerisGateway _gateway;
  final HouseCalculator _houseCalculator;
  final PointCalculator _pointCalculator;

  Future<HoroscopeChart> calculate({
    required BirthData birthData,
    HouseSystem houseSystem = HouseSystem.defaultSystem,
    LunarNodeType nodeType = LunarNodeType.defaultType,
    LilithType lilithType = LilithType.defaultType,
    PartOfFortuneFormula partOfFortuneFormula =
        PartOfFortuneFormula.defaultFormula,
    Zodiac zodiac = Zodiac.tropical,
    OrbProfile? orbProfile,
    Iterable<AspectType> aspectTypes = AspectType.values,
  }) {
    return ChartAssembler(
      gateway: _gateway,
      houseCalculator: _houseCalculator,
      pointCalculator: _pointCalculator,
    ).assemble(
      chartType: ChartType.natal,
      birthData: birthData,
      julianDay: julianDayOf(birthData),
      houseSystem: houseSystem,
      nodeType: nodeType,
      lilithType: lilithType,
      partOfFortuneFormula: partOfFortuneFormula,
      zodiac: zodiac,
      orbProfile: orbProfile ?? OrbProfile.natalDefaults(),
      aspectTypes: aspectTypes,
    );
  }

  /// 出生情報からユリウス日を求める。
  ///
  /// 端末のローカルタイムゾーンや固定オフセットは使わない。
  /// 出生地の IANA タイムゾーンで解決する。
  JulianDay julianDayOf(BirthData birthData) {
    final resolved = TimeZoneService.resolve(
      zoneId: birthData.timeZoneId,
      localWallClock: birthData.localWallClock,
    );
    return JulianDay.fromUtc(resolved.utc);
  }
}
