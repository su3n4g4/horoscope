/// ChartPoint 系（PlanetPosition / AnglePosition）と AngleKind の検証。
///
/// 期待値はすべて定義から導けるもの。天体位置の実測値は使わない。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/zodiac_sign.dart';

PlanetPosition buildPlanet({
  EphemerisBody body = EphemerisBody.sun,
  double longitude = 15.0,
  double longitudeSpeedPerDay = 1.0,
  int? house,
}) {
  return PlanetPosition(
    body: body,
    longitude: longitude,
    latitude: 0.0,
    distanceAu: 1.0,
    longitudeSpeedPerDay: longitudeSpeedPerDay,
    house: house,
  );
}

void main() {
  group('AngleKind', () {
    test('6 種類あり、内部 ID は英字のみ', () {
      expect(AngleKind.values, hasLength(6));
      for (final kind in AngleKind.values) {
        expect(RegExp(r'^[a-zA-Z]+$').hasMatch(kind.id), isTrue);
      }
    });

    test('導出点は DSC / IC / Anti-Vertex', () {
      expect(AngleKind.descendant.isDerived, isTrue);
      expect(AngleKind.ic.isDerived, isTrue);
      expect(AngleKind.antiVertex.isDerived, isTrue);

      // これらはエンジンが直接返す。
      expect(AngleKind.ascendant.isDerived, isFalse);
      expect(AngleKind.midheaven.isDerived, isFalse);
      expect(AngleKind.vertex.isDerived, isFalse);
    });

    test('opposite は相互で、2 回たどると戻る', () {
      expect(AngleKind.ascendant.opposite, AngleKind.descendant);
      expect(AngleKind.midheaven.opposite, AngleKind.ic);
      expect(AngleKind.vertex.opposite, AngleKind.antiVertex);
      for (final kind in AngleKind.values) {
        expect(kind.opposite.opposite, kind);
        expect(kind.opposite.isDerived, isNot(kind.isDerived));
      }
    });

    test('方式非依存の定義ハウスは ASC と DSC だけ', () {
      // ASC は第 1 ハウスの起点、DSC はその 180° 反対。
      // どのハウス方式でも成立する（docs/decisions.md の D-02）。
      expect(AngleKind.ascendant.definitionalHouse, 1);
      expect(AngleKind.descendant.definitionalHouse, 7);
    });

    test('MC / IC は定義ハウスを持たない（D-18）', () {
      // MC が第 10 カスプと一致するのは四分割方式だけ。Whole Sign では
      // MC が第 9〜11 ハウスのどこかに来るため、ここで固定してはいけない。
      expect(AngleKind.midheaven.definitionalHouse, isNull);
      expect(AngleKind.ic.definitionalHouse, isNull);
    });

    test('Vertex / Anti-Vertex も定義ハウスを持たない', () {
      expect(AngleKind.vertex.definitionalHouse, isNull);
      expect(AngleKind.antiVertex.definitionalHouse, isNull);
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final kind in AngleKind.values) {
        expect(AngleKind.fromId(kind.id), kind);
      }
      expect(() => AngleKind.fromId('eastPoint'), throwsArgumentError);
    });
  });

  group('ChartPoint 共通', () {
    test('黄経は構築時に正規化される', () {
      expect(
        buildPlanet(longitude: 360.0 + 10.0).longitude,
        closeTo(10.0, 1e-9),
      );
      expect(buildPlanet(longitude: -10.0).longitude, closeTo(350.0, 1e-9));
    });

    test('サインとサイン内度数は黄経から導出される', () {
      final planet = buildPlanet(longitude: 215.5);
      expect(planet.sign, ZodiacSign.scorpio);
      expect(planet.degreeInSign, closeTo(5.5, 1e-9));
    });

    test('サインと度数は別フィールドとして保持されない（食い違いが起きない）', () {
      // 同じ黄経から作れば必ず同じサインになる。
      for (double longitude = 0.0; longitude < 360.0; longitude += 7.3) {
        final planet = buildPlanet(longitude: longitude);
        expect(planet.sign, ZodiacSign.of(planet.longitude));
        expect(planet.degreeInSign, ZodiacSign.degreeInSign(planet.longitude));
      }
    });

    test('在室ハウスは 1〜12、null も許す', () {
      expect(buildPlanet(house: 1).house, 1);
      expect(buildPlanet(house: 12).house, 12);
      expect(buildPlanet().house, isNull);
      expect(() => buildPlanet(house: 0), throwsArgumentError);
      expect(() => buildPlanet(house: 13), throwsArgumentError);
    });

    test('有限でない黄経は拒否される', () {
      expect(() => buildPlanet(longitude: double.nan), throwsArgumentError);
      expect(
        () => buildPlanet(longitude: double.infinity),
        throwsArgumentError,
      );
    });

    test('refIn でアスペクト用の参照を作れる', () {
      final planet = buildPlanet(body: EphemerisBody.mars);
      final ref = planet.refIn(ChartType.transit);

      expect(ref.chartType, ChartType.transit);
      expect(ref.pointId, 'mars');
      expect(ref.pointId, planet.id);
    });

    test('同じ天体でもチャートが違えば別の参照になる', () {
      final planet = buildPlanet(body: EphemerisBody.sun);
      expect(
        planet.refIn(ChartType.natal),
        isNot(planet.refIn(ChartType.progressed)),
      );
    });
  });

  group('PlanetPosition', () {
    test('主要 10 天体すべてを作れる', () {
      for (final body in PlanetPosition.majorPlanets) {
        expect(buildPlanet(body: body).id, body.id);
      }
      expect(PlanetPosition.majorPlanets, hasLength(10));
    });

    test('主要 10 天体以外は拒否される', () {
      // キロン・小惑星・ノード・Lilith は別の型で扱う（Phase 2）。
      for (final body in <EphemerisBody>[
        EphemerisBody.chiron,
        EphemerisBody.ceres,
        EphemerisBody.trueNode,
        EphemerisBody.meanLilith,
      ]) {
        expect(
          () => buildPlanet(body: body),
          throwsArgumentError,
          reason: '${body.id} は PlanetPosition で扱わない',
        );
      }
    });

    test('逆行は黄経速度の符号で決まる（天文学的事実）', () {
      expect(buildPlanet(longitudeSpeedPerDay: -0.3).isRetrograde, isTrue);
      expect(buildPlanet(longitudeSpeedPerDay: 0.3).isRetrograde, isFalse);
      // 速度 0（留）は逆行としない。
      expect(buildPlanet(longitudeSpeedPerDay: 0.0).isRetrograde, isFalse);
    });
  });

  group('AnglePosition', () {
    test('ASC と DSC は渡したハウスを無視して定義値を採る', () {
      final asc = AnglePosition(
        kind: AngleKind.ascendant,
        longitude: 172.3,
        house: 12, // 丸めで誤判定した値を渡しても
      );
      expect(asc.house, 1); // 定義値が勝つ

      final dsc = AnglePosition(
        kind: AngleKind.descendant,
        longitude: 352.3,
        house: 6,
      );
      expect(dsc.house, 7);
    });

    test('重ねて読むときは ASC / DSC も渡したハウスを使う（D-22）', () {
      // 「ASC は第 1 ハウスの起点」は自分のチャートの中の話。
      // ネイタルのハウスへ重ねたトランジットの ASC はどこにでも来る。
      final asc = AnglePosition(
        kind: AngleKind.ascendant,
        longitude: 54.5,
        house: 9,
        definitionalHouse: false,
      );
      expect(asc.house, 9);

      expect(
        AnglePosition.oppositeOf(asc, house: 3, definitionalHouse: false).house,
        3,
      );
      // 既定のままなら定義値が勝つ（D-02 の歯止めは外れない）。
      expect(AnglePosition.oppositeOf(asc, house: 3).house, 7);
    });

    test('MC / IC は渡したハウスをそのまま使う（D-18）', () {
      // ハウス方式に依存するため、判定結果を外から受け取る。
      final mc = AnglePosition(
        kind: AngleKind.midheaven,
        longitude: 81.3,
        house: 9,
      );
      expect(mc.house, 9);

      final ic = AnglePosition(kind: AngleKind.ic, longitude: 261.3, house: 3);
      expect(ic.house, 3);
    });

    test('Vertex は在室判定の結果を受け取る', () {
      final vertex = AnglePosition(
        kind: AngleKind.vertex,
        longitude: 200.0,
        house: 7,
      );
      expect(vertex.house, 7);
      expect(
        AnglePosition(kind: AngleKind.vertex, longitude: 200.0).house,
        isNull,
      );
    });

    test('isDerived が種別から決まる', () {
      expect(
        AnglePosition(kind: AngleKind.descendant, longitude: 0.0).isDerived,
        isTrue,
      );
      expect(
        AnglePosition(kind: AngleKind.ascendant, longitude: 0.0).isDerived,
        isFalse,
      );
    });

    test('id は種別の内部 ID', () {
      for (final kind in AngleKind.values) {
        expect(AnglePosition(kind: kind, longitude: 0.0).id, kind.id);
      }
    });

    test('対向アングルを導出できる（DSC / IC / Anti-Vertex）', () {
      final asc = AnglePosition(kind: AngleKind.ascendant, longitude: 172.3);
      final dsc = AnglePosition.oppositeOf(asc);

      expect(dsc.kind, AngleKind.descendant);
      expect(dsc.longitude, closeTo(352.3, 1e-9));
      expect(dsc.isDerived, isTrue);
      expect(dsc.house, 7); // 方式によらず定義値

      final mc = AnglePosition(kind: AngleKind.midheaven, longitude: 81.3);
      final ic = AnglePosition.oppositeOf(mc, house: 4);
      expect(ic.kind, AngleKind.ic);
      expect(ic.longitude, closeTo(261.3, 1e-9));
      expect(ic.house, 4);
    });

    test('導出時に 360° を跨いでも正規化される', () {
      final asc = AnglePosition(kind: AngleKind.ascendant, longitude: 350.0);
      final dsc = AnglePosition.oppositeOf(asc);
      expect(dsc.longitude, closeTo(170.0, 1e-9));
    });

    test('2 回導出すると元に戻る', () {
      for (final longitude in <double>[0.0, 1.5, 179.9, 180.0, 359.9]) {
        for (final kind in AngleKind.values) {
          final source = AnglePosition(kind: kind, longitude: longitude);
          final roundTrip = AnglePosition.oppositeOf(
            AnglePosition.oppositeOf(source),
          );
          expect(roundTrip.kind, source.kind);
          expect(roundTrip.longitude, closeTo(source.longitude, 1e-9));
        }
      }
    });

    test('導出点と元のアングルは常に 180° 離れる', () {
      for (double longitude = 0.0; longitude < 360.0; longitude += 7.3) {
        final asc = AnglePosition(
          kind: AngleKind.ascendant,
          longitude: longitude,
        );
        final dsc = AnglePosition.oppositeOf(asc);
        expect(
          separationDegrees(asc.longitude, dsc.longitude),
          closeTo(180.0, 1e-9),
        );
      }
    });

    test('サイン判定は他の感受点と同じ', () {
      final asc = AnglePosition(kind: AngleKind.ascendant, longitude: 172.3);
      expect(asc.sign, ZodiacSign.virgo);
      expect(asc.degreeInSign, closeTo(22.3, 1e-9));
    });
  });
}
