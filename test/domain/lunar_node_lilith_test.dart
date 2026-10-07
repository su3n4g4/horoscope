/// LunarNodePosition / LilithPosition と、速度を持つ感受点の共通階層の検証。
///
/// この 2 つに共通する要点は「どの計算方式で出した値かを位置が保持する」こと。
/// 方式が分からない数値は後から解釈できない。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/lunar_node_direction.dart';
import 'package:horoscope/domain/model/zodiac_sign.dart';
import 'package:horoscope/domain/settings/lilith_type.dart';
import 'package:horoscope/domain/settings/lunar_node_type.dart';

LunarNodePosition buildNorthNode({
  LunarNodeType nodeType = LunarNodeType.trueNode,
  double longitude = 239.27,
  double longitudeSpeedPerDay = -0.053,
  int? house = 3,
}) =>
    LunarNodePosition(
      direction: LunarNodeDirection.north,
      nodeType: nodeType,
      longitude: longitude,
      longitudeSpeedPerDay: longitudeSpeedPerDay,
      house: house,
    );

void main() {
  group('LunarNodeDirection', () {
    test('2 方向あり、内部 ID は英字のみ', () {
      expect(LunarNodeDirection.values, hasLength(2));
      expect(LunarNodeDirection.north.id, 'northNode');
      expect(LunarNodeDirection.south.id, 'southNode');
    });

    test('サウスノードだけが導出点', () {
      expect(LunarNodeDirection.north.isDerived, isFalse);
      expect(LunarNodeDirection.south.isDerived, isTrue);
    });

    test('opposite は相互で、2 回たどると戻る', () {
      for (final direction in LunarNodeDirection.values) {
        expect(direction.opposite.opposite, direction);
        expect(direction.opposite, isNot(direction));
      }
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final direction in LunarNodeDirection.values) {
        expect(LunarNodeDirection.fromId(direction.id), direction);
      }
      expect(() => LunarNodeDirection.fromId('trueNode'), throwsArgumentError);
    });
  });

  group('LunarNodePosition', () {
    test('感受点の ID は向きで決まり、方式では変わらない', () {
      // エンジンへの問い合わせ先は方式で変わるが、チャート上の点は同じ。
      final trueNode = buildNorthNode(nodeType: LunarNodeType.trueNode);
      final meanNode = buildNorthNode(nodeType: LunarNodeType.meanNode);

      expect(trueNode.id, 'northNode');
      expect(meanNode.id, 'northNode');
      expect(trueNode.nodeType, isNot(meanNode.nodeType));
    });

    test('使用した計算方式を保持する', () {
      expect(
        buildNorthNode(nodeType: LunarNodeType.meanNode).nodeType,
        LunarNodeType.meanNode,
      );
    });

    test('サウスノードをノースノードから導出できる', () {
      final north = buildNorthNode(longitude: 239.27);
      final south = LunarNodePosition.southOf(north, house: 9);

      expect(south.direction, LunarNodeDirection.south);
      expect(south.id, 'southNode');
      expect(south.longitude, closeTo(59.27, 1e-9));
      expect(south.house, 9);
      expect(south.isDerived, isTrue);
    });

    test('導出したサウスノードは方式と速度を引き継ぐ', () {
      // ノード軸は一体で動くので速度は同じ。
      final north = buildNorthNode(
        nodeType: LunarNodeType.meanNode,
        longitudeSpeedPerDay: -0.053,
      );
      final south = LunarNodePosition.southOf(north);

      expect(south.nodeType, LunarNodeType.meanNode);
      expect(south.longitudeSpeedPerDay, north.longitudeSpeedPerDay);
      expect(south.isRetrograde, north.isRetrograde);
    });

    test('常に 180° 離れ、360° を跨いでも正規化される', () {
      for (double longitude = 0.0; longitude < 360.0; longitude += 7.3) {
        final north = buildNorthNode(longitude: longitude);
        final south = LunarNodePosition.southOf(north);
        expect(south.longitude, inInclusiveRange(0.0, 360.0));
        expect(
          separationDegrees(north.longitude, south.longitude),
          closeTo(180.0, 1e-9),
        );
      }
    });

    test('サウスノードからさらに導出することはできない', () {
      final south = LunarNodePosition.southOf(buildNorthNode());
      expect(() => LunarNodePosition.southOf(south), throwsArgumentError);
    });

    test('逆行は速度の符号で決まる', () {
      // 平均交点は常に逆行する（天文学的事実）。真交点は稀に順行する。
      expect(buildNorthNode(longitudeSpeedPerDay: -0.053).isRetrograde, isTrue);
      expect(buildNorthNode(longitudeSpeedPerDay: 0.0).isRetrograde, isFalse);
    });

    test('サインと在室ハウスは他の感受点と同じ扱い', () {
      final north = buildNorthNode(longitude: 239.27, house: 3);
      expect(north.sign, ZodiacSign.scorpio);
      expect(north.degreeInSign, closeTo(29.27, 1e-9));
      expect(north.house, 3);
    });

    test('アスペクト用の参照を作れる', () {
      final ref = buildNorthNode().refIn(ChartType.natal);
      expect(ref.pointId, 'northNode');
      expect(ref.chartType, ChartType.natal);
    });
  });

  group('LilithPosition', () {
    test('感受点の ID は方式によらず 1 つ', () {
      // 方式ごとに別の点として扱わない。チャートに載るのは選ばれた 1 つ。
      for (final type in LilithType.values) {
        final lilith = LilithPosition(
          type: type,
          longitude: 23.16,
          longitudeSpeedPerDay: 0.111,
        );
        expect(lilith.id, 'lilith');
        expect(lilith.id, LilithPosition.pointId);
      }
    });

    test('使用した計算方式を保持する', () {
      // Mean と Osculating は最大 30° ずれるので、方式が無いと解釈できない。
      final mean = LilithPosition(
        type: LilithType.meanLilith,
        longitude: 23.16,
        longitudeSpeedPerDay: 0.111,
      );
      final osculating = LilithPosition(
        type: LilithType.osculatingLilith,
        longitude: 23.16,
        longitudeSpeedPerDay: 0.111,
      );

      expect(mean.type, LilithType.meanLilith);
      expect(osculating.type, LilithType.osculatingLilith);
      expect(mean.id, osculating.id);
    });

    test('逆行しうる（オスキュレーティングは振動する）', () {
      final retrograde = LilithPosition(
        type: LilithType.osculatingLilith,
        longitude: 23.16,
        longitudeSpeedPerDay: -0.2,
      );
      expect(retrograde.isRetrograde, isTrue);
    });
  });

  group('速度を持つ感受点の共通階層', () {
    test('天体・ノード・Lilith が同じ階層に属する', () {
      final planet = PlanetPosition(
        body: EphemerisBody.sun,
        longitude: 315.4,
        latitude: 0.0,
        distanceAu: 0.98,
        longitudeSpeedPerDay: 1.01,
      );
      final node = buildNorthNode();
      final lilith = LilithPosition(
        type: LilithType.meanLilith,
        longitude: 23.16,
        longitudeSpeedPerDay: 0.111,
      );

      for (final point in <MovingChartPoint>[planet, node, lilith]) {
        expect(point.longitudeSpeedPerDay, isA<double>());
        expect(point.isRetrograde, point.longitudeSpeedPerDay < 0);
      }
    });

    test('アングルは動かないので含まれない', () {
      // 型で区別できること。Part of Fortune も同様（Phase 2 の後続タスク）。
      final angle = AnglePosition(
        kind: AngleKind.ascendant,
        longitude: 172.3,
      );
      expect(angle, isNot(isA<MovingChartPoint>()));
      expect(angle, isA<ChartPoint>());
    });
  });
}
