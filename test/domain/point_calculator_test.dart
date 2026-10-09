/// PointCalculator と、全感受点を載せたチャートの検証。
///
/// fixture（実機プローブの実測値）を再生して、設定の切替が結果に出ること、
/// 使用した方式が保持されることを確認する。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/natal_chart_calculator.dart';
import 'package:horoscope/domain/calculation/point_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/asteroid_type.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/model/lunar_node_direction.dart';
import 'package:horoscope/domain/settings/house_system.dart';
import 'package:horoscope/domain/settings/lilith_type.dart';
import 'package:horoscope/domain/settings/lunar_node_type.dart';
import 'package:horoscope/domain/settings/part_of_fortune_formula.dart';

import '../support/recorded_ephemeris_gateway.dart';

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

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

  late NatalChartCalculator calculator;
  late BirthData birthData;

  setUp(() {
    calculator = NatalChartCalculator(
      gateway: RecordedEphemerisGateway.fromFile(_fixturePath),
    );
    birthData = buildReferenceBirthData();
  });

  group('計算対象の決定', () {
    test('設定に応じた天体だけを問い合わせる', () {
      final bodies = PointCalculator.bodiesFor(
        nodeType: LunarNodeType.trueNode,
        lilithType: LilithType.meanLilith,
      );

      // 主要 10 天体 + ノード 1 + Lilith 1 + Chiron + 小惑星 4 = 17
      expect(bodies, hasLength(17));
      expect(bodies, contains(EphemerisBody.trueNode));
      expect(bodies, contains(EphemerisBody.meanLilith));
      expect(bodies, contains(EphemerisBody.chiron));
    });

    test('選ばれていない方式は問い合わせない', () {
      // 使わない方式まで取得しても益がなく、fixture 再生では
      // 「記録に無い」例外を招くだけ。
      final bodies = PointCalculator.bodiesFor(
        nodeType: LunarNodeType.trueNode,
        lilithType: LilithType.meanLilith,
      );
      expect(bodies, isNot(contains(EphemerisBody.meanNode)));
      expect(bodies, isNot(contains(EphemerisBody.osculatingLilith)));
      expect(bodies, isNot(contains(EphemerisBody.interpolatedLilith)));
    });

    test('方式を変えると問い合わせ先が変わる', () {
      final mean = PointCalculator.bodiesFor(
        nodeType: LunarNodeType.meanNode,
        lilithType: LilithType.osculatingLilith,
      );
      expect(mean, contains(EphemerisBody.meanNode));
      expect(mean, contains(EphemerisBody.osculatingLilith));
      expect(mean, isNot(contains(EphemerisBody.trueNode)));
    });

    test('小惑星と Chiron は設定によらず常に計算する', () {
      // 表示するかどうかは別の状態。計算済みデータを捨てない。
      for (final nodeType in LunarNodeType.values) {
        final bodies = PointCalculator.bodiesFor(
          nodeType: nodeType,
          lilithType: LilithType.defaultType,
        );
        for (final type in AsteroidType.values) {
          expect(bodies, contains(type.body));
        }
        expect(bodies, contains(ChironPosition.body));
      }
    });
  });

  group('全感受点を載せたチャート', () {
    late HoroscopeChart chart;

    setUp(() async {
      chart = await calculator.calculate(birthData: birthData);
    });

    test('天体・アングル・ノード・Lilith・PoF・Chiron・小惑星がそろう', () {
      expect(chart.planets, hasLength(10));
      expect(chart.angles, hasLength(6));
      expect(chart.nodes, hasLength(2));
      expect(chart.lilith, isNotNull);
      expect(chart.partOfFortune, isNotNull);
      expect(chart.chiron, isNotNull);
      expect(chart.asteroids, hasLength(4));
    });

    test('points がすべてを含む', () {
      // 10 + 6 + 2 + 1 + 1 + 1 + 4 = 25
      expect(chart.points, hasLength(25));
      expect(
        chart.points.map((point) => point.id).toSet(),
        containsAll(<String>[
          'sun',
          'ascendant',
          'northNode',
          'southNode',
          'lilith',
          'partOfFortune',
          'chiron',
          'ceres',
        ]),
      );
    });

    test('内部 ID が重複しない', () {
      final ids = chart.points.map((point) => point.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('すべての感受点に在室ハウスがつく', () {
      for (final point in chart.points) {
        expect(point.house, isNotNull, reason: point.id);
        expect(point.house, inInclusiveRange(1, 12), reason: point.id);
      }
    });

    test('ノードは 180° 離れ、方式を保持する', () {
      final north = chart.nodes.firstWhere(
        (node) => node.direction == LunarNodeDirection.north,
      );
      final south = chart.nodes.firstWhere(
        (node) => node.direction == LunarNodeDirection.south,
      );

      expect(
        separationDegrees(north.longitude, south.longitude),
        closeTo(180.0, 1e-9),
      );
      expect(north.nodeType, LunarNodeType.defaultType);
      expect(south.nodeType, north.nodeType);
    });

    test('Part of Fortune がチャートの ASC・太陽・月から導かれる', () {
      final ascendant = chart.angleOf(AngleKind.ascendant)!.longitude;
      final sun = chart.planetOf(EphemerisBody.sun)!.longitude;
      final moon = chart.planetOf(EphemerisBody.moon)!.longitude;

      final expected = PartOfFortunePosition.from(
        formula: PartOfFortuneFormula.defaultFormula,
        ascendantLongitude: ascendant,
        sunLongitude: sun,
        moonLongitude: moon,
      );

      expect(chart.partOfFortune!.longitude, closeTo(expected.longitude, 1e-9));
      expect(chart.partOfFortune!.isDayChart, expected.isDayChart);
    });

    test('小惑星が 4 種そろい、重複しない', () {
      expect(
        chart.asteroids.map((asteroid) => asteroid.asteroidType).toSet(),
        AsteroidType.values.toSet(),
      );
    });

    test('在室ハウスの集計に新しい感受点も入る', () {
      final counted = <String>{};
      for (var house = 1; house <= 12; house++) {
        for (final point in chart.pointsInHouse(house)) {
          counted.add(point.id);
        }
      }
      expect(counted, hasLength(chart.points.length));
    });
  });

  group('設定の切替が結果に出る', () {
    test('ノードの方式を変えると値が変わり、方式が保持される', () async {
      final trueNode = await calculator.calculate(
        birthData: birthData,
        nodeType: LunarNodeType.trueNode,
      );
      final meanNode = await calculator.calculate(
        birthData: birthData,
        nodeType: LunarNodeType.meanNode,
      );

      final trueNorth = trueNode.nodes.first;
      final meanNorth = meanNode.nodes.first;

      expect(trueNorth.nodeType, LunarNodeType.trueNode);
      expect(meanNorth.nodeType, LunarNodeType.meanNode);
      expect(
        trueNorth.longitude,
        isNot(closeTo(meanNorth.longitude, 1e-9)),
        reason: '方式を変えても値が同じ',
      );
      // 両者の差は最大 2° 程度（astrology-reference skill）。
      expect(
        separationDegrees(trueNorth.longitude, meanNorth.longitude),
        lessThan(2.0),
      );
    });

    test('Lilith の方式を変えると値が変わり、方式が保持される', () async {
      final mean = await calculator.calculate(
        birthData: birthData,
        lilithType: LilithType.meanLilith,
      );
      final osculating = await calculator.calculate(
        birthData: birthData,
        lilithType: LilithType.osculatingLilith,
      );

      expect(mean.lilith!.type, LilithType.meanLilith);
      expect(osculating.lilith!.type, LilithType.osculatingLilith);
      expect(
        mean.lilith!.longitude,
        isNot(closeTo(osculating.lilith!.longitude, 1e-9)),
      );
      // 感受点としての ID は方式によらず同じ。
      expect(mean.lilith!.id, osculating.lilith!.id);
    });

    test('Part of Fortune の方式を変えても昼夜フラグは記録される', () async {
      for (final formula in PartOfFortuneFormula.values) {
        final chart = await calculator.calculate(
          birthData: birthData,
          partOfFortuneFormula: formula,
        );
        expect(chart.partOfFortune!.formula, formula);
        expect(chart.partOfFortune!.isDayChart, isA<bool>());
      }
    });

    test('ハウス方式を変えても感受点の黄経は変わらない', () async {
      // 変わるのは在室ハウスだけ。
      final placidus = await calculator.calculate(
        birthData: birthData,
        houseSystem: HouseSystem.placidus,
      );
      final wholeSign = await calculator.calculate(
        birthData: birthData,
        houseSystem: HouseSystem.wholeSign,
      );

      expect(
        placidus.lilith!.longitude,
        closeTo(wholeSign.lilith!.longitude, 1e-9),
      );
      expect(
        placidus.chiron!.longitude,
        closeTo(wholeSign.chiron!.longitude, 1e-9),
      );
    });
  });
}
