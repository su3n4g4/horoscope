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
/// 感受点の組み立ては [PointCalculator] が受け持つ。ここは「時刻を解決し、
/// エンジンへ問い合わせ、結果を [HoroscopeChart] に詰める」までを担当する。
/// トランジットとプログレスでも同じ組み立てを使う（Phase 5・6）。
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
import 'aspect_calculator.dart';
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
  }) async {
    final julianDay = julianDayOf(birthData);

    final positions = await _gateway.positions(
      julianDay,
      PointCalculator.bodiesFor(nodeType: nodeType, lilithType: lilithType),
      zodiac: zodiac,
    );
    final houses = await _gateway.houses(
      julianDay,
      latitude: birthData.latitude,
      longitude: birthData.longitude,
      system: houseSystem,
      zodiac: zodiac,
    );

    final cusps = _houseCalculator.cuspsFrom(houses);

    // Part of Fortune は ASC・太陽・月から導くので、先に天体とアングルを作る。
    final planets = _pointCalculator.planets(
      positions: positions,
      cusps: cusps,
    );
    final angles = _pointCalculator.angles(
      houses: houses,
      cusps: cusps,
      houseSystem: houseSystem,
    );

    final chart = HoroscopeChart(
      chartType: ChartType.natal,
      birthData: birthData,
      julianDay: julianDay,
      planets: planets,
      angles: angles,
      nodes: _pointCalculator.nodes(
        positions: positions,
        cusps: cusps,
        nodeType: nodeType,
      ),
      lilith: _pointCalculator.lilith(
        positions: positions,
        cusps: cusps,
        lilithType: lilithType,
      ),
      partOfFortune: _pointCalculator.partOfFortune(
        angles: angles,
        planets: planets,
        cusps: cusps,
        formula: partOfFortuneFormula,
      ),
      chiron: _pointCalculator.chiron(positions: positions, cusps: cusps),
      asteroids: _pointCalculator.asteroids(
        positions: positions,
        cusps: cusps,
      ),
      cusps: cusps,
      houseSystem: houseSystem,
      zodiac: zodiac,
    );

    // アスペクトの計算にはチャート自身が要るので、点を組み立ててから計算して
    // 詰め直す。表示フィルタを通す前の全件を載せる。
    return chart.withAspects(
      aspects: const AspectCalculator().calculate(
        chart: chart,
        orbs: (orbProfile ?? OrbProfile.natalDefaults()).orbFor,
        types: aspectTypes,
      ),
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
