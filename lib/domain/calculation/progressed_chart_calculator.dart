/// セカンダリー・プログレスのチャートを組み立てる。
///
/// ```
/// 対象日時（UTC）
///   → SecondaryProgressionCalculator … progressed date（出生後 1 日 = 1 年）
///   → JulianDay                      … その瞬間のユリウス日
///   → EphemerisGateway               … **改めてエンジンへ問い合わせる**
/// ```
///
/// **Progressed Moon を近似式で処理しない。** 「1 年に約 13° 進む」で
/// 済ませず、progressed date に対して計算し直す。
///
/// ネイタル・トランジットと違い [ChartAssembler] を使わない。形が違うため。
///
/// - **主要 10 天体だけを進行させる**（`D-14`）。ノード・Lilith・
///   Part of Fortune・Chiron・小惑星は進行させない
/// - **自分自身のハウス分割を行わない**（`D-14`）。進行 ASC / MC の求め方は
///   方式が分かれるので立ち入らない。`cusps` と `angles` は空
/// - **在室ハウスはネイタルのカスプで判定する**（`D-24`）。
///   「進行の月がネイタルのどのハウスを通過中か」を読めるようにするため
library;

import '../../core/julian_day.dart';
import '../ephemeris/ephemeris_gateway.dart';
import '../model/aspect_type.dart';
import '../model/birth_data.dart';
import '../model/chart_point.dart';
import '../model/chart_type.dart';
import '../model/horoscope_chart.dart';
import '../model/house_cusp.dart';
import '../settings/orb_profile.dart';
import '../settings/progression_year_length.dart';
import 'aspect_calculator.dart';
import 'house_calculator.dart';
import 'point_calculator.dart';
import 'secondary_progression_calculator.dart';

class ProgressedChartCalculator {
  const ProgressedChartCalculator({
    required EphemerisGateway gateway,
    HouseCalculator houseCalculator = const HouseCalculator(),
    PointCalculator pointCalculator = const PointCalculator(),
    SecondaryProgressionCalculator progression =
        const SecondaryProgressionCalculator(),
  }) : _gateway = gateway,
       _houseCalculator = houseCalculator,
       _pointCalculator = pointCalculator,
       _progression = progression;

  final EphemerisGateway _gateway;
  final HouseCalculator _houseCalculator;
  final PointCalculator _pointCalculator;
  final SecondaryProgressionCalculator _progression;

  /// [targetUtc] 時点の progressed チャート。
  ///
  /// [natalChart] は**必須**。在室ハウスの判定に使うカスプ（`D-24`）と、
  /// クロスチャートアスペクトの相手の両方に要る。
  ///
  /// [birthUtc] は出生時刻を UTC 化したもの。`BirthData` は壁時計時刻しか
  /// 持たないので、解決は呼び出し側（`TimeZoneService.resolve`）で行う。
  Future<HoroscopeChart> calculate({
    required BirthData birthData,
    required DateTime birthUtc,
    required DateTime targetUtc,
    required HoroscopeChart natalChart,
    ProgressionYearLength yearLength = ProgressionYearLength.defaultLength,
    OrbProfile? orbProfile,
    Iterable<AspectType> aspectTypes = AspectType.values,
  }) async {
    if (natalChart.chartType != ChartType.natal) {
      throw ArgumentError.value(
        natalChart.chartType,
        'natalChart',
        'ネイタルチャートを渡してください',
      );
    }
    // 別人のチャートを重ねると、成立したアスペクトが何の情報なのか
    // 分からなくなる。取り違えは黙って通さない。
    if (natalChart.birthData != birthData) {
      throw ArgumentError.value(
        natalChart.birthData.id,
        'natalChart',
        '出生情報が一致しません',
      );
    }

    final progressedDateTime = _progression.progressedDate(
      birthUtc: birthUtc,
      targetUtc: targetUtc,
      yearLength: yearLength,
    );
    final julianDay = JulianDay.fromUtc(progressedDateTime);

    // **その瞬間を改めて問い合わせる。** ネイタルの位置から外挿しない。
    final positions = await _gateway.positions(
      julianDay,
      PointCalculator.majorPlanets,
      zodiac: natalChart.zodiac,
    );

    // 在室判定はネイタルのカスプ（`D-24`）。
    final residence = natalChart.cusps;
    final planets = _pointCalculator.planets(
      positions: positions,
      cusps: residence,
    );

    final effectiveOrbProfile = orbProfile ?? OrbProfile.progressionDefaults();

    final progressed = HoroscopeChart(
      chartType: ChartType.progressed,
      birthData: birthData,
      julianDay: julianDay,
      // 対象日時と、実際に計算した日時の両方を残す。
      // どちらか一方だと「いつの進行か」と「どの瞬間を計算したか」が
      // 区別できない。
      targetDateTime: targetUtc,
      progressedDateTime: progressedDateTime,
      planets: planets,
      // 進行 ASC / MC は扱わない（`D-14`）。
      angles: const <AnglePosition>[],
      cusps: const <HouseCusp>[],
      houseSystem: natalChart.houseSystem,
      zodiac: natalChart.zodiac,
      houseReference: ChartType.natal,
    );

    return progressed.withAspects(
      aspects: const AspectCalculator().calculate(
        chart: progressed,
        orbs: effectiveOrbProfile.orbFor,
        types: aspectTypes,
      ),
      // ネイタルを内側、progressed を外側に置く（チャート上の描き方と同じ）。
      crossChartAspects: const CrossChartAspectCalculator().calculate(
        inner: natalChart,
        outer: progressed,
        orbs: effectiveOrbProfile.orbFor,
        types: aspectTypes,
      ),
    );
  }

  /// [targetUtc] 時点の progressed date（UTC）。表示用。
  DateTime progressedDateFor({
    required DateTime birthUtc,
    required DateTime targetUtc,
    ProgressionYearLength yearLength = ProgressionYearLength.defaultLength,
  }) => _progression.progressedDate(
    birthUtc: birthUtc,
    targetUtc: targetUtc,
    yearLength: yearLength,
  );

  /// 在室ハウスの判定に使うカスプ。`D-24` の記録どおりネイタルのもの。
  ///
  /// `HouseCalculator` を差し替え可能にしてあるのは、
  /// 将来 progressed 自身のハウス分割を足すときの入口を残すため。
  HouseCalculator get houseCalculator => _houseCalculator;
}
