/// トランジットの対象日時と計算結果の provider 群。
///
/// 対象日時は**入力**であって表示状態ではない。変えればトランジットは
/// 計算し直される。一方でネイタルは `targetDateTimeProvider` を watch
/// しないので、日付をいくら動かしてもネイタルは再計算されない。
///
/// ```
/// targetDateTimeProvider（入力）
///   └─ transitChartProvider      … 対象日時のトランジット。再計算される
///        └─ natalChartProvider   … ネイタル。対象日時には依存しない
/// ```
///
/// 既定は現在日時・移動単位 1 日（docs/decisions.md の `D-12`）。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/calculation/transit_chart_calculator.dart';
import '../domain/model/aspect.dart';
import '../domain/model/chart_point.dart';
import '../domain/model/chart_type.dart';
import '../domain/model/horoscope_chart.dart';
import '../domain/settings/date_step.dart';
import 'chart_providers.dart';
import 'ephemeris_providers.dart';

/// 日付移動の単位。既定は 1 日（`D-12`）。
final dateStepProvider = StateProvider<DateStep>((ref) => DateStep.defaultStep);

/// 現在日時（UTC）を返す時計。
///
/// `DateTime.now()` を直接呼ばずにここを通す。テストでは override で
/// 固定した瞬間に差し替えられる（fixture に記録した日時でしか
/// トランジットを計算できないため）。
final clockProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

/// トランジットの対象日時（UTC）。
///
/// 既定は現在日時（`D-12`）。「今どうなっているか」が見る動機なので、
/// 開いた瞬間に現在が出る。
///
/// **保持は UTC。** 画面表示のときだけ基準地点のタイムゾーンへ直す。
/// 端末のローカル時刻をこの層へ持ち込まない。
final targetDateTimeProvider =
    NotifierProvider<TargetDateTimeController, DateTime>(
      TargetDateTimeController.new,
    );

class TargetDateTimeController extends Notifier<DateTime> {
  @override
  DateTime build() => _now();

  DateTime _now() => ref.read(clockProvider)();

  /// 移動単位 1 つぶん進める。
  void next() => _move(1);

  /// 移動単位 1 つぶん戻る。
  void previous() => _move(-1);

  /// 現在日時へ戻す。
  void resetToNow() => state = _now();

  /// 任意の日時を指定する。UTC のみ受け付ける。
  void setTarget(DateTime utc) {
    if (!utc.isUtc) {
      throw ArgumentError.value(utc, 'utc', 'UTC の DateTime である必要があります');
    }
    state = utc;
  }

  void _move(int steps) {
    state = ref.read(dateStepProvider).advance(state, steps);
  }
}

/// 対象日時のトランジットチャート。
///
/// ネイタルを内側に重ねてクロスチャートアスペクトまで計算する。
/// 出生情報が未設定なら null（エラーにはしない）。
final transitChartProvider = FutureProvider<HoroscopeChart?>((ref) async {
  final birthData = ref.watch(birthDataProvider);
  if (birthData == null) return null;

  // 起動直後は保存済みの出生情報が復元された直後にここへ来るため、
  // 初期化を待たずに問い合わせると「未初期化」で失敗する。
  await ref.watch(ephemerisInitializationProvider.future);

  final natal = await ref.watch(natalChartProvider.future);
  final settings = ref.watch(calculationSettingsProvider);
  final gateway = ref.watch(ephemerisGatewayProvider);

  return TransitChartCalculator(gateway: gateway).calculate(
    birthData: birthData,
    targetUtc: ref.watch(targetDateTimeProvider),
    natalChart: natal,
    houseSystem: settings.houseSystem,
    nodeType: settings.lunarNodeType,
    lilithType: settings.lilithType,
    partOfFortuneFormula: settings.partOfFortuneFormula,
    zodiac: settings.zodiac,
    orbProfile: settings.orbProfiles.forChart(ChartType.transit),
  );
});

