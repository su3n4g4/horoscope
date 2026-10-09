/// AspectCalculator / CrossChartAspectCalculator の検証。
///
/// 優先順位 3 位「アスペクト計算の正確性」の中核。
/// オーブ境界・0°/360° 跨ぎ・候補の非破棄・導出ペアの除外を固定する。
///
/// 黄経は判定の性質を試すための人工値。天体位置の実測値ではない。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/aspect_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/model/house_cusp.dart';
import 'package:horoscope/domain/model/lunar_node_direction.dart';
import 'package:horoscope/domain/settings/house_system.dart';
import 'package:horoscope/domain/settings/lunar_node_type.dart';
import 'package:horoscope/domain/settings/orb_profile.dart';

const AspectCalculator calculator = AspectCalculator();
const CrossChartAspectCalculator crossCalculator = CrossChartAspectCalculator();

/// すべての種別に同じオーブを使う。境界の検査を単純にするため。
OrbLookup fixedOrb(double degrees) => (_) => degrees;

PlanetPosition planet(EphemerisBody body, double longitude) => PlanetPosition(
      body: body,
      longitude: longitude,
      latitude: 0.0,
      distanceAu: 1.0,
      longitudeSpeedPerDay: 1.0,
      house: 1,
    );

HoroscopeChart buildChart({
  ChartType chartType = ChartType.natal,
  List<PlanetPosition> planets = const <PlanetPosition>[],
  List<AnglePosition> angles = const <AnglePosition>[],
  List<LunarNodePosition> nodes = const <LunarNodePosition>[],
  DateTime? targetDateTime,
}) {
  return HoroscopeChart(
    chartType: chartType,
    birthData: BirthData(
      id: 'self',
      name: '',
      localWallClock: DateTime(1994, 2, 4, 20, 1),
      timeZoneId: 'Asia/Tokyo',
      placeName: '',
      latitude: 38.25,
      longitude: 140.88333333333333,
    ),
    julianDay: JulianDay.fromUtc(DateTime.utc(1994, 2, 4, 11, 1)),
    planets: planets,
    angles: angles,
    nodes: nodes,
    cusps: List<HouseCusp>.generate(
      houseCount,
      (index) => HouseCusp(house: index + 1, longitude: index * 30.0),
      growable: false,
    ),
    houseSystem: HouseSystem.placidus,
    targetDateTime: targetDateTime,
  );
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  group('オーブ境界', () {
    test('境界ちょうどは成立する（<= で含む）', () {
      // トライン 120° に対しオーブ 7°。分離角 127° はちょうど境界。
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 127.0),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(7.0),
        types: const <AspectType>[AspectType.trine],
      );

      expect(aspects, hasLength(1));
      expect(aspects.single.orb, closeTo(7.0, 1e-9));
    });

    test('境界をわずかに超えると成立しない', () {
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 127.001),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(7.0),
        types: const <AspectType>[AspectType.trine],
      );

      expect(aspects, isEmpty);
    });

    test('理論角度より小さい側の境界も含む', () {
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 113.0),
        ],
      );
      expect(
        calculator.calculate(
          chart: chart,
          orbs: fixedOrb(7.0),
          types: const <AspectType>[AspectType.trine],
        ),
        hasLength(1),
      );
    });

    test('種別ごとに別のオーブが使われる', () {
      // 分離角 121.5°。トラインのオーブ 7° なら成立、1° なら不成立。
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 121.5),
        ],
      );
      final natal = OrbProfile.natalDefaults();
      final progressed = OrbProfile.progressionDefaults();

      expect(
        calculator.calculate(
          chart: chart,
          orbs: natal.orbFor,
          types: const <AspectType>[AspectType.trine],
        ),
        hasLength(1),
      );
      expect(
        calculator.calculate(
          chart: chart,
          orbs: progressed.orbFor,
          types: const <AspectType>[AspectType.trine],
        ),
        isEmpty,
      );
    });
  });

  group('0°/360° 跨ぎ', () {
    test('跨いでも分離角が正しい', () {
      // 350° と 20° は 30° 離れている（セミセクスタイル）。
      // 素朴な差分では 330° になり、別の種別に化ける。
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 350.0),
          planet(EphemerisBody.moon, 20.0),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(1.0),
        types: AspectType.values,
      );

      expect(aspects, hasLength(1));
      expect(aspects.single.type, AspectType.semiSextile);
      expect(aspects.single.actualSeparation, closeTo(30.0, 1e-9));
      expect(aspects.single.orb, closeTo(0.0, 1e-9));
    });

    test('コンジャンクションが 0° 跨ぎで成立する', () {
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 359.0),
          planet(EphemerisBody.moon, 1.0),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(8.0),
        types: const <AspectType>[AspectType.conjunction],
      );

      expect(aspects, hasLength(1));
      expect(aspects.single.actualSeparation, closeTo(2.0, 1e-9));
      expect(aspects.single.orb, closeTo(2.0, 1e-9));
    });

    test('分離角はつねに 0〜180', () {
      for (double longitude = 0.0; longitude < 360.0; longitude += 13.7) {
        final chart = buildChart(
          planets: <PlanetPosition>[
            planet(EphemerisBody.sun, 0.0),
            planet(EphemerisBody.moon, longitude),
          ],
        );
        for (final aspect in calculator.calculate(
          chart: chart,
          orbs: fixedOrb(30.0),
          types: AspectType.values,
        )) {
          expect(aspect.actualSeparation, inInclusiveRange(0.0, 180.0));
        }
      }
    });
  });

  group('候補を破棄しない（D-06）', () {
    test('同角度の Trine と Trinovile が両方返る', () {
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 120.0),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(1.0),
        types: const <AspectType>[AspectType.trine, AspectType.trinovile],
      );

      expect(aspects, hasLength(2));
      expect(
        aspects.map((aspect) => aspect.type).toSet(),
        {AspectType.trine, AspectType.trinovile},
      );
    });

    test('広いオーブでは複数の種別が同時に成立しうる', () {
      // 分離角 46° はセミスクエア 45° とセクスタイル 60° の両方に
      // 届きうる幅（オーブ 15°）。どちらも残す。
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 46.0),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(15.0),
        types: const <AspectType>[AspectType.semiSquare, AspectType.sextile],
      );

      expect(aspects, hasLength(2));
    });
  });

  group('導出関係ペアの除外', () {
    test('ASC と DSC は除外される', () {
      final ascendant = AnglePosition(
        kind: AngleKind.ascendant,
        longitude: 10.0,
      );
      final chart = buildChart(
        angles: <AnglePosition>[
          ascendant,
          AnglePosition.oppositeOf(ascendant),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(8.0),
        types: AspectType.values,
      );

      expect(aspects, isEmpty, reason: 'ASC と DSC は常に 180° で情報がない');
    });

    test('MC と IC、Vertex と Anti-Vertex も除外される', () {
      for (final kind in <AngleKind>[AngleKind.midheaven, AngleKind.vertex]) {
        final source = AnglePosition(kind: kind, longitude: 10.0);
        final chart = buildChart(
          angles: <AnglePosition>[source, AnglePosition.oppositeOf(source)],
        );
        expect(
          calculator.calculate(
            chart: chart,
            orbs: fixedOrb(8.0),
            types: AspectType.values,
          ),
          isEmpty,
          reason: kind.id,
        );
      }
    });

    test('ノースノードとサウスノードも除外される', () {
      final north = LunarNodePosition(
        direction: LunarNodeDirection.north,
        nodeType: LunarNodeType.trueNode,
        longitude: 239.0,
        longitudeSpeedPerDay: -0.05,
        house: 3,
      );
      final chart = buildChart(
        nodes: <LunarNodePosition>[north, LunarNodePosition.southOf(north)],
      );

      expect(
        calculator.calculate(
          chart: chart,
          orbs: fixedOrb(8.0),
          types: AspectType.values,
        ),
        isEmpty,
      );
    });

    test('導出関係にないアングルどうしは除外されない', () {
      // ASC と MC は独立した点。
      final chart = buildChart(
        angles: <AnglePosition>[
          AnglePosition(kind: AngleKind.ascendant, longitude: 0.0),
          AnglePosition(kind: AngleKind.midheaven, longitude: 90.0),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(1.0),
        types: const <AspectType>[AspectType.square],
      );

      expect(aspects, hasLength(1));
    });

    test('isDerivedPair が対向の定義から導かれる', () {
      for (final kind in AngleKind.values) {
        final source = AnglePosition(kind: kind, longitude: 0.0);
        final opposite = AnglePosition.oppositeOf(source);
        expect(isDerivedPair(source, opposite), isTrue, reason: kind.id);
      }
    });

    test('天体どうしは除外されない', () {
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 180.0),
        ],
      );
      expect(
        calculator.calculate(
          chart: chart,
          orbs: fixedOrb(8.0),
          types: const <AspectType>[AspectType.opposition],
        ),
        hasLength(1),
      );
    });
  });

  group('ペアの生成', () {
    test('同じペアを 2 回数えない', () {
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 120.0),
          planet(EphemerisBody.mars, 240.0),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(1.0),
        types: const <AspectType>[AspectType.trine],
      );

      // 3 天体の組み合わせは 3 通り。
      expect(aspects, hasLength(3));
    });

    test('すべて同一チャート内になる', () {
      final chart = buildChart(
        chartType: ChartType.natal,
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 0.0),
          planet(EphemerisBody.moon, 120.0),
        ],
      );
      for (final aspect in calculator.calculate(
        chart: chart,
        orbs: fixedOrb(7.0),
        types: AspectType.values,
      )) {
        expect(aspect.isCrossChart, isFalse);
        expect(aspect.from.chartType, ChartType.natal);
      }
    });
  });

  group('クロスチャート', () {
    HoroscopeChart buildNatal() => buildChart(
          chartType: ChartType.natal,
          planets: <PlanetPosition>[
            planet(EphemerisBody.sun, 0.0),
            planet(EphemerisBody.moon, 90.0),
          ],
        );

    HoroscopeChart buildTransit() => buildChart(
          chartType: ChartType.transit,
          planets: <PlanetPosition>[
            planet(EphemerisBody.saturn, 90.0),
            planet(EphemerisBody.mars, 180.0),
          ],
          targetDateTime: DateTime.utc(2026, 9, 6, 12),
        );

    test('内側と外側の全組み合わせを見る', () {
      final aspects = crossCalculator.calculate(
        inner: buildNatal(),
        outer: buildTransit(),
        orbs: fixedOrb(1.0),
        types: AspectType.values,
      );

      // ネイタル太陽 0° × トランジット土星 90° = スクエア
      // ネイタル太陽 0° × トランジット火星 180° = オポジション
      // ネイタル月 90° × トランジット土星 90° = コンジャンクション
      // ネイタル月 90° × トランジット火星 180° = スクエア
      expect(aspects, hasLength(4));
    });

    test('from が内側、to が外側になる', () {
      for (final aspect in crossCalculator.calculate(
        inner: buildNatal(),
        outer: buildTransit(),
        orbs: fixedOrb(1.0),
        types: AspectType.values,
      )) {
        expect(aspect.from.chartType, ChartType.natal);
        expect(aspect.to.chartType, ChartType.transit);
        expect(aspect.isCrossChart, isTrue);
      }
    });

    test('同じ天体どうしでも別チャートならアスペクトになる', () {
      final natal = buildChart(
        chartType: ChartType.natal,
        planets: <PlanetPosition>[planet(EphemerisBody.sun, 100.0)],
      );
      final transit = buildChart(
        chartType: ChartType.transit,
        planets: <PlanetPosition>[planet(EphemerisBody.sun, 100.0)],
        targetDateTime: DateTime.utc(2026, 9, 6, 12),
      );

      final aspects = crossCalculator.calculate(
        inner: natal,
        outer: transit,
        orbs: fixedOrb(1.0),
        types: const <AspectType>[AspectType.conjunction],
      );

      expect(aspects, hasLength(1));
      expect(aspects.single.from.pointId, 'sun');
      expect(aspects.single.to.pointId, 'sun');
    });

    test('同じ種別どうしは拒否される', () {
      expect(
        () => crossCalculator.calculate(
          inner: buildNatal(),
          outer: buildNatal(),
          orbs: fixedOrb(1.0),
        ),
        throwsArgumentError,
      );
    });

    test('導出関係の除外は行わない', () {
      // ネイタル ASC とトランジット DSC は 180° で固定されない。
      final natal = buildChart(
        chartType: ChartType.natal,
        angles: <AnglePosition>[
          AnglePosition(kind: AngleKind.ascendant, longitude: 0.0),
        ],
      );
      final transitDsc = AnglePosition(
        kind: AngleKind.descendant,
        longitude: 0.0,
      );
      final transit = buildChart(
        chartType: ChartType.transit,
        angles: <AnglePosition>[transitDsc],
        targetDateTime: DateTime.utc(2026, 9, 6, 12),
      );

      final aspects = crossCalculator.calculate(
        inner: natal,
        outer: transit,
        orbs: fixedOrb(1.0),
        types: const <AspectType>[AspectType.conjunction],
      );

      expect(aspects, hasLength(1));
    });
  });

  group('matchingTypes', () {
    test('分離角から成立する種別を返す', () {
      final types = matchingTypes(
        120.0,
        fixedOrb(0.5),
        AspectType.values,
      ).toSet();
      expect(types, {AspectType.trine, AspectType.trinovile});
    });

    test('成立しなければ空', () {
      expect(
        matchingTypes(7.3, fixedOrb(0.1), AspectType.values),
        isEmpty,
      );
    });

    test('分離角 0 はコンジャンクションのみ', () {
      expect(
        matchingTypes(0.0, fixedOrb(1.0), AspectType.values).toSet(),
        {AspectType.conjunction},
      );
    });

    test('分離角 180 はオポジションのみ', () {
      expect(
        matchingTypes(180.0, fixedOrb(1.0), AspectType.values).toSet(),
        {AspectType.opposition},
      );
    });
  });

  group('separationDegrees との整合', () {
    test('計算結果の分離角が separationDegrees と一致する', () {
      final chart = buildChart(
        planets: <PlanetPosition>[
          planet(EphemerisBody.sun, 317.4),
          planet(EphemerisBody.moon, 59.9),
        ],
      );
      final aspects = calculator.calculate(
        chart: chart,
        orbs: fixedOrb(30.0),
        types: AspectType.values,
      );

      for (final aspect in aspects) {
        expect(
          aspect.actualSeparation,
          closeTo(separationDegrees(317.4, 59.9), 1e-9),
        );
      }
    });
  });
}
