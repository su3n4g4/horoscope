/// 実機で採取した Swiss Ephemeris の実測値を再生する [EphemerisGateway]。
///
/// Windows では Swiss Ephemeris のネイティブライブラリをビルドできないため、
/// ホスト側の `flutter test` から実エンジンを呼ぶことはできない。
/// そこで integration_test/ephemeris_probe_test.dart を実機で 1 回走らせて
/// 実測値を test/fixtures/*.json に固定し、以後はそれを再生して
/// 「計算結果の回帰」をホスト側で検出する。
///
/// fixture に無い問い合わせは黙って近似せず例外にする。
/// 天文計算の正確性を最優先するため、値の捏造を禁止する設計。
library;

import 'dart:convert';
import 'dart:io';

import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_gateway.dart';
import 'package:horoscope/domain/settings/house_system.dart';

class RecordedEphemerisGateway implements EphemerisGateway {
  RecordedEphemerisGateway._(this._engineInfo, this._positions, this._houses);

  /// fixture JSON ファイルから生成する。
  factory RecordedEphemerisGateway.fromFile(String path) =>
      RecordedEphemerisGateway.fromJson(
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
      );

  factory RecordedEphemerisGateway.fromJson(Map<String, dynamic> json) {
    final engine = json['engine'] as Map<String, dynamic>;
    final info = EphemerisEngineInfo(
      name: engine['name'] as String,
      version: engine['version'] as String,
      ephemerisFiles:
          (engine['ephemerisFiles'] as List<dynamic>).cast<String>(),
    );

    final positions = <String, EphemerisPosition>{};
    for (final entry in (json['positions'] as List<dynamic>)) {
      final map = entry as Map<String, dynamic>;
      final body = EphemerisBody.fromId(map['body'] as String);
      final key = _positionKey(
        map['julianDay'] as double,
        body,
        map['zodiac'] as String,
      );
      positions[key] = EphemerisPosition(
        body: body,
        longitude: (map['longitude'] as num).toDouble(),
        latitude: (map['latitude'] as num).toDouble(),
        distanceAu: (map['distanceAu'] as num).toDouble(),
        longitudeSpeedPerDay: (map['longitudeSpeed'] as num).toDouble(),
        latitudeSpeedPerDay: (map['latitudeSpeed'] as num).toDouble(),
        distanceSpeedPerDay: (map['distanceSpeed'] as num).toDouble(),
      );
    }

    final houses = <String, EphemerisHouses>{};
    for (final entry in (json['houses'] as List<dynamic>)) {
      final map = entry as Map<String, dynamic>;
      final system = HouseSystem.fromId(map['system'] as String);
      final key = _housesKey(
        map['julianDay'] as double,
        (map['latitude'] as num).toDouble(),
        (map['longitude'] as num).toDouble(),
        system,
        map['zodiac'] as String,
      );
      houses[key] = EphemerisHouses(
        system: system,
        cusps: List<double>.unmodifiable(
          (map['cusps'] as List<dynamic>).map((v) => (v as num).toDouble()),
        ),
        ascendant: (map['ascendant'] as num).toDouble(),
        midheaven: (map['midheaven'] as num).toDouble(),
        armc: (map['armc'] as num).toDouble(),
        vertex: (map['vertex'] as num).toDouble(),
        equatorialAscendant:
            (map['equatorialAscendant'] as num).toDouble(),
      );
    }

    return RecordedEphemerisGateway._(info, positions, houses);
  }

  final EphemerisEngineInfo _engineInfo;
  final Map<String, EphemerisPosition> _positions;
  final Map<String, EphemerisHouses> _houses;

  @override
  Future<void> initialize() async {}

  @override
  EphemerisEngineInfo get engineInfo => _engineInfo;

  @override
  Future<EphemerisPosition> position(
    JulianDay julianDay,
    EphemerisBody body, {
    Zodiac zodiac = Zodiac.tropical,
  }) async {
    final key = _positionKey(julianDay.value, body, zodiac.id);
    final position = _positions[key];
    if (position == null) {
      throw EphemerisException(
        '記録されていない問い合わせです: $key\n'
        'integration_test/ephemeris_probe_test.dart を実機で実行して fixture を更新してください。',
      );
    }
    return position;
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
    final key = _housesKey(
      julianDay.value,
      latitude,
      longitude,
      system,
      zodiac.id,
    );
    final houses = _houses[key];
    if (houses == null) {
      throw EphemerisException('記録されていないハウス計算です: $key');
    }
    return houses;
  }

  /// 倍精度のゆらぎでキーが一致しなくなるのを防ぐため小数 9 桁で丸める。
  /// JD の 1e-9 日 ≒ 0.09 ミリ秒であり、天体位置に影響しない粒度。
  static String _fmt(double value) => value.toStringAsFixed(9);

  static String _positionKey(double jd, EphemerisBody body, String zodiac) =>
      '${_fmt(jd)}|${body.id}|$zodiac';

  static String _housesKey(
    double jd,
    double latitude,
    double longitude,
    HouseSystem system,
    String zodiac,
  ) =>
      '${_fmt(jd)}|${_fmt(latitude)}|${_fmt(longitude)}|${system.id}|$zodiac';
}
