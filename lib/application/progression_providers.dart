/// セカンダリー・プログレスの計算結果の provider 群。
///
/// 対象日時はトランジットと共有する（`targetDateTimeProvider`）。
/// 「いつを見ているか」は 1 つで、種別を切り替えても持ち越す。
/// 移動単位だけは種別ごと（`dateStepProvider(ChartType.progressed)`、既定 1 年）。
///
/// ```
/// targetDateTimeProvider（入力）
///   └─ progressedChartProvider   … progressed date を求めて改めて計算
///        └─ natalChartProvider   … 在室ハウスの基準（D-24）とクロスの相手
/// ```
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/time_zone.dart';
import '../domain/calculation/progressed_chart_calculator.dart';
import '../domain/model/chart_type.dart';
import '../domain/model/horoscope_chart.dart';
import 'chart_providers.dart';
import 'ephemeris_providers.dart';
import 'transit_providers.dart';

/// 対象日時の progressed チャート。
///
/// 出生情報が未設定なら null（エラーにはしない）。
///
/// 主要 10 天体のみ・アングルなし（`D-14`）、在室ハウスはネイタルの
/// カスプで判定（`D-24`）。詳細は `ProgressedChartCalculator`。
final progressedChartProvider = FutureProvider<HoroscopeChart?>((ref) async {
  final birthData = ref.watch(birthDataProvider);
  if (birthData == null) return null;

  await ref.watch(ephemerisInitializationProvider.future);

  final natal = await ref.watch(natalChartProvider.future);
  if (natal == null) return null;

  final settings = ref.watch(calculationSettingsProvider);

  // 出生時刻は壁時計時刻なので、出生地のタイムゾーンで UTC 化する。
  final birthUtc = TimeZoneService.resolve(
    zoneId: birthData.timeZoneId,
    localWallClock: birthData.localWallClock,
  ).utc;

  return ProgressedChartCalculator(
    gateway: ref.watch(ephemerisGatewayProvider),
  ).calculate(
    birthData: birthData,
    birthUtc: birthUtc,
    targetUtc: ref.watch(targetDateTimeProvider),
    natalChart: natal,
    yearLength: settings.progressionYearLength,
    orbProfile: settings.orbProfiles.forChart(ChartType.progressed),
  );
});

/// 実際に計算した日時（progressed date、UTC）。未計算なら null。
///
/// 対象日時とは別物で、**画面に必ず出す。** どの瞬間の天体位置を見ているのかが
/// 分からないと、進行の読みが確かめられない。
final progressedDateProvider = Provider<DateTime?>(
  (ref) => ref.watch(progressedChartProvider).valueOrNull?.progressedDateTime,
);
