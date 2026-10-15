/// 設定に従って感受点を組み立てる。
///
/// 責務は 2 つ。
///
/// 1. **設定から計算対象を決める** — ノードと Lilith は方式ごとに
///    エンジンへの問い合わせ先が変わる
/// 2. **導出点を算出する** — DSC / IC / Anti-Vertex / サウスノード /
///    Part of Fortune はエンジンへ問い合わせず、他の点から求める
///
/// チャート種別に依存しないので、ネイタル・トランジット・プログレスの
/// どの計算からも同じものを使う。
library;

import '../../core/angle.dart';
import '../ephemeris/ephemeris_body.dart';
import '../ephemeris/ephemeris_gateway.dart';
import '../model/angle_kind.dart';
import '../model/asteroid_type.dart';
import '../model/chart_point.dart';
import '../model/house_cusp.dart';
import '../model/lunar_node_direction.dart';
import '../settings/house_system.dart';
import '../settings/lilith_type.dart';
import '../settings/lunar_node_type.dart';
import '../settings/part_of_fortune_formula.dart';
import 'house_calculator.dart';

class PointCalculator {
  const PointCalculator({
    HouseCalculator houseCalculator = const HouseCalculator(),
  }) : _houseCalculator = houseCalculator;

  final HouseCalculator _houseCalculator;

  /// 主要 10 天体。宣言順に並べて出力を安定させる。
  static final List<EphemerisBody> majorPlanets =
      List<EphemerisBody>.unmodifiable(
        EphemerisBody.values.where(PlanetPosition.majorPlanets.contains),
      );

  /// エンジンが直接返すアングル。
  ///
  /// 対向（DSC / IC / Anti-Vertex）はここから 180° で導出するので含めない。
  static const List<AngleKind> engineAngles = <AngleKind>[
    AngleKind.ascendant,
    AngleKind.midheaven,
    AngleKind.vertex,
  ];

  /// 設定に従って、エンジンへ問い合わせるべき天体の一覧を返す。
  ///
  /// ノードと Lilith は選ばれた方式の分だけを問い合わせる。使わない方式まで
  /// 取得すると、fixture の再生で「記録に無い」例外を招くだけで益がない。
  ///
  /// 小惑星と Chiron は常に計算する。表示するかどうかは別の状態なので、
  /// 「画面に出ていない」という理由で計算を省かない（CLAUDE.md）。
  static List<EphemerisBody> bodiesFor({
    required LunarNodeType nodeType,
    required LilithType lilithType,
  }) {
    return <EphemerisBody>[
      ...majorPlanets,
      nodeType.body,
      lilithType.body,
      ChironPosition.body,
      for (final type in AsteroidType.values) type.body,
    ];
  }

  List<PlanetPosition> planets({
    required Map<EphemerisBody, EphemerisPosition> positions,
    required List<HouseCusp> cusps,
  }) {
    return <PlanetPosition>[
      for (final body in majorPlanets)
        PlanetPosition(
          body: body,
          longitude: _require(positions, body).longitude,
          latitude: _require(positions, body).latitude,
          distanceAu: _require(positions, body).distanceAu,
          longitudeSpeedPerDay: _require(positions, body).longitudeSpeedPerDay,
          house: _houseCalculator.houseOf(
            _require(positions, body).longitude,
            cusps,
          ),
        ),
    ];
  }

  /// 6 アングルを組み立てる。
  ///
  /// エンジンが返す 3 点と、それぞれの 180° 反対を交互に並べる。
  ///
  /// [definitionalHouses] を false にすると、ASC / MC / DSC / IC の
  /// **定義上のハウス番号（1 / 10 / 7 / 4）を使わず**、[cusps] での在室判定に
  /// 回す。ASC が第 1 ハウスの起点なのは「自分のチャートの中」の話であって、
  /// **他のチャートのハウスへ重ねたアングルはどこにでも来る**
  /// （ネイタルのハウスで読むトランジットの ASC など。`D-02`・`D-22`）。
  List<AnglePosition> angles({
    required EphemerisHouses houses,
    required List<HouseCusp> cusps,
    required HouseSystem houseSystem,
    bool definitionalHouses = true,
  }) {
    int houseOf(AngleKind kind, double longitude) => definitionalHouses
        ? _houseCalculator.houseOfAngle(
            kind: kind,
            longitude: longitude,
            cusps: cusps,
            system: houseSystem,
          )
        : _houseCalculator.houseOf(longitude, cusps);

    final result = <AnglePosition>[];

    for (final kind in engineAngles) {
      final longitude = switch (kind) {
        AngleKind.ascendant => houses.ascendant,
        AngleKind.midheaven => houses.midheaven,
        AngleKind.vertex => houses.vertex,
        _ => throw StateError('${kind.id} はエンジンから直接取得しません'),
      };

      final source = AnglePosition(
        kind: kind,
        longitude: longitude,
        house: houseOf(kind, longitude),
        definitionalHouse: definitionalHouses,
      );
      result.add(source);

      final oppositeKind = kind.opposite;
      result.add(
        AnglePosition.oppositeOf(
          source,
          house: houseOf(oppositeKind, source.longitude + halfCircleDegrees),
          definitionalHouse: definitionalHouses,
        ),
      );
    }

    return result;
  }

