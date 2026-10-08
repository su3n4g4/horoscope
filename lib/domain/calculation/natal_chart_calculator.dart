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
/// 現在の対象は主要 10 天体と ASC / MC / DSC / IC / Vertex / Anti-Vertex。
/// ノード・Lilith・Part of Fortune・小惑星は Phase 2 の後続タスクで足す。
library;

import '../../core/julian_day.dart';
import '../../core/time_zone.dart';
import '../ephemeris/ephemeris_body.dart';
import '../ephemeris/ephemeris_gateway.dart';
import '../model/angle_kind.dart';
import '../model/birth_data.dart';
import '../model/chart_point.dart';
import '../model/chart_type.dart';
import '../model/horoscope_chart.dart';
import '../model/house_cusp.dart';
import '../settings/house_system.dart';
import 'house_calculator.dart';

class NatalChartCalculator {
  const NatalChartCalculator({
    required EphemerisGateway gateway,
    HouseCalculator houseCalculator = const HouseCalculator(),
  })  : _gateway = gateway,
        _houseCalculator = houseCalculator;

  final EphemerisGateway _gateway;
  final HouseCalculator _houseCalculator;

  /// 計算対象の天体。[EphemerisBody] の宣言順で並べて出力を安定させる。
  static final List<EphemerisBody> targetBodies = List<EphemerisBody>.unmodifiable(
    EphemerisBody.values.where(PlanetPosition.majorPlanets.contains),
  );

  /// エンジンが直接返すアングル。
  ///
  /// 対向（DSC / IC / Anti-Vertex）はここから 180° で導出するので含めない。
  ///
  /// Vertex は西の地平線と黄道の交点で、**ASC の反対ではない**独立した点。
  /// ハウス方式に依存しないため、ASC / MC と同じく外部ソースとの照合に使える。
  static const List<AngleKind> engineAngles = <AngleKind>[
    AngleKind.ascendant,
    AngleKind.midheaven,
    AngleKind.vertex,
  ];

  Future<HoroscopeChart> calculate({
    required BirthData birthData,
    HouseSystem houseSystem = HouseSystem.defaultSystem,
    Zodiac zodiac = Zodiac.tropical,
  }) async {
    final julianDay = julianDayOf(birthData);

    final positions = await _gateway.positions(
      julianDay,
      targetBodies,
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

    return HoroscopeChart(
      chartType: ChartType.natal,
      birthData: birthData,
      julianDay: julianDay,
      planets: _buildPlanets(positions, cusps),
      angles: _buildAngles(houses, cusps, houseSystem),
      cusps: cusps,
      houseSystem: houseSystem,
      zodiac: zodiac,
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

  List<PlanetPosition> _buildPlanets(
    Map<EphemerisBody, EphemerisPosition> positions,
    List<HouseCusp> cusps,
  ) {
    return <PlanetPosition>[
      for (final body in targetBodies)
        if (positions[body] case final position?)
          PlanetPosition(
            body: body,
            longitude: position.longitude,
            latitude: position.latitude,
            distanceAu: position.distanceAu,
            longitudeSpeedPerDay: position.longitudeSpeedPerDay,
            house: _houseCalculator.houseOf(position.longitude, cusps),
          )
        else
          throw StateError('${body.id} の位置が計算結果に含まれていません'),
    ];
  }

  List<AnglePosition> _buildAngles(
    EphemerisHouses houses,
    List<HouseCusp> cusps,
    HouseSystem houseSystem,
  ) {
    final angles = <AnglePosition>[];

    for (final kind in engineAngles) {
      final longitude = switch (kind) {
        AngleKind.ascendant => houses.ascendant,
        AngleKind.midheaven => houses.midheaven,
        AngleKind.vertex => houses.vertex,
        _ => throw StateError('${kind.id} はエンジンから直接取得しません'),
      };

      final source = AnglePosition(
        kind: kind,
        longitude: longitude,
        house: _houseCalculator.houseOfAngle(
          kind: kind,
          longitude: longitude,
          cusps: cusps,
          system: houseSystem,
        ),
      );
      angles.add(source);

      // 対向アングル（DSC / IC）はエンジンへ問い合わせず導出する。
      final oppositeKind = kind.opposite;
      final opposite = AnglePosition.oppositeOf(
        source,
        house: _houseCalculator.houseOfAngle(
          kind: oppositeKind,
          longitude: source.longitude + 180.0,
          cusps: cusps,
          system: houseSystem,
        ),
      );
      angles.add(opposite);
    }

    return angles;
  }
}
