/// ユリウス日 1 点から [HoroscopeChart] を組み立てる共通処理。
///
/// ネイタル・トランジット・プログレスは**組み立ては同じ**で、違うのは
/// 「どの瞬間を計算するか」だけ。その違いは呼び出し側が [JulianDay] と
/// [ChartType] として渡す。
///
/// ```
/// NatalChartCalculator    … 出生時刻の JD
/// TransitChartCalculator  … 対象日時の JD
///   └─ ChartAssembler     … 天体位置・ハウス・感受点・アスペクト（共通）
/// ```
///
/// **ハウスの基準地点は常に `BirthData` の緯度・経度。** トランジットでも
/// 出生地で分割する（[HoroscopeChart.birthData] の役割どおり）。
/// 現在地で分割する流派もあるが、それは設定として足す話で、
/// 計算の既定を変える話ではない。
library;

import '../../core/julian_day.dart';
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

class ChartAssembler {
  const ChartAssembler({
    required EphemerisGateway gateway,
    HouseCalculator houseCalculator = const HouseCalculator(),
    PointCalculator pointCalculator = const PointCalculator(),
  }) : _gateway = gateway,
       _houseCalculator = houseCalculator,
       _pointCalculator = pointCalculator;

  final EphemerisGateway _gateway;
  final HouseCalculator _houseCalculator;
  final PointCalculator _pointCalculator;

  /// [julianDay] の瞬間のチャートを組み立てる。
  ///
  /// [targetDateTime] は transit / progressed で必須、natal では null
  /// （[HoroscopeChart] が種別との整合を検証する）。
  ///
  /// [houseReferenceChart] を渡すと、各点の**在室ハウスをそのチャートの
  /// カスプで判定する**。トランジットはネイタルのハウスで読む
  /// （docs/decisions.md の `D-22`）ので、ネイタルを渡す。
  /// このチャート自身のカスプは [HoroscopeChart.cusps] に入れたまま残す
  /// （表示していないという理由で計算結果を捨てない）。
  Future<HoroscopeChart> assemble({
    required ChartType chartType,
    required BirthData birthData,
    required JulianDay julianDay,
    DateTime? targetDateTime,
    DateTime? progressedDateTime,
    HoroscopeChart? houseReferenceChart,
    required HouseSystem houseSystem,
    required LunarNodeType nodeType,
    required LilithType lilithType,
    required PartOfFortuneFormula partOfFortuneFormula,
    required Zodiac zodiac,
    required OrbProfile orbProfile,
    Iterable<AspectType> aspectTypes = AspectType.values,
  }) async {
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

    // **在室判定の基準。** 自分のカスプとは別にしうる（`D-22`）。
    final residence = houseReferenceChart?.cusps ?? cusps;
    final onOwnCusps = houseReferenceChart == null;

    // Part of Fortune は ASC・太陽・月から導くので、先に天体とアングルを作る。
    final planets = _pointCalculator.planets(
      positions: positions,
      cusps: residence,
    );
    final angles = _pointCalculator.angles(
      houses: houses,
      cusps: residence,
      houseSystem: houseSystem,
      // 他のチャートのハウスへ重ねるなら、ASC = 第 1 ハウスは成り立たない。
      definitionalHouses: onOwnCusps,
    );

    final chart = HoroscopeChart(
      chartType: chartType,
      birthData: birthData,
      julianDay: julianDay,
      targetDateTime: targetDateTime,
      progressedDateTime: progressedDateTime,
      planets: planets,
      angles: angles,
      nodes: _pointCalculator.nodes(
        positions: positions,
        cusps: residence,
        nodeType: nodeType,
      ),
      lilith: _pointCalculator.lilith(
        positions: positions,
        cusps: residence,
        lilithType: lilithType,
      ),
      // 同じ式をその瞬間の ASC・太陽・月へ当てるだけの機械的な計算。
      // トランジットの Part of Fortune をどう読むかには立ち入らない。
      partOfFortune: _pointCalculator.partOfFortune(
        angles: angles,
        planets: planets,
        cusps: residence,
        formula: partOfFortuneFormula,
      ),
      chiron: _pointCalculator.chiron(positions: positions, cusps: residence),
      asteroids: _pointCalculator.asteroids(
        positions: positions,
        cusps: residence,
      ),
      cusps: cusps,
      houseSystem: houseSystem,
      zodiac: zodiac,
      houseReference: houseReferenceChart?.chartType,
    );

    // アスペクトの計算にはチャート自身が要るので、点を組み立ててから計算して
    // 詰め直す。表示フィルタを通す前の全件を載せる。
    return chart.withAspects(
      aspects: const AspectCalculator().calculate(
        chart: chart,
        orbs: orbProfile.orbFor,
        types: aspectTypes,
      ),
    );
  }
}
