/// HouseCalculator の検証。
///
/// 幾何の検査には合成カスプを使う（天体位置ではなく、0°/360° 跨ぎを
/// 狙うために人工的に置いた角度）。実チャートでの検証には fixture を使う。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/house_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/house_cusp.dart';
import 'package:horoscope/domain/settings/house_system.dart';

import '../support/recorded_ephemeris_gateway.dart';

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';
const HouseCalculator calculator = HouseCalculator();

/// 合成カスプ。[start] から 30° ずつ等分する。
///
/// 天体位置ではなく、ハウス判定の幾何を試すためだけの人工データ。
List<HouseCusp> evenCuspsFrom(double start) {
  return List<HouseCusp>.generate(
    houseCount,
    (index) => HouseCusp(house: index + 1, longitude: start + index * 30.0),
    growable: false,
  );
}

void main() {
  group('在室判定（合成カスプ）', () {
    test('0° 起点なら黄経 30° ごとにハウスが変わる', () {
      final cusps = evenCuspsFrom(0.0);
      expect(calculator.houseOf(0.0, cusps), 1);
      expect(calculator.houseOf(29.9, cusps), 1);
      expect(calculator.houseOf(30.0, cusps), 2);
      expect(calculator.houseOf(359.9, cusps), 12);
    });

    test('カスプちょうどはそのカスプが始めるハウスに属する', () {
      final cusps = evenCuspsFrom(0.0);
      for (final cusp in cusps) {
        expect(
          calculator.houseOf(cusp.longitude, cusps),
          cusp.house,
          reason: '第${cusp.house}ハウスのカスプ上',
        );
      }
    });

    test('0°/360° を跨ぐハウスでも正しい', () {
      // 第 1 ハウスが 350° から始まり、20° で第 2 ハウスへ移る配置。
      // 素朴な大小比較（350 <= x < 20）では必ず破綻する。
      final cusps = evenCuspsFrom(350.0);

      expect(cusps.first.longitude, closeTo(350.0, 1e-9));
      expect(cusps[1].longitude, closeTo(20.0, 1e-9));

      expect(calculator.houseOf(350.0, cusps), 1);
      expect(calculator.houseOf(355.0, cusps), 1);
      expect(calculator.houseOf(0.0, cusps), 1); // 跨いだ先もまだ第 1
      expect(calculator.houseOf(19.9, cusps), 1);
      expect(calculator.houseOf(20.0, cusps), 2);
      expect(calculator.houseOf(349.9, cusps), 12);
    });

    test('どの起点でも全周がちょうど 12 ハウスに分かれる', () {
      for (final start in <double>[0.0, 15.0, 179.0, 350.0, 359.9]) {
        final cusps = evenCuspsFrom(start);
        final seen = <int>{};
        for (double longitude = 0.0; longitude < 360.0; longitude += 0.37) {
          final house = calculator.houseOf(longitude, cusps);
          expect(house, inInclusiveRange(1, 12));
          seen.add(house);
        }
        expect(seen, hasLength(12), reason: '起点 $start° で抜けたハウスがある');
      }
    });

    test('黄経は正規化される', () {
      final cusps = evenCuspsFrom(0.0);
      expect(calculator.houseOf(360.0 + 45.0, cusps), 2);
      expect(calculator.houseOf(-15.0, cusps), 12);
    });

    test('カスプが 12 件でなければ拒否される', () {
      final tooFew = evenCuspsFrom(0.0).sublist(0, 11);
      expect(() => calculator.houseOf(0.0, tooFew), throwsArgumentError);
    });
  });

  group('アングルの在室ハウス（D-02 / D-18）', () {
    final cusps = evenCuspsFrom(0.0);

    test('ASC と DSC はどのハウス方式でも定義値', () {
      for (final system in HouseSystem.values) {
        expect(
          calculator.houseOfAngle(
            kind: AngleKind.ascendant,
            // 在室判定なら第 12 ハウスになる黄経をあえて渡す。
            longitude: 359.9,
            cusps: cusps,
            system: system,
          ),
          1,
          reason: '${system.id} でも ASC は第 1 ハウス',
        );
        expect(
          calculator.houseOfAngle(
            kind: AngleKind.descendant,
            longitude: 179.9,
            cusps: cusps,
            system: system,
          ),
          7,
        );
      }
    });

    test('四分割方式では MC が第 10、IC が第 4', () {
      for (final system in HouseSystem.values.where((s) => s.isQuadrant)) {
        expect(
          calculator.houseOfAngle(
            kind: AngleKind.midheaven,
            longitude: 250.0, // 在室判定なら第 9 ハウス
            cusps: cusps,
            system: system,
          ),
          10,
          reason: '${system.id} は四分割方式',
        );
        expect(
          calculator.houseOfAngle(
            kind: AngleKind.ic,
            longitude: 70.0,
            cusps: cusps,
            system: system,
          ),
          4,
        );
      }
    });

    test('非四分割方式では MC / IC も在室判定を通す', () {
      for (final system in <HouseSystem>[
        HouseSystem.wholeSign,
        HouseSystem.equal,
      ]) {
        // 250° は 0° 起点の等分カスプでは第 9 ハウス。
        expect(
          calculator.houseOfAngle(
            kind: AngleKind.midheaven,
            longitude: 250.0,
            cusps: cusps,
            system: system,
          ),
          9,
          reason: '${system.id} では MC が第 10 とは限らない',
        );
        expect(
          calculator.houseOfAngle(
            kind: AngleKind.ic,
            longitude: 70.0,
            cusps: cusps,
            system: system,
          ),
          3,
        );
      }
    });

    test('Vertex と Anti-Vertex はどの方式でも在室判定', () {
      for (final system in HouseSystem.values) {
        expect(
          calculator.houseOfAngle(
            kind: AngleKind.vertex,
            longitude: 200.0,
            cusps: cusps,
            system: system,
          ),
          7,
        );
      }
    });

    test('四分割かどうかの分類', () {
      expect(HouseSystem.wholeSign.isQuadrant, isFalse);
      expect(HouseSystem.equal.isQuadrant, isFalse);
      for (final system in <HouseSystem>[
        HouseSystem.placidus,
        HouseSystem.koch,
        HouseSystem.campanus,
        HouseSystem.regiomontanus,
        HouseSystem.porphyry,
      ]) {
        expect(system.isQuadrant, isTrue, reason: '${system.id} は四分割方式');
      }
    });
  });

  group('実チャートでの検証（fixture）', () {
    late RecordedEphemerisGateway gateway;
    late JulianDay natalJd;

    setUpAll(TimeZoneService.ensureInitialized);

    setUp(() {
      gateway = RecordedEphemerisGateway.fromFile(_fixturePath);
      natalJd = JulianDay.fromUtc(
        TimeZoneService.resolve(
          zoneId: 'Asia/Tokyo',
          localWallClock: DateTime(1994, 2, 4, 20, 1),
        ).utc,
      );
    });

    Future<List<HouseCusp>> cuspsOf(HouseSystem system) async {
      final houses = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: system,
      );
      return calculator.cuspsFrom(houses);
    }

    test('カスプが 12 件に移し替えられ、番号が 1 始まりになる', () async {
      final cusps = await cuspsOf(HouseSystem.placidus);
      expect(cusps, hasLength(12));
      expect(cusps.map((cusp) => cusp.house).toList(), [
        for (var house = 1; house <= 12; house++) house,
      ]);
    });

    test('第 1 ハウスのカスプが ASC に一致する', () async {
      final houses = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.placidus,
      );
      final cusps = calculator.cuspsFrom(houses);
      expect(cusps.first.longitude, closeTo(houses.ascendant, 1e-9));
    });

    test('各カスプ上の点はそのハウスに入る', () async {
      for (final system in <HouseSystem>[
        HouseSystem.placidus,
        HouseSystem.wholeSign,
        HouseSystem.equal,
      ]) {
        final cusps = await cuspsOf(system);
        for (final cusp in cusps) {
          expect(
            calculator.houseOf(cusp.longitude, cusps),
            cusp.house,
            reason: '${system.id} 第${cusp.house}ハウスのカスプ',
          );
        }
      }
    });

    test('記録された全天体が 1〜12 のいずれかに入る', () async {
      final cusps = await cuspsOf(HouseSystem.placidus);
      for (final body in EphemerisBody.values) {
        final position = await gateway.position(natalJd, body);
        expect(
          calculator.houseOf(position.longitude, cusps),
          inInclusiveRange(1, 12),
          reason: body.id,
        );
      }
    });

    test('Placidus では MC の定義値と在室判定が一致する', () async {
      // D-18 の前提が実データで成り立つことの確認。
      // 四分割方式では MC が第 10 カスプそのものなので、
      // 在室判定を通しても第 10 ハウスになる。
      final houses = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.placidus,
      );
      final cusps = calculator.cuspsFrom(houses);

      expect(cusps[9].longitude, closeTo(houses.midheaven, 1e-9));
      expect(calculator.houseOf(houses.midheaven, cusps), 10);
      expect(
        calculator.houseOfAngle(
          kind: AngleKind.midheaven,
          longitude: houses.midheaven,
          cusps: cusps,
          system: HouseSystem.placidus,
        ),
        10,
      );
    });

    test('Whole Sign では MC が第 10 カスプと一致しない', () async {
      // D-18 を立てた理由そのもの。一致しないので定義値を固定できない。
      final houses = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.wholeSign,
      );
      final cusps = calculator.cuspsFrom(houses);

      final separation = separationDegrees(
        cusps[9].longitude,
        houses.midheaven,
      );
      expect(
        separation,
        greaterThan(1e-6),
        reason: 'Whole Sign の第 10 カスプが MC と一致してしまっている',
      );

      // 在室判定を通した結果が採用される。
      expect(
        calculator.houseOfAngle(
          kind: AngleKind.midheaven,
          longitude: houses.midheaven,
          cusps: cusps,
          system: HouseSystem.wholeSign,
        ),
        calculator.houseOf(houses.midheaven, cusps),
      );
    });

    test('Whole Sign のカスプはサイン境界に乗る', () async {
      final cusps = await cuspsOf(HouseSystem.wholeSign);
      for (final cusp in cusps) {
        expect(cusp.degreeInSign, closeTo(0.0, 1e-9), reason: '第${cusp.house}');
      }
    });
  });
}
