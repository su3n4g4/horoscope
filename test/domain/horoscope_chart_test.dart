/// HoroscopeChart の検証。
///
/// 使う角度はすべて構造を試すための人工値で、天体位置の実測値ではない。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_gateway.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/model/house_cusp.dart';
import 'package:horoscope/domain/settings/house_system.dart';

BirthData buildBirthData() => BirthData(
  id: 'self',
  name: 'りょうこ',
  localWallClock: DateTime(1994, 2, 4, 20, 1),
  timeZoneId: 'Asia/Tokyo',
  placeName: 'Sendai (Miyagi)',
  latitude: 38.25,
  longitude: 140.88333333333333,
);

JulianDay buildJulianDay() => JulianDay.fromUtc(
  TimeZoneService.resolve(
    zoneId: 'Asia/Tokyo',
    localWallClock: DateTime(1994, 2, 4, 20, 1),
  ).utc,
);

/// 30° 等分の人工カスプ。
List<HouseCusp> buildCusps() => List<HouseCusp>.generate(
  houseCount,
  (index) => HouseCusp(house: index + 1, longitude: index * 30.0),
  growable: false,
);

PlanetPosition buildPlanet(
  EphemerisBody body, {
  double longitude = 15.0,
  int? house = 1,
}) => PlanetPosition(
  body: body,
  longitude: longitude,
  latitude: 0.0,
  distanceAu: 1.0,
  longitudeSpeedPerDay: 1.0,
  house: house,
);

