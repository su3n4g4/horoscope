/// AI 出力の範囲と、出力そのものを組み立てる provider 群。
///
/// ```
/// aiExportScopeProvider（出力範囲。表示フィルタとは別の状態）
///   └─ aiExportJsonProvider … 出力する JSON 文字列
///        ├─ natalChartProvider      … 常に含める
///        └─ transitChartProvider    … トランジット表示のときだけ含める
/// ```
///
/// **表示フィルタを参照しない。** 円に出していない感受点も既定で出力に入る
/// （docs/ai-export-spec.md の原則）。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/export/ai_export_scope.dart';
import '../domain/export/chart_json_encoder.dart';
import '../domain/model/aspect.dart';
import '../domain/model/chart_type.dart';
import '../domain/model/horoscope_chart.dart';
import 'chart_providers.dart';
import 'ephemeris_providers.dart';
import 'transit_providers.dart';

/// AI 出力に含める範囲。既定は計算した全件。
///
/// 探索のための状態なので保存しない（表示フィルタと同じ扱い）。
final aiExportScopeProvider = StateProvider<AiExportScope>(
  (ref) => AiExportScope.all(),
);

/// 出力時刻を返す時計。テストで固定するために provider 経由にする。
final exportClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 出力に含めるチャート。**内側から外側の順**で、先頭はネイタル。
///
/// トランジットを含めるのは**トランジット表示のときだけ。** ネイタルを
/// 見ているときに出力へ混ぜると、見ている内容と渡す内容が食い違う。
/// 含めないならトランジットの計算も走らない。
final exportedChartsProvider = Provider<List<HoroscopeChart>>((ref) {
  final natal = ref.watch(natalChartProvider).valueOrNull;
  if (natal == null) return const <HoroscopeChart>[];

  if (ref.watch(selectedChartTypeProvider) != ChartType.transit) {
    return <HoroscopeChart>[natal];
  }

  final transit = ref.watch(transitChartProvider).valueOrNull;
  return transit == null
      ? <HoroscopeChart>[natal]
      : <HoroscopeChart>[natal, transit];
});

/// 出力するクロスチャートアスペクト。
///
/// 重ねたチャートを出力に含めていないときは空。線を引いているかどうか
/// （表示フィルタ）とは無関係で、計算結果の全件が対象。
final exportedCrossChartAspectsProvider = Provider<List<Aspect>>((ref) {
  final charts = ref.watch(exportedChartsProvider);
  if (charts.length < 2) return const <Aspect>[];
  return ref.watch(crossChartAspectsProvider);
});

/// AI へ渡す JSON。出生情報が未設定なら null。
final aiExportJsonProvider = Provider<String?>((ref) {
  final charts = ref.watch(exportedChartsProvider);
  if (charts.isEmpty) return null;

  return ChartJsonEncoder(
    charts: charts,
    crossChartAspects: ref.watch(exportedCrossChartAspectsProvider),
    settings: ref.watch(calculationSettingsProvider),
    scope: ref.watch(aiExportScopeProvider),
    engineInfo: ref.watch(ephemerisGatewayProvider).engineInfo,
    generatedAt: ref.watch(exportClockProvider)(),
  ).toJsonString();
});
