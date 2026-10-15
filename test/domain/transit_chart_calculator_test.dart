/// TransitChartCalculator の検証。
///
/// fixture（実機プローブの実測値）には基準チャートのネイタルに加えて
/// **トランジットの瞬間**（`reference.transitLocal`）も記録してある。
/// それを再生して、対象日時のチャートが組み立てられることを確認する。
///
/// 期待値に天体位置の数値は書かない。fixture の値との一致と、
/// 定義から導ける関係（DSC = ASC + 180° など）だけを検査する。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/house_calculator.dart';
import 'package:horoscope/domain/calculation/natal_chart_calculator.dart';
import 'package:horoscope/domain/calculation/point_calculator.dart';
import 'package:horoscope/domain/calculation/transit_chart_calculator.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_gateway.dart';
import 'package:horoscope/domain/settings/house_system.dart';
import 'package:horoscope/domain/settings/orb_profile.dart';

import '../support/recorded_ephemeris_gateway.dart';
import 'natal_chart_calculator_test.dart' show buildReferenceBirthData;

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

/// fixture の `reference` ブロック。**値はここからしか取らない。**
Map<String, dynamic> _reference() {
  final json =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  return json['reference'] as Map<String, dynamic>;
}

/// fixture に記録されたトランジットの瞬間（UTC）。
DateTime _referenceTransitUtc() {
  final reference = _reference();
  return TimeZoneService.resolve(
    zoneId: reference['zoneId'] as String,
    localWallClock: DateTime.parse(reference['transitLocal'] as String),
  ).utc;
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late RecordedEphemerisGateway gateway;
  late TransitChartCalculator calculator;
  late BirthData birthData;
  late DateTime targetUtc;

  setUp(() {
    gateway = RecordedEphemerisGateway.fromFile(_fixturePath);
    calculator = TransitChartCalculator(gateway: gateway);
    birthData = buildReferenceBirthData();
    targetUtc = _referenceTransitUtc();
  });

  group('対象日時の扱い', () {
    test('UTC の対象日時が fixture と同じユリウス日になる', () {
      expect(
        JulianDay.fromUtc(targetUtc).value,
        closeTo(_reference()['transitJulianDay'] as double, 1e-9),
      );
    });

    test('ローカル時刻の DateTime は受け付けない', () {
      // 端末のタイムゾーンでずれた瞬間を黙って計算しない。
      expect(
        () => calculator.calculate(
          birthData: birthData,
          targetUtc: DateTime(2026, 9, 6, 21),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('fixture に無い日時を問い合わせると例外になる', () {
      // 近似値を黙って返さない設計。
      expect(
        () => calculator.calculate(
          birthData: birthData,
          targetUtc: targetUtc.add(const Duration(hours: 1)),
        ),
        throwsA(isA<Object>()),
      );
    });
  });

  group('組み立てたチャート', () {
    late HoroscopeChart chart;

    setUp(() async {
      chart = await calculator.calculate(
        birthData: birthData,
        targetUtc: targetUtc,
      );
    });

    test('トランジットとして組み立てられる', () {
      expect(chart.chartType, ChartType.transit);
      expect(chart.progressedDateTime, isNull);
      expect(chart.birthData, birthData);
    });

    test('対象日時を UTC で保持し、ユリウス日と整合する', () {
      expect(chart.targetDateTime, targetUtc);
      expect(chart.targetDateTime!.isUtc, isTrue);
      expect(
        chart.julianDay.value,
        closeTo(JulianDay.fromUtc(targetUtc).value, 1e-9),
      );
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

    test('ハウスが 12 本そろい、アングルが定義どおり対向する', () {
      expect(chart.cusps, hasLength(12));

      final ascendant = chart.angleOf(AngleKind.ascendant)!;
      final descendant = chart.angleOf(AngleKind.descendant)!;
      final midheaven = chart.angleOf(AngleKind.midheaven)!;
      final imumCoeli = chart.angleOf(AngleKind.ic)!;

      expect(
        normalizeDegrees(descendant.longitude - ascendant.longitude),
        closeTo(180.0, 1e-9),
      );
      expect(
        normalizeDegrees(imumCoeli.longitude - midheaven.longitude),
        closeTo(180.0, 1e-9),
      );
    });

    test('同一チャート内のアスペクトが入り、クロスチャートは空', () {
      // クロスチャートアスペクトは 2 枚のチャートを渡す別の計算器の仕事。
      expect(chart.aspects, isNotEmpty);
      expect(chart.crossChartAspects, isEmpty);
      expect(
        chart.aspects.every(
          (aspect) =>
              aspect.from.chartType == ChartType.transit &&
              aspect.to.chartType == ChartType.transit,
        ),
        isTrue,
      );
    });
  });

  group('ネイタルとの関係', () {
    test('ハウスの基準地点は出生情報の緯度・経度', () {
      // fixture は基準地点のハウスしか持たない。別の地点を渡すと引けない
      // ので、出生地で分割していることがここで固定される。
      final elsewhere = birthData.copyWith(latitude: 0.0, longitude: 0.0);
      expect(
        () => calculator.calculate(birthData: elsewhere, targetUtc: targetUtc),
        throwsA(isA<Object>()),
      );
    });

    test('ネイタルを渡すとクロスチャートアスペクトが載る', () async {
      final natal = await NatalChartCalculator(
        gateway: gateway,
      ).calculate(birthData: birthData);
      final transit = await calculator.calculate(
        birthData: birthData,
        targetUtc: targetUtc,
        natalChart: natal,
      );

      expect(transit.crossChartAspects, isNotEmpty);
      // 同一チャート内のぶんは混ざらない。
      expect(transit.aspects.every((aspect) => !aspect.isCrossChart), isTrue);
      // from がネイタル、to がトランジット。チャート上の内外と同じ向き。
      expect(
        transit.crossChartAspects.every(
          (aspect) =>
              aspect.isCrossChart &&
              aspect.from.chartType == ChartType.natal &&
              aspect.to.chartType == ChartType.transit,
        ),
        isTrue,
      );
    });

    test('ネイタルを渡さなければクロスチャートは空', () async {
      final transit = await calculator.calculate(
        birthData: birthData,
        targetUtc: targetUtc,
      );

      expect(transit.crossChartAspects, isEmpty);
      expect(transit.aspects, isNotEmpty);
    });

    test('クロスチャートアスペクトの分離角が両チャートの黄経と整合する', () async {
      final natal = await NatalChartCalculator(
        gateway: gateway,
      ).calculate(birthData: birthData);
      final transit = await calculator.calculate(
        birthData: birthData,
        targetUtc: targetUtc,
        natalChart: natal,
      );

      for (final aspect in transit.crossChartAspects) {
        final from = natal.pointById(aspect.from.pointId)!;
        final to = transit.pointById(aspect.to.pointId)!;
        expect(
          aspect.actualSeparation,
          closeTo(separationDegrees(from.longitude, to.longitude), 1e-9),
          reason: '${aspect.from.pointId} → ${aspect.to.pointId}',
        );
        // オーブ境界は含む（`<=`）。
        expect(
          aspect.orb,
          lessThanOrEqualTo(OrbProfile.transitDefaults().orbFor(aspect.type)),
          reason: aspect.type.id,
        );
      }
    });

    test('トランジットチャートを natalChart として渡すと例外', () async {
      final transit = await calculator.calculate(
        birthData: birthData,
        targetUtc: targetUtc,
      );

      expect(
        () => calculator.calculate(
          birthData: birthData,
          targetUtc: targetUtc,
          natalChart: transit,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('別人のネイタルを渡すと例外', () async {
      final natal = await NatalChartCalculator(
        gateway: gateway,
      ).calculate(birthData: birthData);

      // 重ねたアスペクトが何の情報なのか分からなくなるので通さない。
      expect(
        () => calculator.calculate(
          birthData: birthData.copyWith(id: 'other', name: '別の人'),
          targetUtc: targetUtc,
          natalChart: natal,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('同じ出生情報でもネイタルとは別の瞬間になる', () async {
      final natal = await NatalChartCalculator(
        gateway: gateway,
      ).calculate(birthData: birthData);
      final transit = await calculator.calculate(
        birthData: birthData,
        targetUtc: targetUtc,
      );

      expect(transit.julianDay.value, greaterThan(natal.julianDay.value));
      // 32 年離れた 2 つの瞬間なので、太陽の黄経が一致することはない。
      expect(
        transit.planets.first.longitude,
        isNot(closeTo(natal.planets.first.longitude, 1e-6)),
      );
      // 計算結果は互いに影響しない。
      expect(natal.chartType, ChartType.natal);
      expect(natal.targetDateTime, isNull);
    });
  });

  group('在室ハウスの基準（D-22）', () {
    late HoroscopeChart natal;
    late HoroscopeChart transit;
    const HouseCalculator houses = HouseCalculator();

    setUp(() async {
      natal = await NatalChartCalculator(
        gateway: gateway,
      ).calculate(birthData: birthData);
      transit = await calculator.calculate(
        birthData: birthData,
        targetUtc: targetUtc,
        natalChart: natal,
      );
    });

    test('ネイタルを基準として記録される', () {
      expect(transit.houseReference, ChartType.natal);
      // ネイタル自身は自分のカスプで判定したまま。
      expect(natal.houseReference, ChartType.natal);
    });

    test('すべての点がネイタルのカスプで判定されている', () {
      for (final point in transit.points) {
        expect(
          point.house,
          houses.houseOf(point.longitude, natal.cusps),
          reason: '${point.id} がネイタルのハウスで判定されていない',
        );
      }
    });

    test('トランジット自身のカスプで判定した番号とは違う', () {
      // fixture の瞬間ではネイタル ASC とトランジット ASC が離れているので、
      // 2 つの基準は必ず食い違う。食い違わないなら基準が効いていない。
      final differing = transit.points.where(
        (point) =>
            point.house != houses.houseOf(point.longitude, transit.cusps),
      );
      expect(differing, isNotEmpty);
    });

    test('トランジット自身のカスプは計算結果として残る', () {
      // 表示に使っていないだけで捨てない（CLAUDE.md）。
      // 第 1 ハウスのカスプ = そのチャートの ASC。
      expect(
        transit.cusps.first.longitude,
        closeTo(transit.angleOf(AngleKind.ascendant)!.longitude, 1e-9),
      );
      expect(
        transit.cusps.first.longitude,
        isNot(closeTo(natal.cusps.first.longitude, 1e-6)),
      );
    });

    test('ASC は定義上の第 1 ハウスにならない', () {
      // 「ASC は第 1 ハウスの起点」は自分のチャートの中の話（D-02）。
      // ネイタルのハウスへ重ねたトランジットの ASC はどこにでも来る。
      final ascendant = transit.angleOf(AngleKind.ascendant)!;
      expect(ascendant.house, houses.houseOf(ascendant.longitude, natal.cusps));
      expect(natal.angleOf(AngleKind.ascendant)!.house, 1);
    });

    test('MC も同じくネイタルのハウスで判定する', () {
      final midheaven = transit.angleOf(AngleKind.midheaven)!;
      expect(midheaven.house, houses.houseOf(midheaven.longitude, natal.cusps));
      expect(natal.angleOf(AngleKind.midheaven)!.house, 10);
    });

    test('ネイタルを渡さなければ自分自身のカスプで判定する', () async {
      final standalone = await calculator.calculate(
        birthData: birthData,
        targetUtc: targetUtc,
      );

      expect(standalone.houseReference, ChartType.transit);
      for (final point in standalone.points) {
        expect(
          point.house,
          houses.houseOf(point.longitude, standalone.cusps),
          reason: '${point.id} が自分のカスプで判定されていない',
        );
      }
      // 単独なら ASC は定義どおり第 1 ハウス。
      expect(standalone.angleOf(AngleKind.ascendant)!.house, 1);
    });
  });
}
