/// 「ネイタルに重ねているチャート」を 1 つの概念として扱う provider 群。
///
/// トランジットと progressed は**重ね方が同じ**なので、円の外側の環・
/// クロスチャートアスペクト・要約・一覧の導線はすべて共通にする。
/// 種別ごとに同じ provider を 2 組持つと、片方だけ直す事故が起きる。
///
/// ```
/// selectedChartTypeProvider
///   └─ overlayChartProvider          … natal 表示では null
///        ├─ crossChartAspectsProvider      … 計算結果の取り出し口
///        ├─ visibleCrossChartAspectsProvider … 円に線を引くぶん
///        └─ listedCrossChartAspectsProvider  … 一覧に並べるぶん
/// ```
///
/// **ネイタル表示では重ねているものが無い**ので、どの provider も空を返し、
/// 外側のチャートの計算も走らない。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/model/aspect.dart';
import '../domain/model/chart_point.dart';
import '../domain/model/chart_type.dart';
import '../domain/model/horoscope_chart.dart';
import 'chart_providers.dart';
import 'progression_providers.dart';
import 'transit_providers.dart';

/// いま重ねているチャートの種別。ネイタル表示では null。
final overlayChartTypeProvider = Provider<ChartType?>((ref) {
  final selected = ref.watch(selectedChartTypeProvider);
  return selected == ChartType.natal ? null : selected;
});

/// いま重ねているチャート。ネイタル表示では常に `data(null)`。
///
/// **ネイタルを見ている間は外側を計算しない。** 必要になった時点で
/// 対応する provider を watch する。
final overlayChartProvider = Provider<AsyncValue<HoroscopeChart?>>((ref) {
  return switch (ref.watch(overlayChartTypeProvider)) {
    null => const AsyncValue<HoroscopeChart?>.data(null),
    ChartType.transit => ref.watch(transitChartProvider),
    ChartType.progressed => ref.watch(progressedChartProvider),
    ChartType.natal => const AsyncValue<HoroscopeChart?>.data(null),
  };
});

/// ネイタルと重ねたチャートの間のアスペクト。未計算なら空。
///
/// 円に線を引くかどうかのフィルタは別（表示状態）。ここは計算結果の
/// 取り出し口。
final crossChartAspectsProvider = Provider<List<Aspect>>((ref) {
  final overlay = ref.watch(overlayChartProvider).valueOrNull;
  return overlay?.crossChartAspects ?? const <Aspect>[];
});

/// 外側の環に描く感受点。
///
/// 感受点フィルタはネイタルと共用する。円に出す点の好みは
/// チャート種別で変わらないので、別の設定を増やさない。
final visibleOverlayPointsProvider = Provider<List<ChartPoint>>((ref) {
  final chart = ref.watch(overlayChartProvider).valueOrNull;
  if (chart == null) return const <ChartPoint>[];
  return ref.watch(pointDisplayFilterProvider).apply(chart.points);
});

/// 円に線を引くクロスチャートアスペクト。
///
/// 種別のフィルタは円の線のもの（`aspectFilterProvider`、既定はメジャー）を
/// 使う。さらに、どちらかの端が円に出ていないものは落とす。
final visibleCrossChartAspectsProvider = Provider<List<Aspect>>((ref) {
  final aspects = ref.watch(crossChartAspectsProvider);
  if (aspects.isEmpty) return const <Aspect>[];

  final natalIds = ref
      .watch(visiblePointsProvider)
      .map((point) => point.id)
      .toSet();
  final overlayIds = ref
      .watch(visibleOverlayPointsProvider)
      .map((point) => point.id)
      .toSet();

  return ref
      .watch(aspectFilterProvider)
      .apply(aspects)
      .where(
        (aspect) =>
            natalIds.contains(aspect.from.pointId) &&
            overlayIds.contains(aspect.to.pointId),
      )
      .toList(growable: false);
});

