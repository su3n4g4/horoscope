/// トランジットの対象日時と計算結果の provider 群。
///
/// 対象日時は**入力**であって表示状態ではない。変えればトランジットは
/// 計算し直される。一方でネイタルは `targetDateTimeProvider` を watch
/// しないので、日付をいくら動かしてもネイタルは再計算されない。
///
/// ```
/// targetDateTimeProvider（入力）
///   ├─ transitChartProvider      … 対象日時のトランジット。再計算される
///   ├─ progressedChartProvider   … 同じ対象日時の progressed（別ファイル）
///   └─ natalChartProvider        … ネイタル。対象日時には依存しない
/// ```
///
/// **対象日時はチャート種別で共有する。** 「いつを見ているか」は 1 つで、
/// トランジットとプログレスを切り替えても日時は持ち越す。
/// 一方で**移動単位は種別ごとに持つ**（下記）。
///
/// 既定は現在日時・移動単位 1 日（docs/decisions.md の `D-12`）。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/calculation/transit_chart_calculator.dart';
import '../domain/model/chart_type.dart';
import '../domain/model/horoscope_chart.dart';
import '../domain/settings/date_step.dart';
import 'chart_providers.dart';
import 'ephemeris_providers.dart';

/// 日付移動の単位。**チャート種別ごとに持つ。**
///
/// トランジットの既定は 1 日（`D-12`）。progressed は 1 年。
/// セカンダリー・プログレスでは対象日時が 1 日動いても進行は
/// 約 4 分（月の移動は 0.04° 未満）しか進まず、1 日単位では
/// 画面上なにも変わらない。同じ単位を共有すると操作が効かないように見える。
final dateStepProvider = StateProvider.family<DateStep, ChartType>(
  (ref, chartType) => switch (chartType) {
    ChartType.progressed => DateStep.year,
    _ => DateStep.defaultStep,
  },
);

/// 現在日時（UTC）を返す時計。
///
/// `DateTime.now()` を直接呼ばずにここを通す。テストでは override で
/// 固定した瞬間に差し替えられる（fixture に記録した日時でしか
/// トランジットを計算できないため）。
final clockProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

/// 対象日時（UTC）。トランジットと progressed で共有する。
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

  /// [chartType] の移動単位 1 つぶん進める。
  ///
  /// **どの種別の移動単位で動かすかは呼び出し側が渡す。** 画面には
  /// 重ねているチャートの日付バーしか出ないので、暗黙に選択中の種別を
  /// 読むと「バーに出ている単位と違う幅で動く」事故になる。
  void next(ChartType chartType) => _move(chartType, 1);

  /// [chartType] の移動単位 1 つぶん戻る。
  void previous(ChartType chartType) => _move(chartType, -1);

  /// 現在日時へ戻す。
  void resetToNow() => state = _now();

  /// 任意の日時を指定する。UTC のみ受け付ける。
  void setTarget(DateTime utc) {
    if (!utc.isUtc) {
      throw ArgumentError.value(utc, 'utc', 'UTC の DateTime である必要があります');
    }
    state = utc;
  }

  void _move(ChartType chartType, int steps) {
    state = ref.read(dateStepProvider(chartType)).advance(state, steps);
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
