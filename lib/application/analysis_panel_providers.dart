/// 円の下の分析パネルと一覧の分析表示（`D-29`〜`D-32`）の状態。
///
/// **すべて表示状態で、保存しない。** タブ・拡大・支配方式を変えても
/// 計算結果、AI 出力、保存済みの表示設定は変わらない。
///
/// ```text
/// natalChartProvider（フィルタ前の計算結果）
///   ├─ signDistributionProvider … 区分の集計（D-31。表示フィルタと独立）
///   └─ houseRulersProvider      … 支配星表（D-30）
///        └─ rulershipSchemeProvider（表示状態）
/// ```
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/calculation/chart_analysis.dart';
import '../domain/model/aspect_category.dart';
import '../domain/model/chart_point.dart';
import '../domain/model/chart_type.dart';
import '../domain/model/horoscope_chart.dart';
import '../domain/model/rulership.dart';
import 'chart_providers.dart';
import 'overlay_providers.dart';

/// チャートのパネルのタブ。並び順が画面の並び順。
///
/// どれも**選択中の 1 点**についての表示（D-29 の役割分担）。
/// 全件の比較は一覧画面に置く。
enum AnalysisTab {
  aspects('aspects'),
  point('point'),
  house('house');

  const AnalysisTab(this.id);

  final String id;
}

final analysisTabProvider = StateProvider<AnalysisTab>(
  (ref) => AnalysisTab.aspects,
);

/// パネルを全面に広げているか。広げている間だけ円を隠す。
final analysisPanelExpandedProvider = StateProvider<bool>((ref) => false);

/// 支配方式。初期表示は伝統式（`D-30`）。保存しない。
///
/// チャートのハウス詳細と一覧のハウスで**同じ状態を共有する**（D-32）。
final rulershipSchemeProvider = StateProvider<RulershipScheme>(
  (ref) => RulershipScheme.traditional,
);

/// 区分の集計。**フィルタ前の計算結果**から作る（`D-31`）。
final signDistributionProvider = Provider<SignDistribution?>((ref) {
  final chart = ref.watch(natalChartProvider).valueOrNull;
  if (chart == null) return null;
  return SignDistribution.of(chart);
});

/// ネイタルの 12 室の支配星表。
final houseRulersProvider = Provider<List<HouseRulerRow>>((ref) {
  final chart = ref.watch(natalChartProvider).valueOrNull;
  if (chart == null || !chart.hasOwnHouses) return const <HouseRulerRow>[];
  return houseRulersOf(chart, ref.watch(rulershipSchemeProvider));
});

/// 一覧のアスペクトで表示するカテゴリ。**一覧だけの絞り込み**で、「全件」の
/// ときに効く。円の線（`aspectFilterProvider`）・AI 出力範囲には反映しない。
/// 初期は全カテゴリ。保存しない。
final listAspectCategoriesProvider = StateProvider<Set<AspectCategory>>(
  (ref) => AspectCategory.values.toSet(),
);

/// 一覧のアスペクトに感受点どうしのペアも出すか。初期は出さない（件数が多く、
/// 主要天体のペアが埋もれるため）。一覧だけの状態で、計算・円・出力には触れない。
final listIncludeSensitivePairsProvider = StateProvider<bool>((ref) => false);

/// 一覧のアスペクトをマトリクスで見ているか（ネイタルだけ）。保存しない。
final listAspectMatrixProvider = StateProvider<bool>((ref) => false);

/// 一覧のハウスで開いている室（ネイタルだけ。1 室ずつ開く）。保存しない。
final listExpandedHouseProvider = StateProvider<int?>((ref) => null);

/// 選択中の点と、それが載っているチャート。
///
/// 二重円では外側（トランジット・プログレス）の点も選べる。同じ ID の点が
/// 両方のチャートにあるので、**参照の種別でチャートを引き分ける**
/// （外側の点をネイタルから引くと、別の瞬間の位置を出してしまう）。
final selectedPointDetailProvider =
    Provider<({ChartPoint point, HoroscopeChart chart})?>((ref) {
      final selected = ref.watch(selectedChartPointProvider);
      if (selected == null) return null;
      final chart = ref.watch(chartOfTypeProvider(selected.chartType));
      final point = chart?.pointById(selected.pointId);
      if (chart == null || point == null) return null;
      return (point: point, chart: chart);
    });

/// いま画面にあるチャートのうち [type] のもの（ネイタルか、重ねているチャート）。
final chartOfTypeProvider = Provider.family<HoroscopeChart?, ChartType>((
  ref,
  type,
) {
  if (type == ChartType.natal) {
    return ref.watch(natalChartProvider).valueOrNull;
  }
  if (ref.watch(overlayChartTypeProvider) != type) return null;
  return ref.watch(overlayChartProvider).valueOrNull;
});

/// 円に描いている [type] の点（ネイタルは内側、重ねたチャートは外側の環）。
final visiblePointsOfTypeProvider =
    Provider.family<List<ChartPoint>, ChartType>((ref, type) {
      if (type == ChartType.natal) return ref.watch(visiblePointsProvider);
      if (ref.watch(overlayChartTypeProvider) != type) {
        return const <ChartPoint>[];
      }
      return ref.watch(visibleOverlayPointsProvider);
    });

/// 一覧の天体・アスペクトを表示設定（円と同じ絞り込み）に合わせるか。既定で合わせる。
///
/// 切れば計算した全件に戻る（一覧だけの絞り込みが使える）。計算結果は変えない。
/// 探索のための一時状態なので保存しない。
final listFollowDisplayProvider = StateProvider<bool>((ref) => true);