HoroscopeChart buildChart({
  ChartType chartType = ChartType.natal,
  List<PlanetPosition>? planets,
  List<AnglePosition>? angles,
  List<HouseCusp>? cusps,
  HouseSystem houseSystem = HouseSystem.placidus,
  DateTime? targetDateTime,
  DateTime? progressedDateTime,
  ChartType? houseReference,
}) {
  return HoroscopeChart(
    chartType: chartType,
    birthData: buildBirthData(),
    julianDay: buildJulianDay(),
    planets:
        planets ??
        <PlanetPosition>[
          buildPlanet(EphemerisBody.sun, longitude: 15.0, house: 1),
          buildPlanet(EphemerisBody.moon, longitude: 45.0, house: 2),
        ],
    angles:
        angles ??
        <AnglePosition>[
          AnglePosition(kind: AngleKind.ascendant, longitude: 0.0),
          AnglePosition(kind: AngleKind.midheaven, longitude: 270.0, house: 10),
        ],
    cusps: cusps ?? buildCusps(),
    houseSystem: houseSystem,
    targetDateTime: targetDateTime,
    progressedDateTime: progressedDateTime,
    houseReference: houseReference,
  );
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  group('構築', () {
    test('ネイタルを組み立てられる', () {
      final chart = buildChart();
      expect(chart.chartType, ChartType.natal);
      expect(chart.planets, hasLength(2));
      expect(chart.angles, hasLength(2));
      expect(chart.cusps, hasLength(12));
    });

    test('計算設定が同梱される', () {
      // 設定を外から参照しに行かない。数値と一緒に持ち歩く。
      final chart = buildChart(houseSystem: HouseSystem.wholeSign);
      expect(chart.houseSystem, HouseSystem.wholeSign);
      expect(chart.zodiac, Zodiac.tropical);
    });

    test('出生情報とユリウス日を保持する', () {
      final chart = buildChart();
      expect(chart.birthData.id, 'self');
      expect(chart.julianDay.value, closeTo(2449387.959027778, 1e-9));
    });
  });

  group('対象日時の整合', () {
    test('ネイタルは対象日時を持たない', () {
      expect(buildChart().targetDateTime, isNull);
    });

    test('ネイタルに対象日時を渡すと拒否される', () {
      expect(
        () => buildChart(targetDateTime: DateTime.utc(2026, 9, 6, 12)),
        throwsArgumentError,
      );
    });

    test('トランジットとプログレスには対象日時が要る', () {
      expect(
        () => buildChart(chartType: ChartType.transit),
        throwsArgumentError,
      );
      expect(
        () => buildChart(chartType: ChartType.progressed),
        throwsArgumentError,
      );
    });

    test('対象日時は UTC でなければならない', () {
      expect(
        () => buildChart(
          chartType: ChartType.transit,
          targetDateTime: DateTime(2026, 9, 6, 21),
        ),
        throwsArgumentError,
      );
    });

    test('progressed date は progressed のときだけ持てる', () {
      expect(
        () => buildChart(
          chartType: ChartType.transit,
          targetDateTime: DateTime.utc(2026, 9, 6, 12),
          progressedDateTime: DateTime.utc(1994, 2, 5, 11),
        ),
        throwsArgumentError,
      );

      final progressed = buildChart(
        chartType: ChartType.progressed,
        targetDateTime: DateTime.utc(2026, 9, 6, 12),
        progressedDateTime: DateTime.utc(1994, 2, 5, 11),
      );
      expect(progressed.progressedDateTime, DateTime.utc(1994, 2, 5, 11));
    });
  });

  group('カスプの検証', () {
    test('12 件でなければ拒否される', () {
      expect(
        () => buildChart(cusps: buildCusps().sublist(0, 11)),
        throwsArgumentError,
      );
    });

    test('第 1 ハウスから順に並んでいなければ拒否される', () {
      final shuffled = buildCusps().reversed.toList();
      expect(() => buildChart(cusps: shuffled), throwsArgumentError);
    });
  });

  group('ハウス分割を持たないチャート（D-14 / D-24）', () {
    HoroscopeChart buildProgressed({
      List<HouseCusp>? cusps,
      ChartType? houseReference = ChartType.natal,
    }) => buildChart(
      chartType: ChartType.progressed,
      targetDateTime: DateTime.utc(2026, 10, 17, 3),
      progressedDateTime: DateTime.utc(1994, 3, 9, 11, 1),
      angles: const <AnglePosition>[],
      cusps: cusps ?? const <HouseCusp>[],
      houseReference: houseReference,
    );

    test('progressed はカスプが空でよい', () {
      final chart = buildProgressed();

      expect(chart.cusps, isEmpty);
      expect(chart.hasOwnHouses, isFalse);
      expect(chart.houseReference, ChartType.natal);
    });

    test('カスプを持つチャートは hasOwnHouses が真', () {
      expect(buildChart().hasOwnHouses, isTrue);
      expect(buildProgressed(cusps: buildCusps()).hasOwnHouses, isTrue);
    });

    test('持たないカスプを引こうとすると例外', () {
      // 黙って別のチャートのカスプを返さない。
      expect(() => buildProgressed().cuspOf(1), throwsStateError);
    });

    test('ネイタルはカスプが空でも拒否される', () {
      // ネイタルは常に自分自身のハウス分割を持つ。
      expect(() => buildChart(cusps: const <HouseCusp>[]), throwsArgumentError);
    });

    test('基準が無いままカスプを空にはできない', () {
      // 在室ハウスの借り先が無いのに house を埋めると、
      // 何のハウス番号なのか分からないものが残る。
      expect(() => buildProgressed(houseReference: null), throwsArgumentError);
    });

    test('アスペクトを詰め直してもカスプの状態は変わらない', () {
      final chart = buildProgressed().withAspects();

      expect(chart.cusps, isEmpty);
      expect(chart.houseReference, ChartType.natal);
    });
  });

  group('在室判定の基準（D-22）', () {
    test('既定では自分自身のカスプ', () {
      expect(buildChart().houseReference, ChartType.natal);
      expect(
        buildChart(
          chartType: ChartType.transit,
          targetDateTime: DateTime.utc(2026, 9, 6, 12),
        ).houseReference,
        ChartType.transit,
      );
    });

    test('トランジットはネイタルを基準にできる', () {
      final chart = buildChart(
        chartType: ChartType.transit,
        targetDateTime: DateTime.utc(2026, 9, 6, 12),
        houseReference: ChartType.natal,
      );
      expect(chart.houseReference, ChartType.natal);
      // アスペクトを詰め直しても基準は失われない。
      expect(chart.withAspects().houseReference, ChartType.natal);
    });

    test('ネイタルが他のチャートを基準にするのは拒否される', () {
      // 重ねて読むのはトランジット・プログレスの側。逆向きは取り違え。
      expect(
        () => buildChart(houseReference: ChartType.transit),
        throwsArgumentError,
      );
    });

    test('ネイタル以外を基準にするのは拒否される', () {
      expect(
        () => buildChart(
          chartType: ChartType.transit,
          targetDateTime: DateTime.utc(2026, 9, 6, 12),
          houseReference: ChartType.progressed,
        ),
        throwsArgumentError,
      );
    });
  });

  group('重複の検証', () {
    test('同じ天体が 2 件あると拒否される', () {
      expect(
        () => buildChart(
          planets: <PlanetPosition>[
            buildPlanet(EphemerisBody.sun),
            buildPlanet(EphemerisBody.sun, longitude: 100.0),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('同じアングルが 2 件あると拒否される', () {
      expect(
        () => buildChart(
          angles: <AnglePosition>[
            AnglePosition(kind: AngleKind.ascendant, longitude: 0.0),
            AnglePosition(kind: AngleKind.ascendant, longitude: 10.0),
          ],
        ),
        throwsArgumentError,
      );
    });
  });

  group('感受点の取り出し', () {
    test('points は天体とアングルをまとめたもの', () {
      final chart = buildChart();
      expect(chart.points, hasLength(4));
      expect(chart.points.map((point) => point.id).toSet(), {
        'sun',
        'moon',
        'ascendant',
        'midheaven',
      });
    });

    test('内部 ID で引ける', () {
      final chart = buildChart();
      expect(chart.pointById('sun'), isA<PlanetPosition>());
      expect(chart.pointById('ascendant'), isA<AnglePosition>());
      expect(chart.pointById('pluto'), isNull);
    });

    test('天体とアングルを型のまま引ける', () {
      final chart = buildChart();
      expect(
        chart.planetOf(EphemerisBody.moon)?.longitude,
        closeTo(45.0, 1e-9),
      );
      expect(chart.planetOf(EphemerisBody.pluto), isNull);
      expect(chart.angleOf(AngleKind.midheaven)?.house, 10);
      expect(chart.angleOf(AngleKind.vertex), isNull);
    });

    test('ハウス番号でカスプを引ける', () {
      final chart = buildChart();
      expect(chart.cuspOf(1).longitude, closeTo(0.0, 1e-9));
      expect(chart.cuspOf(12).longitude, closeTo(330.0, 1e-9));
      expect(() => chart.cuspOf(0), throwsArgumentError);
      expect(() => chart.cuspOf(13), throwsArgumentError);
    });

    test('在室している感受点を引ける', () {
      final chart = buildChart();
      // 太陽と ASC が第 1 ハウス。
      expect(chart.pointsInHouse(1).map((point) => point.id).toSet(), {
        'sun',
        'ascendant',
      });
      expect(chart.pointsInHouse(2).map((point) => point.id).toSet(), {'moon'});
      expect(chart.pointsInHouse(5), isEmpty);
      expect(() => chart.pointsInHouse(13), throwsArgumentError);
    });
  });
}