/// 選択中の点と、重ねたチャートの間のアスペクト。
///
/// **ネイタル表示では空。** 重ねているものが無いときに出すと
/// 「いつの配置の話なのか」が分からなくなる。
///
/// 同一チャート内のアスペクト（`selectedPointAspectsProvider`）とは
/// **混ぜない。** 画面側で別の見出しに分けて出す。どちらのチャートの
/// 相手なのかが混ざると、度数を読み違える。
///
/// `involves` はチャート種別まで見て一致を判定するので、ネイタルの太陽と
/// トランジットの太陽は別の点として扱われる。
final selectedPointCrossChartAspectsProvider = Provider<List<Aspect>>((ref) {
  final selected = ref.watch(selectedChartPointProvider);
  if (selected == null) return const <Aspect>[];
  if (ref.watch(overlayChartTypeProvider) == null) return const <Aspect>[];

  return ref
      .watch(visibleCrossChartAspectsProvider)
      .where((aspect) => aspect.involves(selected))
      .toList(growable: false);
});

/// アスペクト一覧に重ねたチャートとのアスペクトを含めるか。**既定で含める。**
///
/// **効くのは重ねているときだけ。** ネイタル表示では一覧にも出さないので、
/// 画面にもこのトグルを出さない。
///
/// 探索のための一時状態なので保存しない（`aspectListFilterProvider` と同じ）。
final aspectListIncludeOverlayProvider = StateProvider<bool>((ref) => true);

/// 一覧に出すクロスチャートアスペクト。
///
/// 絞り込みと並びは一覧のネイタルぶんと揃える（カテゴリ順 → オーブの
/// 狭い順。docs/decisions.md の `D-19`）。**ネイタルぶんとは別の
/// まとまりとして画面へ出す。** 相手がどちらのチャートの点かが混ざると
/// 度数を読み違える。
final listedCrossChartAspectsProvider = Provider<List<Aspect>>((ref) {
  if (ref.watch(overlayChartTypeProvider) == null) return const <Aspect>[];
  if (!ref.watch(aspectListIncludeOverlayProvider)) return const <Aspect>[];

  var aspects = ref
      .watch(aspectListFilterProvider)
      .apply(ref.watch(crossChartAspectsProvider));

  if (ref.watch(aspectListVisibleOnlyProvider)) {
    final natalIds = ref
        .watch(visiblePointsProvider)
        .map((point) => point.id)
        .toSet();
    final overlayIds = ref
        .watch(visibleOverlayPointsProvider)
        .map((point) => point.id)
        .toSet();
    aspects = aspects
        .where(
          (aspect) =>
              natalIds.contains(aspect.from.pointId) &&
              overlayIds.contains(aspect.to.pointId),
        )
        .toList(growable: false);
  }

  final selected = ref.watch(selectedChartPointProvider);
  if (selected != null && ref.watch(aspectListSelectedOnlyProvider)) {
    aspects = aspects
        .where((aspect) => aspect.involves(selected))
        .toList(growable: false);
  }

  final sorted = <Aspect>[...aspects]
    ..sort((a, b) {
      final byCategory = a.category.priority.compareTo(b.category.priority);
      return byCategory != 0 ? byCategory : a.orb.compareTo(b.orb);
    });
  return List<Aspect>.unmodifiable(sorted);
});

/// いま見ているチャート。種別セレクタに従う。
///
/// ネイタル表示ならネイタル、重ねているならそのチャート。
/// 一覧画面が「どのチャートの一覧か」を決めるのに使う。
final selectedChartProvider = Provider<AsyncValue<HoroscopeChart?>>((ref) {
  return ref.watch(overlayChartTypeProvider) == null
      ? ref.watch(natalChartProvider)
      : ref.watch(overlayChartProvider);
});

/// 在室ハウスの判定に使われたカスプを持つチャート。
///
/// トランジットと progressed はネイタルのハウスで読む（`D-22`・`D-24`）ので、
/// ハウスの一覧はネイタルのカスプで並べる。番号の基準と並べるカスプが
/// 食い違うと読み違える。
final houseReferenceChartProvider = Provider<HoroscopeChart?>((ref) {
  final chart = ref.watch(selectedChartProvider).valueOrNull;
  if (chart == null) return null;
  if (chart.houseReference == chart.chartType) return chart;
  return ref.watch(natalChartProvider).valueOrNull;
});
