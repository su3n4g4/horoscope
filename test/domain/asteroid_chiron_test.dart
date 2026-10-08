/// AsteroidType / AsteroidPosition / ChironPosition と、
/// 黄緯・地心距離を持つ感受点の共通階層の検証。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/asteroid_type.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/lilith_type.dart';
import 'package:horoscope/presentation/l10n/astrology_labels.dart';

AsteroidPosition buildAsteroid({
  AsteroidType type = AsteroidType.ceres,
  double longitude = 30.62,
  double longitudeSpeedPerDay = 0.27,
  int? house = 8,
}) =>
    AsteroidPosition(
      asteroidType: type,
      longitude: longitude,
      latitude: -5.18,
      distanceAu: 2.7,
      longitudeSpeedPerDay: longitudeSpeedPerDay,
      house: house,
    );

ChironPosition buildChiron({
  double longitude = 157.68,
  double longitudeSpeedPerDay = -0.068,
  int? house = 12,
}) =>
    ChironPosition(
      longitude: longitude,
      latitude: -6.27,
      distanceAu: 9.1,
      longitudeSpeedPerDay: longitudeSpeedPerDay,
      house: house,
    );

void main() {
  group('AsteroidType', () {
    test('MVP は 4 大小惑星', () {
      expect(AsteroidType.values, hasLength(4));
      expect(
        AsteroidType.values.map((type) => type.id).toList(),
        <String>['ceres', 'pallas', 'juno', 'vesta'],
      );
    });

    test('Chiron は含まない', () {
      // ケンタウルス族で占星術上も別扱い。表示 ON/OFF も別設定になる。
      expect(
        AsteroidType.values.map((type) => type.body),
        isNot(contains(EphemerisBody.chiron)),
      );
      expect(AsteroidType.fromBody(EphemerisBody.chiron), isNull);
    });

    test('種別ごとに別の天体へ対応づく', () {
      expect(AsteroidType.ceres.body, EphemerisBody.ceres);
      expect(AsteroidType.vesta.body, EphemerisBody.vesta);
      final bodies = AsteroidType.values.map((type) => type.body).toSet();
      expect(bodies, hasLength(4));
    });

    test('計算エンジンの識別子から引ける', () {
      for (final type in AsteroidType.values) {
        expect(AsteroidType.fromBody(type.body), type);
      }
      expect(AsteroidType.fromBody(EphemerisBody.sun), isNull);
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final type in AsteroidType.values) {
        expect(AsteroidType.fromId(type.id), type);
      }
      expect(() => AsteroidType.fromId('psyche'), throwsArgumentError);
    });

    test('表示名が引ける', () {
      expect(labelOfBody(AsteroidType.ceres.body), 'セレス');
      expect(labelOfBody(AsteroidType.vesta.body), 'ベスタ');
    });
  });

  group('AsteroidPosition', () {
    test('内部 ID は種別の ID', () {
      for (final type in AsteroidType.values) {
        expect(buildAsteroid(type: type).id, type.id);
      }
    });

    test('黄緯・地心距離・速度を持つ', () {
      final ceres = buildAsteroid();
      expect(ceres.latitude, closeTo(-5.18, 1e-9));
      expect(ceres.distanceAu, closeTo(2.7, 1e-9));
      expect(ceres.longitudeSpeedPerDay, closeTo(0.27, 1e-9));
    });

    test('逆行は速度の符号で決まる', () {
      expect(buildAsteroid(longitudeSpeedPerDay: -0.1).isRetrograde, isTrue);
      expect(buildAsteroid(longitudeSpeedPerDay: 0.1).isRetrograde, isFalse);
    });

    test('アスペクト用の参照を作れる', () {
      final ref = buildAsteroid(type: AsteroidType.juno).refIn(ChartType.natal);
      expect(ref.pointId, 'juno');
    });
  });

  group('ChironPosition', () {
    test('内部 ID は chiron で、種別を持たない', () {
      final chiron = buildChiron();
      expect(chiron.id, 'chiron');
      expect(chiron.id, ChironPosition.pointId);
      expect(ChironPosition.body, EphemerisBody.chiron);
    });

    test('小惑星とは別の型', () {
      expect(buildChiron(), isNot(isA<AsteroidPosition>()));
      expect(buildAsteroid(), isNot(isA<ChironPosition>()));
    });

    test('逆行しうる', () {
      expect(buildChiron(longitudeSpeedPerDay: -0.068).isRetrograde, isTrue);
    });

    test('表示名が引ける', () {
      expect(labelOfBody(ChironPosition.body), 'キロン');
    });
  });

  group('黄緯・地心距離を持つ階層', () {
    test('天体・小惑星・Chiron が BodyPosition に属する', () {
      final planet = PlanetPosition(
        body: EphemerisBody.sun,
        longitude: 315.4,
        latitude: 0.0,
        distanceAu: 0.98,
        longitudeSpeedPerDay: 1.01,
      );

      for (final point in <BodyPosition>[
        planet,
        buildAsteroid(),
        buildChiron(),
      ]) {
        expect(point.latitude, isA<double>());
        expect(point.distanceAu, isA<double>());
        expect(point, isA<MovingChartPoint>());
      }
    });

    test('ノードと Lilith は距離を持たないので属さない', () {
      // 軌道上の計算点であって天体ではない。
      final lilith = LilithPosition(
        type: LilithType.meanLilith,
        longitude: 23.16,
        longitudeSpeedPerDay: 0.111,
      );
      expect(lilith, isNot(isA<BodyPosition>()));
      expect(lilith, isA<MovingChartPoint>());
    });

    test('アングルは動かないので MovingChartPoint ですらない', () {
      final angle = AnglePosition(
        kind: AngleKind.ascendant,
        longitude: 172.3,
      );
      expect(angle, isNot(isA<BodyPosition>()));
      expect(angle, isNot(isA<MovingChartPoint>()));
    });
  });
}
