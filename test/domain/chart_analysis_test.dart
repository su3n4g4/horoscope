/// サインの区分・支配星・分析表の組み立ての検証（`D-30`・`D-31`）。
///
/// 使う黄経はすべて構造を試すための人工値で、天体位置の実測値ではない。
/// 区分と支配星の対応は `astrology-reference` skill の表に従う。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/chart_analysis.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/angle_kind.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/model/house_cusp.dart';
import 'package:horoscope/domain/model/rulership.dart';
import 'package:horoscope/domain/model/sign_classification.dart';
import 'package:horoscope/domain/model/zodiac_sign.dart';
import 'package:horoscope/domain/settings/house_system.dart';

BirthData _birthData() => BirthData(
  id: 'self',
  name: 'テスト',
  localWallClock: DateTime(1994, 2, 4, 20, 1),
  timeZoneId: 'Asia/Tokyo',
  placeName: 'Sendai',
  latitude: 38.25,
  longitude: 140.88333333333333,
);

PlanetPosition _planet(EphemerisBody body, double longitude, int house) =>
    PlanetPosition(
      body: body,
      longitude: longitude,
      latitude: 0.0,
      distanceAu: 1.0,
      longitudeSpeedPerDay: 1.0,
      house: house,
    );

/// 30° 等分のカスプ（第 1 室が牡羊座 0°）と、人工の天体配置。
HoroscopeChart _chart({
  List<PlanetPosition>? planets,
  List<AnglePosition>? angles,
}) {
  return HoroscopeChart(
    chartType: ChartType.natal,
    birthData: _birthData(),
    julianDay: JulianDay.fromUtc(
      TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: DateTime(1994, 2, 4, 20, 1),
      ).utc,
    ),
    planets:
        planets ??
        <PlanetPosition>[
          for (var i = 0; i < SignDistribution.targetBodies.length; i++)
            // 天体 i をサイン i の 10° に置く。在室はサインと同じ番号の室。
            _planet(SignDistribution.targetBodies[i], i * 30.0 + 10.0, i + 1),
        ],
    angles:
        angles ??
        <AnglePosition>[
          AnglePosition(kind: AngleKind.ascendant, longitude: 0.0, house: 1),
          AnglePosition(kind: AngleKind.midheaven, longitude: 270.0, house: 10),
        ],
    cusps: List<HouseCusp>.generate(
      houseCount,
      (index) => HouseCusp(house: index + 1, longitude: index * 30.0),
    ),
    houseSystem: HouseSystem.placidus,
  );
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  group('サインの区分', () {
    test('サインの並びから周期的に決まる', () {
      expect(ZodiacSign.aries.element, SignElement.fire);
      expect(ZodiacSign.taurus.element, SignElement.earth);
      expect(ZodiacSign.gemini.element, SignElement.air);
      expect(ZodiacSign.cancer.element, SignElement.water);
      expect(ZodiacSign.aries.modality, SignModality.cardinal);
      expect(ZodiacSign.taurus.modality, SignModality.fixed);
      expect(ZodiacSign.gemini.modality, SignModality.mutable);
      expect(ZodiacSign.aries.polarity, SignPolarity.positive);
      expect(ZodiacSign.taurus.polarity, SignPolarity.negative);
    });

    test('元素×区分の 12 通りに各サインが 1 つずつ入る', () {
      final pairs = {
        for (final sign in ZodiacSign.values) (sign.element, sign.modality),
      };
      expect(pairs, hasLength(12));
    });

    test('各元素は 3 サイン、各区分は 4 サイン、陽陰は 6 サインずつ', () {
      for (final element in SignElement.values) {
        expect(
          ZodiacSign.values.where((s) => s.element == element),
          hasLength(3),
        );
      }
      for (final modality in SignModality.values) {
        expect(
          ZodiacSign.values.where((s) => s.modality == modality),
          hasLength(4),
        );
      }
      for (final polarity in SignPolarity.values) {
        expect(
          ZodiacSign.values.where((s) => s.polarity == polarity),
          hasLength(6),
        );
      }
    });
  });

  group('支配星（D-30）', () {
    test('伝統式は七天体だけを使う', () {
      final rulers = {
        for (final sign in ZodiacSign.values)
          RulershipScheme.traditional.rulerOf(sign),
      };
      expect(rulers, <EphemerisBody>{
        EphemerisBody.sun,
        EphemerisBody.moon,
        EphemerisBody.mercury,
        EphemerisBody.venus,
        EphemerisBody.mars,
        EphemerisBody.jupiter,
        EphemerisBody.saturn,
      });
    });

    test('伝統式の牡羊座から魚座までの並び', () {
      expect(
        ZodiacSign.values.map(RulershipScheme.traditional.rulerOf).toList(),
        <EphemerisBody>[
          EphemerisBody.mars,
          EphemerisBody.venus,
          EphemerisBody.mercury,
          EphemerisBody.moon,
          EphemerisBody.sun,
          EphemerisBody.mercury,
          EphemerisBody.venus,
          EphemerisBody.mars,
          EphemerisBody.jupiter,
          EphemerisBody.saturn,
          EphemerisBody.saturn,
          EphemerisBody.jupiter,
        ],
      );
    });

    test('現代式で変わるのは蠍座・水瓶座・魚座の 3 サインだけ', () {
      final changed = <ZodiacSign, EphemerisBody>{
        for (final sign in ZodiacSign.values)
          if (RulershipScheme.modern.rulerOf(sign) !=
              RulershipScheme.traditional.rulerOf(sign))
            sign: RulershipScheme.modern.rulerOf(sign),
      };
      expect(changed, <ZodiacSign, EphemerisBody>{
        ZodiacSign.scorpio: EphemerisBody.pluto,
        ZodiacSign.aquarius: EphemerisBody.uranus,
        ZodiacSign.pisces: EphemerisBody.neptune,
      });
    });
  });

  group('支配星表', () {
    test('室番号順に 12 行。空室も省かない', () {
      final rows = houseRulersOf(_chart(), RulershipScheme.traditional);
      expect(rows.map((row) => row.house), List.generate(12, (i) => i + 1));
      // 第 11・12 室には天体を置いていない（アングルも無い）。
      expect(rows[10].occupants, isEmpty);
      expect(rows[11].occupants, isEmpty);
    });

    test('支配星はカスプのサインから引き、飛び先は計算済みの在室', () {
      final chart = _chart();
      final rows = houseRulersOf(chart, RulershipScheme.traditional);
      // 第 1 室のカスプは牡羊座 → 火星。火星は人工配置で第 5 室。
      expect(rows[0].cusp.sign, ZodiacSign.aries);
      expect(rows[0].ruler, EphemerisBody.mars);
      expect(rows[0].rulerHouse, chart.planetOf(EphemerisBody.mars)!.house);
    });

    test('現代式に替えると支配星と飛び先だけが変わる', () {
      final chart = _chart();
      final traditional = houseRulersOf(chart, RulershipScheme.traditional);
      final modern = houseRulersOf(chart, RulershipScheme.modern);
      for (var i = 0; i < 12; i++) {
        expect(modern[i].cusp, same(traditional[i].cusp));
        expect(
          modern[i].occupants.map((p) => p.id),
          traditional[i].occupants.map((p) => p.id),
        );
      }
      // 第 8 室のカスプは蠍座。
      expect(traditional[7].ruler, EphemerisBody.mars);
      expect(modern[7].ruler, EphemerisBody.pluto);
      expect(modern[7].rulerHouse, chart.planetOf(EphemerisBody.pluto)!.house);
    });

    test('在室天体は HoroscopeChart.pointsInHouse と同じ基準', () {
      final chart = _chart();
      final rows = houseRulersOf(chart, RulershipScheme.traditional);
      for (final row in rows) {
        expect(
          row.occupants.map((p) => p.id),
          chart.pointsInHouse(row.house).map((p) => p.id),
        );
      }
    });

    test('支配星が無ければ未取得（別方式で補完しない）', () {
      final chart = _chart(
        planets: <PlanetPosition>[
          _planet(EphemerisBody.sun, 130.0, 5),
          _planet(EphemerisBody.moon, 100.0, 4),
        ],
      );
      final rows = houseRulersOf(chart, RulershipScheme.traditional);
      expect(rows[0].ruler, EphemerisBody.mars);
      expect(rows[0].rulerPosition, isNull);
      expect(rows[0].rulerHouse, isNull);
      expect(rows[4].rulerPosition, isNotNull);
    });
  });

  group('区分の集計（D-31）', () {
    test('主要 10 天体と ASC・MC の 12 点を各 1 点', () {
      final distribution = SignDistribution.of(_chart());
      expect(SignDistribution.targetCount, 12);
      expect(distribution.points, hasLength(12));
      expect(distribution.isComplete, isTrue);
    });

    test('各軸の合計は 12', () {
      final distribution = SignDistribution.of(_chart());
      int sum<T>(List<T> values, int Function(T) count) =>
          values.fold(0, (total, value) => total + count(value));
      expect(sum(SignElement.values, distribution.countOfElement), 12);
      expect(sum(SignModality.values, distribution.countOfModality), 12);
      expect(sum(SignPolarity.values, distribution.countOfPolarity), 12);
    });

    test('ASC・MC はカスプと重複して数えない', () {
      final distribution = SignDistribution.of(_chart());
      // ASC は牡羊座 0°、MC は山羊座 0°。カスプ由来の点は加わらない。
      expect(
        distribution.points.whereType<AnglePosition>().map((a) => a.kind),
        <AngleKind>[AngleKind.ascendant, AngleKind.midheaven],
      );
    });

    test('同じサインの複数の点を 1 セルにまとめる', () {
      final distribution = SignDistribution.of(_chart());
      // 牡羊座には太陽（10°）と ASC（0°）。
      expect(
        distribution.pointsIn(ZodiacSign.aries).map((p) => p.id),
        containsAll(<String>[EphemerisBody.sun.id, AngleKind.ascendant.id]),
      );
    });

    test('逆行・在室は配点に使わない', () {
      final base = SignDistribution.of(_chart());
      final retrograde = SignDistribution.of(
        _chart(
          planets: <PlanetPosition>[
            for (var i = 0; i < SignDistribution.targetBodies.length; i++)
              PlanetPosition(
                body: SignDistribution.targetBodies[i],
                longitude: i * 30.0 + 10.0,
                latitude: 0.0,
                distanceAu: 1.0,
                longitudeSpeedPerDay: -1.0,
                house: 12 - i,
              ),
          ],
        ),
      );
      for (final element in SignElement.values) {
        expect(
          retrograde.countOfElement(element),
          base.countOfElement(element),
        );
      }
    });

    test('サインの判定は丸める前の黄経で行う', () {
      // 29°59′59.9″ は表示では 30°00′ に丸まるが、サインは牡羊座のまま。
      final distribution = SignDistribution.of(
        _chart(
          planets: <PlanetPosition>[
            _planet(EphemerisBody.sun, 30.0 - 1 / 36000, 1),
          ],
        ),
      );
      expect(
        distribution.pointsIn(ZodiacSign.aries).map((p) => p.id),
        contains(EphemerisBody.sun.id),
      );
    });

    test('欠損時は取得できた数と不足項目を持つ', () {
      final distribution = SignDistribution.of(
        _chart(
          planets: <PlanetPosition>[_planet(EphemerisBody.sun, 10.0, 1)],
          angles: <AnglePosition>[
            AnglePosition(kind: AngleKind.ascendant, longitude: 0.0, house: 1),
          ],
        ),
      );
      expect(distribution.isComplete, isFalse);
      expect(distribution.points, hasLength(2));
      expect(distribution.missingBodies, hasLength(9));
      expect(distribution.missingAngles, <AngleKind>[AngleKind.midheaven]);
    });
  });
}
