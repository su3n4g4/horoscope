/// 同一ペアに複数成立したアスペクトを「主」と「重複候補」にまとめる。
///
/// **候補を捨てない。** 120° は Trine でもあり Trinovile でもあるという事実
/// そのものに意味があるので、主を決めたあとも [ResolvedAspect.alternatives] に
/// 残す（docs/decisions.md の D-06）。
library;

import '../model/aspect.dart';
import '../model/chart_point_ref.dart';
import '../settings/aspect_overlap_policy.dart';

/// 1 ペアぶんの解決結果。
class ResolvedAspect {
  ResolvedAspect({required this.primary, required this.alternatives});

  /// 表示上の主となるアスペクト。
  final Aspect primary;

  /// 同じペアに同時に成立した他の候補。空のこともある。
  ///
  /// **捨てずに保持する。** 一覧の詳細表示や AI 出力はここも使う。
  final List<Aspect> alternatives;

  /// 主と候補をまとめたもの。
  List<Aspect> get all => <Aspect>[primary, ...alternatives];

  /// 複数の種別が同時に成立していたか。
  bool get hasOverlap => alternatives.isNotEmpty;

  ChartPointRef get from => primary.from;
  ChartPointRef get to => primary.to;

  @override
  String toString() =>
      hasOverlap ? '$primary (+${alternatives.length} 候補)' : primary.toString();
}

class AspectOverlapResolver {
  const AspectOverlapResolver({
    this.policy = AspectOverlapPolicy.defaultPolicy,
  });

  final AspectOverlapPolicy policy;

  /// ペアごとにまとめ、方針に従って主を選ぶ。
  ///
  /// 入力の件数と、出力の [ResolvedAspect.all] の総数は必ず一致する
  /// （どのアスペクトも失われない）。
  List<ResolvedAspect> resolve(Iterable<Aspect> aspects) {
    final grouped = <(ChartPointRef, ChartPointRef), List<Aspect>>{};
    for (final aspect in aspects) {
      grouped
          .putIfAbsent((aspect.from, aspect.to), () => <Aspect>[])
          .add(aspect);
    }

    final result = <ResolvedAspect>[];
    for (final candidates in grouped.values) {
      final sorted = <Aspect>[...candidates]..sort(_compare);
      result.add(
        ResolvedAspect(
          primary: sorted.first,
          alternatives: sorted.skip(1).toList(growable: false),
        ),
      );
    }
    return result;
  }

  /// 主にふさわしい順に並べる比較。小さいほど主に近い。
  int _compare(Aspect a, Aspect b) {
    return switch (policy) {
      AspectOverlapPolicy.categoryPriority => _byCategoryThenOrb(a, b),
      AspectOverlapPolicy.narrowestOrb => _byOrbThenCategory(a, b),
    };
  }

  int _byCategoryThenOrb(Aspect a, Aspect b) {
    final byCategory = a.category.priority.compareTo(b.category.priority);
    if (byCategory != 0) return byCategory;
    final byOrb = a.orb.compareTo(b.orb);
    if (byOrb != 0) return byOrb;
    return a.type.index.compareTo(b.type.index);
  }

  int _byOrbThenCategory(Aspect a, Aspect b) {
    final byOrb = a.orb.compareTo(b.orb);
    if (byOrb != 0) return byOrb;
    final byCategory = a.category.priority.compareTo(b.category.priority);
    if (byCategory != 0) return byCategory;
    return a.type.index.compareTo(b.type.index);
  }
}
