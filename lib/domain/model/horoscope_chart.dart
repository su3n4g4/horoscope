/// 計算済みのホロスコープ 1 枚分。
///
/// **使用した計算設定を同梱する。** ハウス方式や座標系が分からない数値は
/// 後から解釈できないため、計算結果と一緒に持ち歩く。設定を別の場所から
/// 参照しに行く設計にすると、設定を変えた瞬間に過去の結果の意味が変わる。
///
/// Phase 1 ではネイタルの天体とアングルのみ。ノード・Lilith・
/// Part of Fortune・小惑星は Phase 2、アスペクトは Phase 3 で足す。
/// そのとき同梱する設定（Node 方式・Lilith 方式・Part of Fortune 式・
/// プログレスの年長）もここへ増やす。
library;

import '../../core/julian_day.dart';
import '../ephemeris/ephemeris_body.dart';
import '../ephemeris/ephemeris_gateway.dart';
import '../settings/house_system.dart';
import 'angle_kind.dart';
import 'aspect.dart';
import 'asteroid_type.dart';
import 'birth_data.dart';
import 'chart_point.dart';
import 'chart_point_ref.dart';
import 'chart_type.dart';
import 'house_cusp.dart';
import 'lunar_node_direction.dart';

class HoroscopeChart {
  HoroscopeChart({
    required this.chartType,
    required this.birthData,
    required this.julianDay,
    required this.planets,
    required this.angles,
    required this.cusps,
    required this.houseSystem,
    this.nodes = const <LunarNodePosition>[],
    this.lilith,
    this.partOfFortune,
    this.chiron,
    this.asteroids = const <AsteroidPosition>[],
    this.aspects = const <Aspect>[],
    this.crossChartAspects = const <Aspect>[],
    this.zodiac = Zodiac.tropical,
    this.targetDateTime,
    this.progressedDateTime,
    ChartType? houseReference,
  }) : _houseReference = houseReference {
    _requireCusps(cusps);
    _requireHouseReference(houseReference, chartType);
    _requireCuspsForHouseReference(cusps, houseReference, chartType);
    _requireNoDuplicateBodies(planets);
    _requireNoDuplicateAngles(angles);
    _requireNoDuplicateNodes(nodes);
    _requireNoDuplicateAsteroids(asteroids);
    _requireSameChartAspects(aspects, chartType);
    _requireCrossChartAspects(crossChartAspects, chartType);

    // 対象日時の有無はチャート種別から決まる。ネイタルの日時は birthData 側に
    // あるので targetDateTime は持たない。
    final hasTarget = targetDateTime != null;
    if (hasTarget != chartType.hasTargetDateTime) {
      throw ArgumentError.value(
        targetDateTime,
        'targetDateTime',
        chartType.hasTargetDateTime
            ? '${chartType.id} には対象日時が必要です'
            : '${chartType.id} は対象日時を持ちません',
      );
    }
    if (targetDateTime != null && !targetDateTime!.isUtc) {
      throw ArgumentError.value(
        targetDateTime,
        'targetDateTime',
        'UTC の DateTime である必要があります',
      );
    }
    if (progressedDateTime != null) {
      if (chartType != ChartType.progressed) {
        throw ArgumentError.value(
          progressedDateTime,
          'progressedDateTime',
          'progressed 以外では progressed date を持ちません',
        );
      }
      if (!progressedDateTime!.isUtc) {
        throw ArgumentError.value(
          progressedDateTime,
          'progressedDateTime',
          'UTC の DateTime である必要があります',
        );
      }
    }
  }

  final ChartType chartType;

  /// もとになった出生情報。トランジット・プログレスでも必要（ハウスの基準地点
  /// と、クロスチャートの相手がネイタルであるため）。
  final BirthData birthData;

  /// このチャートの計算に使ったユリウス日（UT 基準）。
  final JulianDay julianDay;

  /// 対象日時（UTC）。ネイタルでは null。
  final DateTime? targetDateTime;

  /// セカンダリー・プログレスで実際に計算した日時（UTC）。
  /// progressed 以外では null。
  final DateTime? progressedDateTime;

