/// 円の下の分析パネル（`D-29`〜`D-31`）の状態。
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
import '../domain/model/rulership.dart';
import 'chart_providers.dart';

/// パネルのタブ。並び順が画面の並び順。
enum AnalysisTab {
  points('points'),
  aspects('aspects'),
  houses('houses'),
  signs('signs');

  const AnalysisTab(this.id);

  final String id;
}

final analysisTabProvider = StateProvider<AnalysisTab>(
  (ref) => AnalysisTab.points,
);

/// パネルを全面に広げているか。広げている間だけ円を隠す。
final analysisPanelExpandedProvider = StateProvider<bool>((ref) => false);

/// ハウス表の支配方式。初期表示は伝統式（`D-30`）。保存しない。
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
