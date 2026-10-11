/// チャートの計算状態と表示状態を分離する provider 群。
///
/// **この分離が Phase 4 の完了条件そのもの。**
/// 表示フィルタや選択状態を変えても、計算済みのチャートを作り直さない。
///
/// ```
/// 入力（出生情報・計算設定）
///   └─ natalChartProvider          … 計算結果。ここだけがエンジンを呼ぶ
///        ├─ visiblePointsProvider  … 表示フィルタを掛けたビュー
///        └─ visibleAspectsProvider … アスペクトフィルタを掛けたビュー
///
/// 表示状態（フィルタ・選択・チャート種別）
///   └─ 上のビューだけが依存する。natalChartProvider には依存されない
/// ```
///
/// `ref.watch` の向きがそのまま「何を変えたら何が再計算されるか」になる。
/// 表示 provider を計算 provider が参照しない限り、この性質は壊れない。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/time_zone.dart';
import '../domain/calculation/natal_chart_calculator.dart';
import '../domain/model/aspect.dart';
import '../domain/model/birth_data.dart';
import '../domain/model/chart_point.dart';
import '../domain/model/chart_point_ref.dart';
import '../domain/model/chart_type.dart';
import '../domain/model/horoscope_chart.dart';
import '../domain/settings/aspect_filter.dart';
import '../domain/settings/calculation_settings.dart';
import '../domain/settings/display_settings.dart';
import '../domain/settings/point_display_filter.dart';
import 'ephemeris_providers.dart';

// --------------------------------------------------------------------------
// 入力。変えるとチャートが作り直される。
// --------------------------------------------------------------------------

/// 現在のチャートのもとになる出生情報。
///
/// 未設定のうちは null。Phase 4 の入力画面で設定し、永続化する。
final birthDataProvider = StateProvider<BirthData?>((ref) => null);

/// 計算方式の設定。変えると結果の数値が変わる。
final calculationSettingsProvider = StateProvider<CalculationSettings>(
  (ref) => CalculationSettings.defaults(),
);

/// 出生時刻を UTC へ解決した結果。出生情報が未設定なら null。
///
/// **チャート側の警告表示に使う。** `isAmbiguous` が立つのは、入力された
/// 壁時計時刻が DST の切替にかかっていて UTC が一意に定まらない場合
/// （天文計算の前提が揺れるので、黙って進めずに画面へ出す）。
///
/// タイムゾーン ID が解決できないときは null を返す。実在の検証は
/// 入力画面が行っており、ここで例外を投げてもチャートが出せなくなるだけ。
final birthInstantProvider = Provider<ResolvedInstant?>((ref) {
  final birthData = ref.watch(birthDataProvider);
  if (birthData == null) return null;

  try {
    return TimeZoneService.resolve(
      zoneId: birthData.timeZoneId,
      localWallClock: birthData.localWallClock,
    );
  } on Object {
    return null;
  }
});

// --------------------------------------------------------------------------
// 計算結果。表示状態には依存しない。
// --------------------------------------------------------------------------

/// ネイタルチャート。
///
/// **表示に関する provider を一切 watch しない。** だから表示フィルタを
/// 変えても再計算されないし、計算結果が破棄されることもない。
///
/// 出生情報が未設定なら null を返す（エラーにはしない）。
final natalChartProvider = FutureProvider<HoroscopeChart?>((ref) async {
  final birthData = ref.watch(birthDataProvider);
  if (birthData == null) return null;

  // **エンジンの初期化を待つ。** 起動直後は保存済みの出生情報が復元された
  // 直後にここへ来るため、待たずに問い合わせると初期化と競合して
  // 「未初期化」で失敗する。
  await ref.watch(ephemerisInitializationProvider.future);

  final settings = ref.watch(calculationSettingsProvider);
  final gateway = ref.watch(ephemerisGatewayProvider);

  return NatalChartCalculator(gateway: gateway).calculate(
    birthData: birthData,
    houseSystem: settings.houseSystem,
    nodeType: settings.lunarNodeType,
    lilithType: settings.lilithType,
    partOfFortuneFormula: settings.partOfFortuneFormula,
    zodiac: settings.zodiac,
    orbProfile: settings.orbProfiles.forChart(ChartType.natal),
  );
});

// --------------------------------------------------------------------------
// 表示状態。変えても計算は走らない。
// --------------------------------------------------------------------------

/// チャート画面で選んでいる種別。
///
/// ネイタル／トランジット／プログレスは別機能ではなく表示の切替。
final selectedChartTypeProvider = StateProvider<ChartType>(
  (ref) => ChartType.natal,
);

/// 円に表示する感受点の絞り込み。既定は D-09。
final pointDisplayFilterProvider = StateProvider<PointDisplayFilter>(
  (ref) => DisplaySettings.defaults().pointFilter,
);

/// 円に引くアスペクト線の絞り込み。既定は D-10（メジャーのみ）。
final aspectFilterProvider = StateProvider<AspectFilter>(
  (ref) => DisplaySettings.defaults().aspectFilter,
);

