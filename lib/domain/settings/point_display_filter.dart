/// チャートに表示する感受点の絞り込み。
///
/// **計算済みの感受点を隠すための設定で、計算を省くためのものではない。**
/// 「画面に出ていない」という理由で計算結果を破棄しない（CLAUDE.md）。
///
/// ASC / MC / DSC / IC は常に表示する。チャートの骨格であり、
/// 初回要件定義の表示 ON/OFF の一覧にも含まれていない。
library;

import '../model/asteroid_type.dart';
import '../model/angle_kind.dart';
import '../model/chart_point.dart';

/// 表示を一括で切り替える単位。
///
/// 初回要件定義の「表示設定 > 天体・感受点」の項目に対応する。
enum ChartPointGroup {
  majorPlanets('majorPlanets'),
  nodes('nodes'),
  lilith('lilith'),
  chiron('chiron'),
  partOfFortune('partOfFortune'),

  /// Vertex と Anti-Vertex。他のアングルと違い個別に切り替える。
  vertex('vertex'),

  asteroids('asteroids');

  const ChartPointGroup(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  static ChartPointGroup fromId(String id) => values.firstWhere(
        (group) => group.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知の表示グループです'),
      );
}

/// この感受点が属する表示グループ。常に表示する点では null。
ChartPointGroup? groupOf(ChartPoint point) {
  return switch (point) {
    PlanetPosition() => ChartPointGroup.majorPlanets,
    LunarNodePosition() => ChartPointGroup.nodes,
    LilithPosition() => ChartPointGroup.lilith,
    ChironPosition() => ChartPointGroup.chiron,
    PartOfFortunePosition() => ChartPointGroup.partOfFortune,
    AsteroidPosition() => ChartPointGroup.asteroids,
    AnglePosition(:final kind) =>
      kind == AngleKind.vertex || kind == AngleKind.antiVertex
          ? ChartPointGroup.vertex
          : null,
  };
}

class PointDisplayFilter {
  const PointDisplayFilter({
    required this.enabledGroups,
    this.enabledAsteroids = const <AsteroidType>{},
  });

  /// 既定の表示（docs/decisions.md の D-09）。
  ///
  /// 主要 10 天体 + アングル + Node のみ。Lilith・Part of Fortune・Chiron・
  /// 小惑星・Vertex は既定で隠す。円に載る点が増えるとラベルが重なって
  /// 読めなくなるため、初期状態を軽くして必要なものを足す方向にする。
  factory PointDisplayFilter.defaults() => const PointDisplayFilter(
        enabledGroups: <ChartPointGroup>{
          ChartPointGroup.majorPlanets,
          ChartPointGroup.nodes,
        },
      );

  /// すべて表示する。一覧画面の既定（Phase 7）。
  factory PointDisplayFilter.all() => PointDisplayFilter(
        enabledGroups: ChartPointGroup.values.toSet(),
        enabledAsteroids: AsteroidType.values.toSet(),
      );

  final Set<ChartPointGroup> enabledGroups;

  /// 小惑星は個別にも切り替えられる。グループが無効ならここも効かない。
  final Set<AsteroidType> enabledAsteroids;

  bool allowsGroup(ChartPointGroup group) => enabledGroups.contains(group);

  /// この感受点を表示するか。
  bool allows(ChartPoint point) {
    final group = groupOf(point);
    // ASC / MC / DSC / IC は常に表示する。
    if (group == null) return true;
    if (!allowsGroup(group)) return false;
    if (point is AsteroidPosition) {
      return enabledAsteroids.contains(point.asteroidType);
    }
    return true;
  }

  /// 絞り込んだ結果を返す。**もとのリストは変更しない。**
  List<ChartPoint> apply(Iterable<ChartPoint> points) =>
      points.where(allows).toList(growable: false);

  PointDisplayFilter withGroupEnabled(ChartPointGroup group, bool enabled) {
    final next = <ChartPointGroup>{...enabledGroups};
    if (enabled) {
      next.add(group);
    } else {
      next.remove(group);
    }
    return PointDisplayFilter(
      enabledGroups: next,
      enabledAsteroids: enabledAsteroids,
    );
  }

  PointDisplayFilter withAsteroidEnabled(AsteroidType type, bool enabled) {
    final next = <AsteroidType>{...enabledAsteroids};
    if (enabled) {
      next.add(type);
    } else {
      next.remove(type);
    }
    return PointDisplayFilter(
      enabledGroups: enabledGroups,
      enabledAsteroids: next,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PointDisplayFilter &&
          _sameSet(other.enabledGroups, enabledGroups) &&
          _sameSet(other.enabledAsteroids, enabledAsteroids);

  @override
  int get hashCode => Object.hash(
        Object.hashAllUnordered(enabledGroups),
        Object.hashAllUnordered(enabledAsteroids),
      );

  static bool _sameSet<T>(Set<T> a, Set<T> b) =>
      a.length == b.length && a.containsAll(b);
}
