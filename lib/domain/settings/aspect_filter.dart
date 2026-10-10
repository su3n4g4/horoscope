/// 表示するアスペクトの絞り込み。
///
/// **計算済みのアスペクトを隠すための設定で、計算を省くためのものではない。**
/// 「画面に出ていない」という理由で計算結果を破棄しない（CLAUDE.md）。
/// AI 出力の絞り込みは別の状態として持つ（表示フィルタとは独立）。
///
/// カテゴリ単位と個別の [AspectType] 単位の両方で切り替えられる。
/// 個別の無効化はカテゴリより優先する（カテゴリを有効にしたうえで
/// 特定の種別だけ外せる）。
library;

import '../model/aspect.dart';
import '../model/aspect_category.dart';
import '../model/aspect_type.dart';
import '../model/chart_point.dart';
import '../model/chart_point_ref.dart';

/// 「天体」とみなす感受点の内部 ID。
///
/// `astrology-reference` skill の「ネイタル内部」の記述に合わせている。
/// skill は計算対象を「主要 10 天体どうし」と「天体と ASC / MC / DSC / IC /
/// Vertex / ノード / Lilith / Part of Fortune / Chiron / 小惑星の組み合わせ」と
/// 書いており、**Chiron と小惑星は後者の側**に挙げられている。
/// そのためここでは主要 10 天体だけを「天体」とする。
///
/// この線引きを変えたい場合（Chiron と小惑星も天体として扱うなど）は、
/// この集合に足すだけで済む。
final Set<String> majorPlanetPointIds = Set<String>.unmodifiable(
  PlanetPosition.majorPlanets.map((body) => body.id),
);

/// [ref] が主要 10 天体を指すか。
bool isMajorPlanetPoint(ChartPointRef ref) =>
    majorPlanetPointIds.contains(ref.pointId);

/// 感受点どうしのアスペクトか（どちらも主要 10 天体でない）。
bool isSensitivePointPair(Aspect aspect) =>
    !isMajorPlanetPoint(aspect.from) && !isMajorPlanetPoint(aspect.to);

class AspectFilter {
  const AspectFilter({
    this.enabledCategories = AspectCategory.values,
    this.disabledTypes = const <AspectType>{},
    this.includeSensitivePointPairs = false,
  });

  /// 既定の表示設定。
  ///
  /// カテゴリの既定（メジャーのみ等）は presentation 層が決める
  /// （docs/decisions.md の D-10）。ここでの既定は「全カテゴリ有効、
  /// 感受点どうしは非表示」で、D-07 の回答に対応する。
  factory AspectFilter.defaults() => const AspectFilter();

  /// 表示するカテゴリ。
  final List<AspectCategory> enabledCategories;

  /// カテゴリが有効でも個別に外す種別。
  final Set<AspectType> disabledTypes;

  /// 感受点どうしのアスペクトを含めるか（D-07）。
  ///
  /// 既定は false。計算は行われているので、true にすれば即座に現れる。
  final bool includeSensitivePointPairs;

  bool allowsCategory(AspectCategory category) =>
      enabledCategories.contains(category);

  bool allowsType(AspectType type) =>
      allowsCategory(type.category) && !disabledTypes.contains(type);

  /// このアスペクトを表示するか。
  bool allows(Aspect aspect) {
    if (!allowsType(aspect.type)) return false;
    if (!includeSensitivePointPairs && isSensitivePointPair(aspect)) {
      return false;
    }
    return true;
  }

  /// 絞り込んだ結果を返す。**もとのリストは変更しない。**
  List<Aspect> apply(Iterable<Aspect> aspects) =>
      aspects.where(allows).toList(growable: false);

  AspectFilter withCategories(List<AspectCategory> categories) => AspectFilter(
        enabledCategories: categories,
        disabledTypes: disabledTypes,
        includeSensitivePointPairs: includeSensitivePointPairs,
      );

  AspectFilter withTypeEnabled(AspectType type, bool enabled) {
    final next = <AspectType>{...disabledTypes};
    if (enabled) {
      next.remove(type);
    } else {
      next.add(type);
    }
    return AspectFilter(
      enabledCategories: enabledCategories,
      disabledTypes: next,
      includeSensitivePointPairs: includeSensitivePointPairs,
    );
  }

  AspectFilter withSensitivePointPairs(bool include) => AspectFilter(
        enabledCategories: enabledCategories,
        disabledTypes: disabledTypes,
        includeSensitivePointPairs: include,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AspectFilter &&
          other.includeSensitivePointPairs == includeSensitivePointPairs &&
          _sameItems(other.enabledCategories, enabledCategories) &&
          _sameItems(other.disabledTypes, disabledTypes);

  @override
  int get hashCode => Object.hash(
        includeSensitivePointPairs,
        Object.hashAllUnordered(enabledCategories),
        Object.hashAllUnordered(disabledTypes),
      );

  /// 順序を問わず同じ要素か。カテゴリの並びは表示順でしかない。
  static bool _sameItems<T>(Iterable<T> a, Iterable<T> b) {
    final left = a.toSet();
    final right = b.toSet();
    return left.length == right.length && left.containsAll(right);
  }
}