/// アスペクト一覧の絞り込み。**円の線とは別の状態。**
///
/// 円は読めることを優先してメジャーだけを既定にしている（D-10）が、
/// 一覧は「絞り込んでいない素の状態」から始める（D-09 の「一覧画面では
/// 既定で全件見られるようにすれば情報量は失われない」に対応）。
/// 一覧でカテゴリを切り替えても円の線は変わらない。
///
/// 探索のための一時状態なので保存しない（`DisplaySettings` に入れていない）。
final aspectListFilterProvider = StateProvider<AspectFilter>(
  (ref) => AspectFilter.defaults(),
);

/// 一覧を選択中の感受点に関わるものだけへ絞るか。
final aspectListSelectedOnlyProvider = StateProvider<bool>((ref) => false);

/// 一覧を「円に表示中の感受点」だけへ絞るか。**既定で絞る。**
///
/// 円の感受点フィルタ（`pointDisplayFilterProvider`）は「どの点を読むか」の
/// 表明でもあるので、円から外した点のアスペクトが一覧に並ぶと読み筋から
/// 外れたものを数えることになる。切れば全件に戻せる（D-20）。
///
/// 絞るのは表示だけで、計算結果は減らない。見出しの「n / 全件」が
/// 隠している件数を示す。
final aspectListVisibleOnlyProvider = StateProvider<bool>((ref) => true);

/// チャート上で選択中の感受点。null なら未選択。
///
/// **表示制御にのみ使う。** 選択を変えても計算データは書き換わらない。
final selectedChartPointProvider = StateProvider<ChartPointRef?>((ref) => null);

// --------------------------------------------------------------------------
// 導出ビュー。計算結果と表示状態の両方に依存する。
// --------------------------------------------------------------------------

/// 表示フィルタを掛けた感受点。
///
/// 絞り込んだ結果であって、計算結果そのものではない。
/// もとの全件は `natalChartProvider` 側に残り続ける。
final visiblePointsProvider = Provider<List<ChartPoint>>((ref) {
  final chart = ref.watch(natalChartProvider).valueOrNull;
  if (chart == null) return const <ChartPoint>[];
  return ref.watch(pointDisplayFilterProvider).apply(chart.points);
});

/// アスペクトフィルタを掛けたアスペクト。
///
/// さらに、表示されていない感受点が絡むものも落とす。円に描かれていない点へ
/// 線が伸びるのを避けるため。計算結果は減らない。
final visibleAspectsProvider = Provider<List<Aspect>>((ref) {
  final chart = ref.watch(natalChartProvider).valueOrNull;
  if (chart == null) return const <Aspect>[];

  final visibleIds = ref
      .watch(visiblePointsProvider)
      .map((point) => point.id)
      .toSet();

  return ref
      .watch(aspectFilterProvider)
      .apply(chart.aspects)
      .where(
        (aspect) =>
            visibleIds.contains(aspect.from.pointId) &&
            visibleIds.contains(aspect.to.pointId),
      )
      .toList(growable: false);
});

/// 一覧に出すアスペクト。**カテゴリ順、その中でオーブの狭い順に並べる。**
///
/// 円のフィルタ（`visibleAspectsProvider`）とは独立。アスペクトの種別は
/// 一覧側のフィルタで決まる一方、**感受点は既定で円の表示に揃える**
/// （`aspectListVisibleOnlyProvider`、D-20）。切れば全件に戻る。
///
/// オーブだけで並べると、許容オーブの狭い種別（9 ハーモニックは 1.0°）が
/// 構造的に上位を占め、許容 8° のコンジャンクションが下へ沈む。
/// カテゴリで区切ってからオーブで並べると、カテゴリの切替と並びが一致する
/// （docs/decisions.md の D-19）。
///
/// 並び順は表示上の選択であって、占星術的な強さの断定ではない。
final listedAspectsProvider = Provider<List<Aspect>>((ref) {
  final chart = ref.watch(natalChartProvider).valueOrNull;
  if (chart == null) return const <Aspect>[];

  var aspects = ref.watch(aspectListFilterProvider).apply(chart.aspects);

  if (ref.watch(aspectListVisibleOnlyProvider)) {
    final visibleIds = ref
        .watch(visiblePointsProvider)
        .map((point) => point.id)
        .toSet();
    aspects = aspects
        .where(
          (aspect) =>
              visibleIds.contains(aspect.from.pointId) &&
              visibleIds.contains(aspect.to.pointId),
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
      final byCategory =
          a.category.priority.compareTo(b.category.priority);
      return byCategory != 0 ? byCategory : a.orb.compareTo(b.orb);
    });
  return List<Aspect>.unmodifiable(sorted);
});

/// 選択中の感受点に関係するアスペクト。未選択なら空。
///
/// タップで「関連アスペクトだけを見る」導線に使う。
final selectedPointAspectsProvider = Provider<List<Aspect>>((ref) {
  final selected = ref.watch(selectedChartPointProvider);
  if (selected == null) return const <Aspect>[];

  return ref
      .watch(visibleAspectsProvider)
      .where((aspect) => aspect.involves(selected))
      .toList(growable: false);
});
