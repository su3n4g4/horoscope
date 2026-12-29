/// 計算済みのチャートから表を組み立てる純粋な処理。
///
/// **天体位置もカスプも計算し直さない。** チャートが持っている黄経と在室ハウスを
/// 並べ直すだけ。占星術的な解釈（「火が多いので〜」など）は出さない。
library;

import '../ephemeris/ephemeris_body.dart';
import '../model/angle_kind.dart';
import '../model/chart_point.dart';
import '../model/horoscope_chart.dart';
import '../model/house_cusp.dart';
import '../model/rulership.dart';
import '../model/sign_classification.dart';
import '../model/zodiac_sign.dart';

/// 二区分・三区分・四区分の集計（`D-31`）。
///
/// 対象は主要 10 天体と ASC・MC の 12 点で、各 1 点。円の表示フィルタとは
/// 独立させるため、フィルタ前のチャートを渡す。室番号・逆行・天体の重みは
/// 配点に使わない。ASC・MC をカスプと重複して数えない。
class SignDistribution {
  SignDistribution._({
    required this.points,
    required this.missingBodies,
    required this.missingAngles,
  });

  factory SignDistribution.of(HoroscopeChart chart) {
    final points = <ChartPoint>[];
    final missingBodies = <EphemerisBody>[];
    final missingAngles = <AngleKind>[];

    for (final body in targetBodies) {
      final planet = chart.planetOf(body);
      if (planet == null) {
        missingBodies.add(body);
      } else {
        points.add(planet);
      }
    }
    for (final kind in targetAngles) {
      final angle = chart.angleOf(kind);
      if (angle == null) {
        missingAngles.add(kind);
      } else {
        points.add(angle);
      }
    }

    return SignDistribution._(
      points: List<ChartPoint>.unmodifiable(points),
      missingBodies: List<EphemerisBody>.unmodifiable(missingBodies),
      missingAngles: List<AngleKind>.unmodifiable(missingAngles),
    );
  }

  /// 集計対象の天体。`PlanetPosition.majorPlanets` と同じ 10 天体を表示順で持つ。
  static const List<EphemerisBody> targetBodies = <EphemerisBody>[
    EphemerisBody.sun,
    EphemerisBody.moon,
    EphemerisBody.mercury,
    EphemerisBody.venus,
    EphemerisBody.mars,
    EphemerisBody.jupiter,
    EphemerisBody.saturn,
    EphemerisBody.uranus,
    EphemerisBody.neptune,
    EphemerisBody.pluto,
  ];

  /// 集計対象のアングル。
  static const List<AngleKind> targetAngles = <AngleKind>[
    AngleKind.ascendant,
    AngleKind.midheaven,
  ];

  /// 対象の総数（12）。
  static int get targetCount => targetBodies.length + targetAngles.length;

  /// 取得できた点。対象の並び順を保つ。
  final List<ChartPoint> points;

  final List<EphemerisBody> missingBodies;
  final List<AngleKind> missingAngles;

  bool get isComplete => missingBodies.isEmpty && missingAngles.isEmpty;

  /// サインの判定は丸める前の黄経で行う（`ChartPoint.sign`）。
  List<ChartPoint> pointsIn(ZodiacSign sign) =>
      points.where((point) => point.sign == sign).toList(growable: false);

  List<ChartPoint> pointsWithElement(SignElement element) => points
      .where((point) => point.sign.element == element)
      .toList(growable: false);

  List<ChartPoint> pointsWithModality(SignModality modality) => points
      .where((point) => point.sign.modality == modality)
      .toList(growable: false);

  List<ChartPoint> pointsWithPolarity(SignPolarity polarity) => points
      .where((point) => point.sign.polarity == polarity)
      .toList(growable: false);

  int countOfElement(SignElement element) => pointsWithElement(element).length;

  int countOfModality(SignModality modality) =>
      pointsWithModality(modality).length;

  int countOfPolarity(SignPolarity polarity) =>
      pointsWithPolarity(polarity).length;
}

/// ハウス 1 室ぶんの支配星の行（`D-30`）。
class HouseRulerRow {
  const HouseRulerRow({
    required this.cusp,
    required this.ruler,
    required this.rulerPosition,
    required this.occupants,
  });

  final HouseCusp cusp;

  int get house => cusp.house;

  /// カスプのサインの支配星。
  final EphemerisBody ruler;

  /// 支配星の計算済みの位置。チャートに無ければ null（**別方式で補完しない**）。
  final PlanetPosition? rulerPosition;

  /// 支配星の在室ハウス（飛び先）。位置か在室が無ければ null。
  int? get rulerHouse => rulerPosition?.house;

  /// この室に在室している点。`HoroscopeChart.pointsInHouse` と同じ基準。
  final List<ChartPoint> occupants;
}

/// 12 室の支配星表。室番号順に 12 行を返す。空室も省かない。
///
/// カスプを持たないチャート（トランジット・プログレス）は対象外。
List<HouseRulerRow> houseRulersOf(
  HoroscopeChart chart,
  RulershipScheme scheme,
) {
  if (!chart.hasOwnHouses) {
    throw StateError('${chart.chartType.id} は自分自身のカスプを持ちません');
  }
  return <HouseRulerRow>[
    for (var house = minHouseNumber; house <= maxHouseNumber; house++)
      () {
        final cusp = chart.cuspOf(house);
        final ruler = scheme.rulerOf(cusp.sign);
        return HouseRulerRow(
          cusp: cusp,
          ruler: ruler,
          rulerPosition: chart.planetOf(ruler),
          occupants: List<ChartPoint>.unmodifiable(chart.pointsInHouse(house)),
        );
      }(),
  ];
}
