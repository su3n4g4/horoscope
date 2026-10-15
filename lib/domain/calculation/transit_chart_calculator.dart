/// 対象日時のトランジットチャートを組み立てる。
///
/// トランジットは「その瞬間の実際の天体配置」なので、ネイタルとの違いは
/// **計算する瞬間だけ**。組み立ては [ChartAssembler] を共有する。
///
/// ```
/// 対象日時（UTC）
///   → JulianDay.fromUtc()  … UT 基準のユリウス日へ
///   → ChartAssembler       … 天体位置・ハウス・感受点・アスペクト
/// ```
///
/// 受け取る対象日時は **UTC 固定**。画面側が「現在日時」や利用者の選んだ
/// 日時を UTC へ直してから渡す（[HoroscopeChart.targetDateTime] も UTC のみ）。
/// 端末のローカルタイムゾーンをこの層へ持ち込まない。
///
/// **ハウスは出生地の緯度・経度で分割する。** 対象日時だけが動き、地点は
/// ネイタルと同じ（[ChartAssembler] のコメント参照）。
///
/// **在室ハウスはネイタルのカスプで判定する**（docs/decisions.md の `D-22`）。
/// 「トランジット土星がネイタルの第 7 ハウスを通過中」という読み方に合わせる
/// ため。トランジット自身のカスプも `cusps` に残してあるので、後から
/// その瞬間のハウス分割を見ることはできる。
///
/// ネイタルを渡すと、その間のクロスチャートアスペクトも載せる。
/// 計算自体は 2 枚のチャートを引数に取る [CrossChartAspectCalculator] が行い、
/// **ネイタルが内側・トランジットが外側**（チャート上の描き方と同じ向き）。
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
import 'chart_assembler.dart';
import 'house_calculator.dart';
import 'point_calculator.dart';

class TransitChartCalculator {
  const TransitChartCalculator({
    required EphemerisGateway gateway,
    HouseCalculator houseCalculator = const HouseCalculator(),
    PointCalculator pointCalculator = const PointCalculator(),
  }) : _gateway = gateway,
       _houseCalculator = houseCalculator,
       _pointCalculator = pointCalculator;

  final EphemerisGateway _gateway;
  final HouseCalculator _houseCalculator;
  final PointCalculator _pointCalculator;

  /// [targetUtc] の瞬間のトランジットチャートを返す。
  ///
  /// [birthData] はハウスの基準地点として使う。出生時刻は使わない
  /// （使うのは [NatalChartCalculator] 側）。
  ///
  /// [natalChart] を渡すと、ネイタルとの間のクロスチャートアスペクトを
  /// `crossChartAspects` に載せる。渡さなければ空のまま
  /// （トランジット単独でも成立する）。
  ///
  /// オーブの既定は Transit プロファイル。Natal と等倍で始める
  /// （docs/decisions.md の `D-08`）。クロスチャートにも同じ値を使う。
  Future<HoroscopeChart> calculate({
    required BirthData birthData,
    required DateTime targetUtc,
    HoroscopeChart? natalChart,
    HouseSystem houseSystem = HouseSystem.defaultSystem,
    LunarNodeType nodeType = LunarNodeType.defaultType,
    LilithType lilithType = LilithType.defaultType,
    PartOfFortuneFormula partOfFortuneFormula =
        PartOfFortuneFormula.defaultFormula,
    Zodiac zodiac = Zodiac.tropical,
    OrbProfile? orbProfile,
    Iterable<AspectType> aspectTypes = AspectType.values,
  }) async {
    if (!targetUtc.isUtc) {
      throw ArgumentError.value(
        targetUtc,
        'targetUtc',
        'UTC の DateTime である必要があります',
      );
    }
    if (natalChart != null) {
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
    }

    final effectiveOrbProfile = orbProfile ?? OrbProfile.transitDefaults();

    final transit =
        await ChartAssembler(
          gateway: _gateway,
          houseCalculator: _houseCalculator,
          pointCalculator: _pointCalculator,
        ).assemble(
          chartType: ChartType.transit,
          birthData: birthData,
          julianDay: JulianDay.fromUtc(targetUtc),
          targetDateTime: targetUtc,
          // **在室ハウスはネイタルのカスプで判定する**（`D-22`）。
          // ネイタルを渡していなければ自分自身のカスプで判定するしかない。
          houseReferenceChart: natalChart,
          houseSystem: houseSystem,
          nodeType: nodeType,
          lilithType: lilithType,
          partOfFortuneFormula: partOfFortuneFormula,
          zodiac: zodiac,
          orbProfile: effectiveOrbProfile,
          aspectTypes: aspectTypes,
        );

    if (natalChart == null) return transit;

    // ネイタルを内側、トランジットを外側に置く。チャート上の描き方と同じ
    // 向きなので、`from` / `to` からどちらのチャートの点かが分かる。
    return transit.withAspects(
      crossChartAspects: const CrossChartAspectCalculator().calculate(
        inner: natalChart,
        outer: transit,
        orbs: effectiveOrbProfile.orbFor,
        types: aspectTypes,
      ),
    );
  }
}