  /// ノースノードと、そこから導出したサウスノード。
  List<LunarNodePosition> nodes({
    required Map<EphemerisBody, EphemerisPosition> positions,
    required List<HouseCusp> cusps,
    required LunarNodeType nodeType,
  }) {
    final position = _require(positions, nodeType.body);
    final north = LunarNodePosition(
      direction: LunarNodeDirection.north,
      nodeType: nodeType,
      longitude: position.longitude,
      longitudeSpeedPerDay: position.longitudeSpeedPerDay,
      house: _houseCalculator.houseOf(position.longitude, cusps),
    );
    final southLongitude = normalizeDegrees(
      north.longitude + halfCircleDegrees,
    );
    return <LunarNodePosition>[
      north,
      LunarNodePosition.southOf(
        north,
        house: _houseCalculator.houseOf(southLongitude, cusps),
      ),
    ];
  }

  LilithPosition lilith({
    required Map<EphemerisBody, EphemerisPosition> positions,
    required List<HouseCusp> cusps,
    required LilithType lilithType,
  }) {
    final position = _require(positions, lilithType.body);
    return LilithPosition(
      type: lilithType,
      longitude: position.longitude,
      longitudeSpeedPerDay: position.longitudeSpeedPerDay,
      house: _houseCalculator.houseOf(position.longitude, cusps),
    );
  }

  ChironPosition chiron({
    required Map<EphemerisBody, EphemerisPosition> positions,
    required List<HouseCusp> cusps,
  }) {
    final position = _require(positions, ChironPosition.body);
    return ChironPosition(
      longitude: position.longitude,
      latitude: position.latitude,
      distanceAu: position.distanceAu,
      longitudeSpeedPerDay: position.longitudeSpeedPerDay,
      house: _houseCalculator.houseOf(position.longitude, cusps),
    );
  }

  List<AsteroidPosition> asteroids({
    required Map<EphemerisBody, EphemerisPosition> positions,
    required List<HouseCusp> cusps,
  }) {
    return <AsteroidPosition>[
      for (final type in AsteroidType.values)
        AsteroidPosition(
          asteroidType: type,
          longitude: _require(positions, type.body).longitude,
          latitude: _require(positions, type.body).latitude,
          distanceAu: _require(positions, type.body).distanceAu,
          longitudeSpeedPerDay: _require(
            positions,
            type.body,
          ).longitudeSpeedPerDay,
          house: _houseCalculator.houseOf(
            _require(positions, type.body).longitude,
            cusps,
          ),
        ),
    ];
  }

  /// Part of Fortune。**ASC・太陽・月が揃ってから呼ぶ。**
  ///
  /// エンジンへ問い合わせず、3 点から算出する。
  PartOfFortunePosition partOfFortune({
    required List<AnglePosition> angles,
    required List<PlanetPosition> planets,
    required List<HouseCusp> cusps,
    required PartOfFortuneFormula formula,
  }) {
    final ascendant = angles
        .firstWhere(
          (angle) => angle.kind == AngleKind.ascendant,
          orElse: () => throw StateError('ASC がないと Part of Fortune を出せません'),
        )
        .longitude;
    final sun = _planetLongitude(planets, EphemerisBody.sun);
    final moon = _planetLongitude(planets, EphemerisBody.moon);

    final provisional = PartOfFortunePosition.from(
      formula: formula,
      ascendantLongitude: ascendant,
      sunLongitude: sun,
      moonLongitude: moon,
    );

    // 在室ハウスは算出した黄経に対して判定する。
    return PartOfFortunePosition(
      formula: provisional.formula,
      isDayChart: provisional.isDayChart,
      longitude: provisional.longitude,
      house: _houseCalculator.houseOf(provisional.longitude, cusps),
    );
  }

  EphemerisPosition _require(
    Map<EphemerisBody, EphemerisPosition> positions,
    EphemerisBody body,
  ) {
    final position = positions[body];
    if (position == null) {
      throw StateError('${body.id} の位置が計算結果に含まれていません');
    }
    return position;
  }

  double _planetLongitude(List<PlanetPosition> planets, EphemerisBody body) {
    for (final planet in planets) {
      if (planet.body == body) return planet.longitude;
    }
    throw StateError('${body.id} がないと Part of Fortune を出せません');
  }
}