/// ネイタルとトランジットの間のアスペクト。未計算なら空。
///
/// 円に線を引くかどうかのフィルタは別（表示状態）。ここは計算結果の
/// 取り出し口。
final crossChartAspectsProvider = Provider<List<Aspect>>((ref) {
  final transit = ref.watch(transitChartProvider).valueOrNull;
  return transit?.crossChartAspects ?? const <Aspect>[];
});

// --------------------------------------------------------------------------
// 導出ビュー。表示フィルタを掛けた結果で、計算結果は減らない。
// --------------------------------------------------------------------------

/// 外側の環に描くトランジットの感受点。
///
/// 感受点フィルタはネイタルと共用する。円に出す点の好みは
/// チャート種別で変わらないので、別の設定を増やさない。
final visibleTransitPointsProvider = Provider<List<ChartPoint>>((ref) {
  final chart = ref.watch(transitChartProvider).valueOrNull;
  if (chart == null) return const <ChartPoint>[];
  return ref.watch(pointDisplayFilterProvider).apply(chart.points);
});

/// 選択中の点とトランジットの間のアスペクト。
///
/// **ネイタル表示でも引ける。** 「この天体に今どのトランジットが来ているか」は
/// ネイタルを見ているときに知りたいことなので、二重円に切り替えなくても
/// 出せるようにしてある。必要になった時点でトランジットが計算される
/// （対象日時の既定は現在日時）。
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

  // **ネイタルを見ているときは出さない。** トランジットはチャート種別で
  // トランジットを選んだときに見るもので、ネイタル表示に混ぜると
  // 「いつの配置の話なのか」が分かりにくい。ここで出さなければ
  // トランジットの計算も走らない。
  if (ref.watch(selectedChartTypeProvider) != ChartType.transit) {
    return const <Aspect>[];
  }

  return ref
      .watch(visibleCrossChartAspectsProvider)
      .where((aspect) => aspect.involves(selected))
      .toList(growable: false);
});

/// アスペクト一覧にトランジットとのアスペクトを含めるか。**既定で含める。**
///
/// **効くのはトランジット表示のときだけ。** ネイタル表示では一覧にも
/// 出さないので、画面にもこのトグルを出さない。
///
/// 探索のための一時状態なので保存しない（`aspectListFilterProvider` と同じ）。
final aspectListIncludeTransitProvider = StateProvider<bool>((ref) => true);

/// 一覧に出すクロスチャートアスペクト。
///
/// 絞り込みと並びは一覧のネイタルぶんと揃える（カテゴリ順 → オーブの
/// 狭い順。docs/decisions.md の `D-19`）。**ネイタルぶんとは別の
/// まとまりとして画面へ出す。** 相手がどちらのチャートの点かが混ざると
/// 度数を読み違える。
final listedCrossChartAspectsProvider = Provider<List<Aspect>>((ref) {
  if (ref.watch(selectedChartTypeProvider) != ChartType.transit) {
    return const <Aspect>[];
  }
  if (!ref.watch(aspectListIncludeTransitProvider)) return const <Aspect>[];

  var aspects = ref
      .watch(aspectListFilterProvider)
      .apply(ref.watch(crossChartAspectsProvider));

  if (ref.watch(aspectListVisibleOnlyProvider)) {
    final natalIds = ref
        .watch(visiblePointsProvider)
        .map((point) => point.id)
        .toSet();
    final transitIds = ref
        .watch(visibleTransitPointsProvider)
        .map((point) => point.id)
        .toSet();
    aspects = aspects
        .where(
          (aspect) =>
              natalIds.contains(aspect.from.pointId) &&
              transitIds.contains(aspect.to.pointId),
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
  final transitIds = ref
      .watch(visibleTransitPointsProvider)
      .map((point) => point.id)
      .toSet();

  return ref
      .watch(aspectFilterProvider)
      .apply(aspects)
      .where(
        (aspect) =>
            natalIds.contains(aspect.from.pointId) &&
            transitIds.contains(aspect.to.pointId),
      )
      .toList(growable: false);
});
