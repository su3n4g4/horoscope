/// 天体位置を任意に指定できる [EphemerisGateway] のテストダブル。
///
/// 「実際の天体位置」ではなく「アスペクト計算や UI 状態のロジック」を
/// 検証したいテストで使う。0°/360° 境界やオーブ境界を狙って値を作れる。
library;

import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_gateway.dart';
import 'package:horoscope/domain/settings/house_system.dart';

class SyntheticEphemerisGateway implements EphemerisGateway {
  SyntheticEphemerisGateway({
    Map<EphemerisBody, double>? longitudes,
    Map<EphemerisBody, double>? speeds,
    this.houseCusps,
    this.ascendant = 0.0,
    this.midheaven = 270.0,
    this.armc = 270.0,
    this.vertex = 180.0,
    this.equatorialAscendant = 0.0,
  })  : longitudes = {...?longitudes},
        speeds = {...?speeds};

  /// 天体ごとの黄経。未設定の天体を要求すると例外になる（取りこぼしを検出するため）。
  final Map<EphemerisBody, double> longitudes;

  /// 天体ごとの黄経速度（度／日）。未設定なら順行 1.0 とみなす。
  final Map<EphemerisBody, double> speeds;

  /// 第 1 〜 第 12 ハウスのカスプ。未設定なら ASC から 30° 等分。
  final List<double>? houseCusps;

  final double ascendant;
  final double midheaven;
  final double armc;
  final double vertex;
  final double equatorialAscendant;

  bool initialized = false;

  /// 呼び出された順に記録する。計算が期待どおり呼ばれたかの検証用。
  final List<(JulianDay, EphemerisBody)> positionCalls = [];

  @override
  Future<void> initialize() async {
    initialized = true;
  }

  @override
  EphemerisEngineInfo get engineInfo => const EphemerisEngineInfo(
        name: 'Synthetic',
        version: 'test',
        ephemerisFiles: <String>[],
      );

  @override
  Future<EphemerisPosition> position(
    JulianDay julianDay,
    EphemerisBody body, {
    Zodiac zodiac = Zodiac.tropical,
  }) async {
    positionCalls.add((julianDay, body));
    final longitude = longitudes[body];
    if (longitude == null) {
      throw EphemerisException('${body.id} の黄経がテストダブルに設定されていません');
    }
    return EphemerisPosition(
      body: body,
      longitude: longitude,
      latitude: 0.0,
      distanceAu: 1.0,
      longitudeSpeedPerDay: speeds[body] ?? 1.0,
      latitudeSpeedPerDay: 0.0,
      distanceSpeedPerDay: 0.0,
    );
  }

  @override
  Future<Map<EphemerisBody, EphemerisPosition>> positions(
    JulianDay julianDay,
    List<EphemerisBody> bodies, {
    Zodiac zodiac = Zodiac.tropical,
  }) async {
    final result = <EphemerisBody, EphemerisPosition>{};
    for (final body in bodies) {
      result[body] = await position(julianDay, body, zodiac: zodiac);
    }
    return result;
  }

  @override
  Future<EphemerisHouses> houses(
    JulianDay julianDay, {
    required double latitude,
    required double longitude,
    required HouseSystem system,
    Zodiac zodiac = Zodiac.tropical,
  }) async {
    final cusps = houseCusps ??
        List<double>.generate(12, (i) => (ascendant + 30.0 * i) % 360.0);
    return EphemerisHouses(
      system: system,
      cusps: List<double>.unmodifiable(cusps),
      ascendant: ascendant,
      midheaven: midheaven,
      armc: armc,
      vertex: vertex,
      equatorialAscendant: equatorialAscendant,
    );
  }
}