  final List<PlanetPosition> planets;
  final List<AnglePosition> angles;

  /// ノースノードとサウスノード。使用した計算方式は各要素が持つ。
  final List<LunarNodePosition> nodes;

  /// Black Moon Lilith。計算対象外なら null。
  final LilithPosition? lilith;

  /// Part of Fortune。計算対象外なら null。
  final PartOfFortunePosition? partOfFortune;

  /// キロン。計算対象外なら null。
  final ChironPosition? chiron;

  /// 4 大小惑星。
  ///
  /// **表示するかどうかとは別。** 計算済みのものを表示フィルタで隠すのであって、
  /// 「画面に出ていない」という理由でここから落とさない（CLAUDE.md）。
  final List<AsteroidPosition> asteroids;

  /// このチャート内で成立したアスペクト。
  ///
  /// **表示フィルタを通す前の全件。** 「画面に出ていない」という理由で
  /// ここから落とさない（CLAUDE.md）。絞り込みは `AspectFilter` の仕事。
  ///
  /// 同一ペアに複数の種別が成立していれば、そのすべてが入る。
  final List<Aspect> aspects;

  /// 他のチャートとの間で成立したアスペクト。
  ///
  /// ネイタル単独では空。トランジットやプログレスと重ねたときに入る。
  final List<Aspect> crossChartAspects;

  /// 第 1〜12 ハウスのカスプ。**このチャート自身の瞬間のもの。**
  ///
  /// 各点の `house` がこのカスプで判定されているとは限らない。
  /// 判定の基準は [houseReference] を見る。
  final List<HouseCusp> cusps;

  /// 各点の `house` を**どのチャートのカスプで判定したか**。
  ///
  /// トランジットは**ネイタルのハウスで読む**（docs/decisions.md の `D-22`）ため、
  /// トランジットの点の `house` はネイタルのカスプで判定した番号になり、
  /// このチャート自身の [cusps] とは基準が違う。
  ///
  /// **番号だけでは後から解釈できない**ので、ハウス方式や座標系と同じように
  /// 計算結果へ同梱する。自分自身のカスプで判定した場合は [chartType] と同じ。
  ChartType get houseReference => _houseReference ?? chartType;

  final ChartType? _houseReference;

  /// 使用したハウス方式。
  final HouseSystem houseSystem;

  /// 使用した黄道。既定はトロピカル。
  final Zodiac zodiac;

  /// 計算済みの感受点をまとめて走査する。
  ///
  /// 在室ハウスの集計やアスペクト計算の対象はここから取る。
  /// 新しい種類が増えたらここに足せば、呼び出し側は変えなくて済む。
  Iterable<ChartPoint> get points => <ChartPoint>[
    ...planets,
    ...angles,
    ...nodes,
    ?lilith,
    ?partOfFortune,
    ?chiron,
    ...asteroids,
  ];

  /// 内部 ID で感受点を引く。見つからなければ null。
  ChartPoint? pointById(String id) {
    for (final point in points) {
      if (point.id == id) return point;
    }
    return null;
  }

  /// 天体を引く。計算対象に含まれていなければ null。
  PlanetPosition? planetOf(EphemerisBody body) {
    for (final planet in planets) {
      if (planet.body == body) return planet;
    }
    return null;
  }

  /// アングルを引く。計算対象に含まれていなければ null。
  AnglePosition? angleOf(AngleKind kind) {
    for (final angle in angles) {
      if (angle.kind == kind) return angle;
    }
    return null;
  }

  /// このチャートが自分自身のハウス分割を持つか。
  ///
  /// progressed は持たない（`D-14`）。円のハウスの線を描くかどうかの判断に使う。
  bool get hasOwnHouses => cusps.isNotEmpty;

  /// ハウス番号（1〜12）でカスプを引く。
  ///
  /// 自分自身のハウス分割を持たないチャートでは [StateError]。
  /// 在室ハウスは [houseReference] のチャートのカスプで判定してある。
  HouseCusp cuspOf(int house) {
    if (house < minHouseNumber || house > maxHouseNumber) {
      throw ArgumentError.value(house, 'house', 'ハウス番号は 1〜12 です');
    }
    if (cusps.isEmpty) {
      throw StateError(
        '${chartType.id} は自分自身のハウス分割を持ちません'
        '（在室判定は ${houseReference.id} のカスプ）',
      );
    }
    return cusps[house - 1];
  }

