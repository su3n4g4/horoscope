/// NatalChartCalculator の検証。
///
/// Phase 1 の完了条件そのもの。fixture（実機プローブの実測値）を再生して、
/// 基準チャートのネイタルが組み立てられることを確認する。
///
/// 期待値に天体位置の数値は書かない。fixture の値との一致と、
/// 定義から導ける関係（DSC = ASC + 180° など）だけを検査する。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/house_calculator.dart';
import 'package:horoscope/domain/calculation/natal_chart_calculator.dart';
import 'package:horoscope/domain/calculation/point_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_gateway.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/settings/house_system.dart';

import '../support/recorded_ephemeris_gateway.dart';

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

/// 基準チャートと同じ出生情報。fixture・外部照合と揃えてある。
BirthData buildReferenceBirthData() => BirthData(
      id: 'self',
      name: 'りょうこ',
      localWallClock: DateTime(1994, 2, 4, 20, 1),
      timeZoneId: 'Asia/Tokyo',
      placeName: 'Sendai (Miyagi)',
      latitude: 38.25,
      longitude: 140.88333333333333,
    );

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late RecordedEphemerisGateway gateway;
  late NatalChartCalculator calculator;
  late BirthData birthData;

  setUp(() {
    gateway = RecordedEphemerisGateway.fromFile(_fixturePath);
    calculator = NatalChartCalculator(gateway: gateway);
    birthData = buildReferenceBirthData();
  });

  group('時刻の流れ', () {
    test('壁時計時刻から fixture と同じユリウス日になる', () {
      // 出生地の IANA タイムゾーンで解決する。端末 TZ には依存しない。
      final julianDay = calculator.julianDayOf(birthData);
      expect(julianDay.value, closeTo(2449387.959027778, 1e-9));
    });

    test('fixture に無い日時を問い合わせると例外になる', () async {
      // 近似値を黙って返さない設計。別の出生時刻では fixture を引けない。
      final other = birthData.copyWith(
        localWallClock: DateTime(1994, 2, 4, 20, 2),
      );
      expect(
        () => calculator.calculate(birthData: other),
        throwsA(isA<Object>()),
      );
    });
  });

  group('組み立てたチャート', () {
    late HoroscopeChart chart;

    setUp(() async {
      chart = await calculator.calculate(birthData: birthData);
    });

    test('ネイタルとして組み立てられる', () {
      expect(chart.chartType, ChartType.natal);
      expect(chart.targetDateTime, isNull);
      expect(chart.progressedDateTime, isNull);
      expect(chart.birthData, birthData);
    });

    test('計算設定が同梱される', () {
      expect(chart.houseSystem, HouseSystem.placidus);
      expect(chart.zodiac, Zodiac.tropical);
    });

    test('主要 10 天体がそろい、宣言順に並ぶ', () {
      expect(chart.planets, hasLength(10));
      expect(
        chart.planets.map((planet) => planet.body).toList(),
        PointCalculator.majorPlanets,
      );
      expect(chart.planets.first.body, EphemerisBody.sun);
      expect(chart.planets.last.body, EphemerisBody.pluto);
    });

    test('天体の黄経が fixture の実測値と一致する', () async {
      for (final planet in chart.planets) {
        final recorded = await gateway.position(chart.julianDay, planet.body);
        expect(
          planet.longitude,
          closeTo(recorded.longitude, 1e-9),
          reason: planet.body.id,
        );
        expect(planet.isRetrograde, recorded.isRetrograde);
      }
    });

    test('全天体に在室ハウスがつく', () {
      for (final planet in chart.planets) {
        expect(planet.house, isNotNull, reason: planet.body.id);
        expect(planet.house, inInclusiveRange(1, 12), reason: planet.body.id);
      }
    });

    test('サインとサイン内度数が黄経から導出される', () {
      for (final planet in chart.planets) {
        expect(planet.degreeInSign, inInclusiveRange(0.0, 30.0));
        expect(
          planet.sign.startLongitude + planet.degreeInSign,
          closeTo(planet.longitude, 1e-9),
        );
      }
    });

    test('カスプが 12 件あり、第 1 カスプが ASC に一致する', () {
      expect(chart.cusps, hasLength(12));
      final ascendant = chart.angleOf(AngleKind.ascendant)!;
      expect(chart.cuspOf(1).longitude, closeTo(ascendant.longitude, 1e-9));
    });
  });

  group('アングル', () {
    late HoroscopeChart chart;

    setUp(() async {
      chart = await calculator.calculate(birthData: birthData);
    });

    test('6 アングルすべてがそろう', () {
      expect(chart.angles, hasLength(6));
      expect(
        chart.angles.map((angle) => angle.kind).toSet(),
        AngleKind.values.toSet(),
      );
    });

    test('Vertex は ASC とは別の点', () {
      // 西の地平線と黄道の交点であって、ASC の反対ではない。
      final ascendant = chart.angleOf(AngleKind.ascendant)!;
      final vertex = chart.angleOf(AngleKind.vertex)!;

      expect(
        separationDegrees(ascendant.longitude, vertex.longitude),
        greaterThan(1e-6),
      );
      expect(
        separationDegrees(ascendant.longitude, vertex.longitude),
        isNot(closeTo(180.0, 1e-6)),
        reason: 'Vertex が DSC と同じ位置になっている',
      );
    });

    test('Vertex と Anti-Vertex が 180° 離れる', () {
      final vertex = chart.angleOf(AngleKind.vertex)!;
      final antiVertex = chart.angleOf(AngleKind.antiVertex)!;

      expect(
        separationDegrees(vertex.longitude, antiVertex.longitude),
        closeTo(180.0, 1e-9),
      );
      expect(vertex.isDerived, isFalse);
      expect(antiVertex.isDerived, isTrue);
    });

    test('Vertex と Anti-Vertex は在室判定でハウスが決まる', () {
      // 定義上のハウスを持たないので、他の感受点と同じ判定を通す。
      const houseCalculator = HouseCalculator();
      for (final kind in <AngleKind>[AngleKind.vertex, AngleKind.antiVertex]) {
        final angle = chart.angleOf(kind)!;
        expect(
          angle.house,
          houseCalculator.houseOf(angle.longitude, chart.cusps),
          reason: kind.id,
        );
      }
    });

    test('Vertex が fixture の実測値と一致する', () async {
      final houses = await gateway.houses(
        chart.julianDay,
        latitude: birthData.latitude,
        longitude: birthData.longitude,
        system: HouseSystem.placidus,
      );
      expect(
        chart.angleOf(AngleKind.vertex)!.longitude,
        closeTo(houses.vertex, 1e-9),
      );
    });

    test('DSC と IC は導出点として印がつく', () {
      expect(chart.angleOf(AngleKind.ascendant)!.isDerived, isFalse);
      expect(chart.angleOf(AngleKind.midheaven)!.isDerived, isFalse);
      expect(chart.angleOf(AngleKind.descendant)!.isDerived, isTrue);
      expect(chart.angleOf(AngleKind.ic)!.isDerived, isTrue);
    });

    test('対向アングルがちょうど 180° 離れる', () {
      final ascendant = chart.angleOf(AngleKind.ascendant)!;
      final descendant = chart.angleOf(AngleKind.descendant)!;
      final midheaven = chart.angleOf(AngleKind.midheaven)!;
      final ic = chart.angleOf(AngleKind.ic)!;

      expect(
        separationDegrees(ascendant.longitude, descendant.longitude),
        closeTo(180.0, 1e-9),
      );
      expect(
        separationDegrees(midheaven.longitude, ic.longitude),
        closeTo(180.0, 1e-9),
      );
    });

    test('ASC と MC が fixture の実測値と一致する', () async {
      final houses = await gateway.houses(
        chart.julianDay,
        latitude: birthData.latitude,
        longitude: birthData.longitude,
        system: HouseSystem.placidus,
      );
      expect(
        chart.angleOf(AngleKind.ascendant)!.longitude,
        closeTo(houses.ascendant, 1e-9),
      );
      expect(
        chart.angleOf(AngleKind.midheaven)!.longitude,
        closeTo(houses.midheaven, 1e-9),
      );
    });

    test('Placidus では ASC=1 / DSC=7 / MC=10 / IC=4', () {
      expect(chart.angleOf(AngleKind.ascendant)!.house, 1);
      expect(chart.angleOf(AngleKind.descendant)!.house, 7);
      expect(chart.angleOf(AngleKind.midheaven)!.house, 10);
      expect(chart.angleOf(AngleKind.ic)!.house, 4);
    });
  });

  group('ハウス方式の切替', () {
    test('方式を変えると中間カスプが変わり、ASC は変わらない', () async {
      final placidus = await calculator.calculate(
        birthData: birthData,
        houseSystem: HouseSystem.placidus,
      );
      final wholeSign = await calculator.calculate(
        birthData: birthData,
        houseSystem: HouseSystem.wholeSign,
      );

      expect(
        placidus.angleOf(AngleKind.ascendant)!.longitude,
        closeTo(wholeSign.angleOf(AngleKind.ascendant)!.longitude, 1e-9),
      );
      expect(
        placidus.cuspOf(2).longitude,
        isNot(closeTo(wholeSign.cuspOf(2).longitude, 1e-6)),
      );
    });

    test('Whole Sign では ASC / DSC だけ定義値、MC / IC は在室判定', () async {
      // docs/decisions.md の D-18。
      final chart = await calculator.calculate(
        birthData: birthData,
        houseSystem: HouseSystem.wholeSign,
      );

      expect(chart.angleOf(AngleKind.ascendant)!.house, 1);
      expect(chart.angleOf(AngleKind.descendant)!.house, 7);

      // MC / IC は定義値を使わず在室判定を通す。
      //
      // 判定結果がたまたま 10 / 4 になることはある（MC が第 10 カスプと
      // 一致しなくても、第 10 ハウスの範囲内に落ちることはある）。
      // なので「10 / 4 と違う」ではなく「在室判定の結果と一致する」を見る。
      const houseCalculator = HouseCalculator();
      final midheaven = chart.angleOf(AngleKind.midheaven)!;
      final ic = chart.angleOf(AngleKind.ic)!;

      expect(
        midheaven.house,
        houseCalculator.houseOf(midheaven.longitude, chart.cusps),
      );
      expect(ic.house, houseCalculator.houseOf(ic.longitude, chart.cusps));

      // Whole Sign では第 10 カスプが MC と一致しない（D-18 を立てた理由）。
      expect(
        separationDegrees(chart.cuspOf(10).longitude, midheaven.longitude),
        greaterThan(1e-6),
      );
    });

    test('Whole Sign のカスプはサイン境界に乗る', () async {
      final chart = await calculator.calculate(
        birthData: birthData,
        houseSystem: HouseSystem.wholeSign,
      );
      for (final cusp in chart.cusps) {
        expect(cusp.degreeInSign, closeTo(0.0, 1e-9));
      }
    });

    test('在室ハウスが方式によって変わりうる', () async {
      final placidus = await calculator.calculate(
        birthData: birthData,
        houseSystem: HouseSystem.placidus,
      );
      final wholeSign = await calculator.calculate(
        birthData: birthData,
        houseSystem: HouseSystem.wholeSign,
      );

      // どちらも全天体にハウスがつくこと（値の一致は要求しない）。
      for (final chart in <HoroscopeChart>[placidus, wholeSign]) {
        for (final planet in chart.planets) {
          expect(planet.house, inInclusiveRange(1, 12));
        }
      }
    });
  });
}
