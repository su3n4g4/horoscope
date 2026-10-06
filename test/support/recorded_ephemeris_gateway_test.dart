/// 実機で採取した fixture をホスト側で再生できることを検証する。
///
/// このテストが通ることが、2 層テスト戦略が機能している証拠になる。
/// 期待値は fixture の値そのものではなく、天文学的事実から導ける制約で書く
/// （数値を手で書かないため）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_gateway.dart';
import 'package:horoscope/domain/settings/house_system.dart';

import 'recorded_ephemeris_gateway.dart';

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late RecordedEphemerisGateway gateway;
  late JulianDay natalJd;

  setUp(() {
    gateway = RecordedEphemerisGateway.fromFile(_fixturePath);
    natalJd = JulianDay.fromUtc(
      TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: DateTime(1994, 2, 4, 20, 1),
      ).utc,
    );
  });

  group('fixture の読み込み', () {
    test('エンジン情報が復元される', () {
      expect(gateway.engineInfo.name, 'Swiss Ephemeris');
      expect(gateway.engineInfo.version, isNotEmpty);
      // 小惑星に必要な天体暦ファイルが読めていた記録であること。
      expect(gateway.engineInfo.ephemerisFiles, contains('seas_18.se1'));
    });

    test('出生情報から組み立てた JD が fixture のキーと一致する', () async {
      // ホスト側で TimeZoneService と JulianDay から計算した値が、
      // 実機で採取したときのキーと一致することの確認。
      // ここがずれると以降すべての再生が失敗する。
      final sun = await gateway.position(natalJd, EphemerisBody.sun);
      expect(sun.body, EphemerisBody.sun);
    });
  });

  group('天体位置の再生', () {
    test('全 20 天体・計算点が引ける', () async {
      final positions =
          await gateway.positions(natalJd, EphemerisBody.values);
      expect(positions.length, EphemerisBody.values.length);
      for (final entry in positions.entries) {
        expect(
          entry.value.longitude,
          inInclusiveRange(0.0, 360.0),
          reason: '${entry.key.id} の黄経が範囲外',
        );
      }
    });

    test('太陽の黄経速度が約 1°/日（天文学的事実）', () async {
      final sun = await gateway.position(natalJd, EphemerisBody.sun);
      expect(sun.longitudeSpeedPerDay, inInclusiveRange(0.95, 1.02));
      expect(sun.isRetrograde, isFalse);
    });

    test('月の黄経速度が 11〜15.5°/日（天文学的事実）', () async {
      final moon = await gateway.position(natalJd, EphemerisBody.moon);
      expect(moon.longitudeSpeedPerDay, inInclusiveRange(11.0, 15.5));
    });

    test('平均交点は逆行している（天文学的事実）', () async {
      final node = await gateway.position(natalJd, EphemerisBody.meanNode);
      expect(node.isRetrograde, isTrue);
      expect(node.longitudeSpeedPerDay, lessThan(0));
    });

    test('トゥルーノードとミーンノードは 2° 以内で異なる', () async {
      final positions = await gateway.positions(
        natalJd,
        [EphemerisBody.trueNode, EphemerisBody.meanNode],
      );
      final trueNode = positions[EphemerisBody.trueNode]!.longitude;
      final meanNode = positions[EphemerisBody.meanNode]!.longitude;

      expect(separationDegrees(trueNode, meanNode), lessThan(2.0));
      expect(trueNode, isNot(closeTo(meanNode, 1e-9)));
    });

    test('ミーン Lilith とトゥルー Lilith は別の値', () async {
      final positions = await gateway.positions(
        natalJd,
        [EphemerisBody.meanLilith, EphemerisBody.osculatingLilith],
      );
      expect(
        separationDegrees(
          positions[EphemerisBody.meanLilith]!.longitude,
          positions[EphemerisBody.osculatingLilith]!.longitude,
        ),
        greaterThan(0.001),
      );
    });

    test('小惑星とキロンが記録されている', () async {
      const bodies = [
        EphemerisBody.chiron,
        EphemerisBody.ceres,
        EphemerisBody.pallas,
        EphemerisBody.juno,
        EphemerisBody.vesta,
      ];
      final positions = await gateway.positions(natalJd, bodies);
      for (final body in bodies) {
        expect(positions[body], isNotNull, reason: '${body.id} が無い');
      }
    });
  });

  group('ハウスの再生', () {
    test('第 1 ハウスカスプが ASC、第 10 ハウスカスプが MC に一致する', () async {
      final houses = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.placidus,
      );
      expect(
        separationDegrees(houses.cuspOf(1), houses.ascendant),
        lessThan(1e-6),
      );
      expect(
        separationDegrees(houses.cuspOf(10), houses.midheaven),
        lessThan(1e-6),
      );
    });

    test('対向ハウスが 180° 離れている', () async {
      final houses = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.placidus,
      );
      for (var house = 1; house <= 6; house++) {
        expect(
          separationDegrees(houses.cuspOf(house), houses.cuspOf(house + 6)),
          closeTo(180.0, 1e-6),
          reason: '第 $house ハウスと第 ${house + 6} ハウスが対向していない',
        );
      }
    });

    test('ホールサインのカスプはサイン境界に乗る', () async {
      final houses = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.wholeSign,
      );
      for (var house = 1; house <= 12; house++) {
        expect(
          houses.cuspOf(house) % 30.0,
          closeTo(0.0, 1e-6),
          reason: '第 $house ハウスのカスプがサイン境界にない',
        );
      }
    });

    test('ハウス方式が違えば中間ハウスが変わり、ASC は変わらない', () async {
      final placidus = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.placidus,
      );
      final wholeSign = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.wholeSign,
      );
      expect(placidus.ascendant, closeTo(wholeSign.ascendant, 1e-9));
      expect(
        separationDegrees(placidus.cuspOf(11), wholeSign.cuspOf(11)),
        greaterThan(0.001),
      );
    });

    test('Vertex は ASC とは別の点', () async {
      final houses = await gateway.houses(
        natalJd,
        latitude: 38.25,
        longitude: 140.88333333333333,
        system: HouseSystem.placidus,
      );
      expect(
        separationDegrees(houses.vertex, houses.ascendant),
        greaterThan(1.0),
      );
    });
  });

  group('記録されていない問い合わせ', () {
    test('近似せず例外になる', () async {
      // 値を捏造しないための設計。fixture に無い日時は必ず落ちる。
      final unknownJd = natalJd.addDays(1.0);
      expect(
        () => gateway.position(unknownJd, EphemerisBody.sun),
        throwsA(isA<EphemerisException>()),
      );
    });

    test('例外メッセージが fixture 更新手順を案内する', () async {
      try {
        await gateway.position(natalJd.addDays(1.0), EphemerisBody.sun);
        fail('例外が投げられなかった');
      } on EphemerisException catch (error) {
        expect(error.message, contains('ephemeris_probe_test.dart'));
      }
    });
  });
}