  /// そのハウスに在室している感受点。
  List<ChartPoint> pointsInHouse(int house) {
    if (house < minHouseNumber || house > maxHouseNumber) {
      throw ArgumentError.value(house, 'house', 'ハウス番号は 1〜12 です');
    }
    return points.where((point) => point.house == house).toList();
  }

  /// アスペクトを差し替えた複製を返す。
  ///
  /// アスペクトの計算にはチャート自身が要るので、点を組み立ててから
  /// 計算し、ここで詰め直す。
  HoroscopeChart withAspects({
    List<Aspect>? aspects,
    List<Aspect>? crossChartAspects,
  }) {
    return HoroscopeChart(
      chartType: chartType,
      birthData: birthData,
      julianDay: julianDay,
      planets: planets,
      angles: angles,
      cusps: cusps,
      houseSystem: houseSystem,
      nodes: nodes,
      lilith: lilith,
      partOfFortune: partOfFortune,
      chiron: chiron,
      asteroids: asteroids,
      aspects: aspects ?? this.aspects,
      crossChartAspects: crossChartAspects ?? this.crossChartAspects,
      zodiac: zodiac,
      targetDateTime: targetDateTime,
      progressedDateTime: progressedDateTime,
      houseReference: _houseReference,
    );
  }

  /// 同一チャート内とクロスチャートをまとめたもの。
  List<Aspect> get allAspects => <Aspect>[...aspects, ...crossChartAspects];

  /// 指定の点が関わるアスペクト。
  ///
  /// チャート上で天体をタップしたときの絞り込みに使う。
  /// **計算結果を絞り込むだけで、破棄はしない。**
  List<Aspect> aspectsInvolving(ChartPointRef ref) => allAspects
      .where((aspect) => aspect.involves(ref))
      .toList(growable: false);

  /// 同じ 2 点の間に成立したアスペクト。向きは問わない。
  ///
  /// **同一ペアに複数の種別が成立しうる**（120° は Trine でもあり
  /// Trinovile でもある）。詳細表示でその重複をそのまま見せるために使う。
  /// 主を選ぶのは `AspectOverlapResolver` の仕事で、ここでは選ばない。
  List<Aspect> aspectsForPair(ChartPointRef a, ChartPointRef b) => allAspects
      .where(
        (aspect) =>
            (aspect.from == a && aspect.to == b) ||
            (aspect.from == b && aspect.to == a),
      )
      .toList(growable: false);

  /// 在室判定の基準を検証する。
  ///
  /// 自分以外のチャートのカスプで判定するのは、**ネイタルへ重ねて読む**
  /// トランジット・プログレスの場合だけ（`D-22`）。ネイタル自身が他の
  /// チャートのハウスで判定されていたら、どこかで取り違えている。
  static void _requireHouseReference(ChartType? reference, ChartType own) {
    if (reference == null || reference == own) return;
    if (own == ChartType.natal) {
      throw ArgumentError.value(
        reference.id,
        'houseReference',
        'ネイタルは自分自身のカスプで在室判定します',
      );
    }
    if (reference != ChartType.natal) {
      throw ArgumentError.value(
        reference.id,
        'houseReference',
        '在室判定の基準にできるのは自分自身かネイタルだけです',
      );
    }
  }

  /// カスプが空のときの前提を検証する。
  ///
  /// 自分のハウス分割を持たないなら、在室ハウスはどこかから借りるしかない。
  /// 借り先が無いまま各点の `house` を埋めると、何のハウス番号なのか
  /// 分からないものが出力に残る。
  static void _requireCuspsForHouseReference(
    List<HouseCusp> cusps,
    ChartType? reference,
    ChartType own,
  ) {
    if (cusps.isNotEmpty) return;
    if (own == ChartType.natal) {
      throw ArgumentError.value(cusps.length, 'cusps', 'ネイタルは自分自身のカスプを持ちます');
    }
    if (reference == null || reference == own) {
      throw ArgumentError.value(
        cusps.length,
        'cusps',
        'カスプを持たないチャートは houseReference が必要です',
      );
    }
  }

  /// カスプを検証する。
  ///
  /// **空を許すのは「自分自身のハウス分割を行わないチャート」だけ。**
  /// progressed は進行 ASC / MC の求め方に方式が分かれるので分割を行わず
  /// （`D-14`）、在室ハウスはネイタルのカスプで判定する（`D-24`）。
  /// その場合は [houseReference] がネイタルを指している必要がある
  /// （[_requireHouseReference] が併せて検証する）。
  static void _requireCusps(List<HouseCusp> cusps) {
    if (cusps.isEmpty) return;
    if (cusps.length != houseCount) {
      throw ArgumentError.value(
        cusps.length,
        'cusps',
        'カスプは $houseCount 件である必要があります',
      );
    }
    for (var index = 0; index < houseCount; index++) {
      if (cusps[index].house != index + 1) {
        throw ArgumentError.value(
          cusps[index].house,
          'cusps[$index].house',
          'カスプは第 1 ハウスから順に並べてください',
        );
      }
    }
  }

  static void _requireNoDuplicateBodies(List<PlanetPosition> planets) {
    final seen = <EphemerisBody>{};
    for (final planet in planets) {
      if (!seen.add(planet.body)) {
        throw ArgumentError.value(planet.body, 'planets', '同じ天体が重複しています');
      }
    }
  }

  /// 同一チャート内のアスペクトが、本当にこのチャートの点どうしか。
  static void _requireSameChartAspects(
    List<Aspect> aspects,
    ChartType chartType,
  ) {
    for (final aspect in aspects) {
      if (aspect.isCrossChart) {
        throw ArgumentError.value(
          aspect,
          'aspects',
          'クロスチャートアスペクトは crossChartAspects に入れてください',
        );
      }
      if (aspect.from.chartType != chartType) {
        throw ArgumentError.value(
          aspect.from.chartType,
          'aspects',
          '別のチャート種別のアスペクトが混ざっています',
        );
      }
    }
  }

  /// クロスチャートアスペクトが、片側をこのチャートに持つか。
  static void _requireCrossChartAspects(
    List<Aspect> aspects,
    ChartType chartType,
  ) {
    for (final aspect in aspects) {
      if (!aspect.isCrossChart) {
        throw ArgumentError.value(
          aspect,
          'crossChartAspects',
          '同一チャート内のアスペクトは aspects に入れてください',
        );
      }
      if (aspect.from.chartType != chartType &&
          aspect.to.chartType != chartType) {
        throw ArgumentError.value(
          aspect,
          'crossChartAspects',
          'このチャートが関わらないアスペクトです',
        );
      }
    }
  }

  static void _requireNoDuplicateNodes(List<LunarNodePosition> nodes) {
    final seen = <LunarNodeDirection>{};
    for (final node in nodes) {
      if (!seen.add(node.direction)) {
        throw ArgumentError.value(node.direction, 'nodes', '同じ向きのノードが重複しています');
      }
    }
  }

  static void _requireNoDuplicateAsteroids(List<AsteroidPosition> asteroids) {
    final seen = <AsteroidType>{};
    for (final asteroid in asteroids) {
      if (!seen.add(asteroid.asteroidType)) {
        throw ArgumentError.value(
          asteroid.asteroidType,
          'asteroids',
          '同じ小惑星が重複しています',
        );
      }
    }
  }

  static void _requireNoDuplicateAngles(List<AnglePosition> angles) {
    final seen = <AngleKind>{};
    for (final angle in angles) {
      if (!seen.add(angle.kind)) {
        throw ArgumentError.value(angle.kind, 'angles', '同じアングルが重複しています');
      }
    }
  }

  @override
  String toString() =>
      'HoroscopeChart(${chartType.id}, '
      'JD ${julianDay.value}, ${houseSystem.id}, ${zodiac.id}, '
      '天体 ${planets.length} 件, アングル ${angles.length} 件)';
}
