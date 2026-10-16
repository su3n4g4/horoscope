/// チャート画面。
///
/// **素案。** 情報密度と配色は実機で見てから調整する。
///
/// 選択状態は provider が持ち、計算データは書き換えない
/// （CLAUDE.md「表示状態と計算状態を分離する」）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/export_providers.dart';
import '../../application/transit_providers.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../l10n/astrology_labels.dart';
import 'ai_export_scope_sheet.dart';
import 'aspect_list_sheet.dart';
import 'display_filter_sheet.dart';
import 'horoscope_wheel_painter.dart';
import 'point_summary_sheet.dart';
import 'transit_controls.dart';

class ChartPage extends ConsumerWidget {
  const ChartPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chartAsync = ref.watch(natalChartProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('チャート'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(48),
          child: _ChartTypeSelector(),
        ),
      ),
      // 警告はチャートの外側に出す。計算が失敗した場合でも
      // 「時刻が一意に定まっていない」ことは伝える必要がある。
      body: Column(
        children: <Widget>[
          const _AmbiguousTimeWarning(),
          Expanded(
            child: chartAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ErrorBody(error: error),
              data: (chart) => chart == null
                  ? const _NoBirthDataBody()
                  : _ChartBody(chart: chart),
            ),
          ),
        ],
      ),
    );
  }
}

/// ネイタル／トランジット／プログレスの切替。
///
/// 別機能ではなく同じ閲覧機能の表示切替なので、Bottom Navigation ではなく
/// 画面内に置く。
class _ChartTypeSelector extends ConsumerWidget {
  const _ChartTypeSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedChartTypeProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: SegmentedButton<ChartType>(
        segments: <ButtonSegment<ChartType>>[
          for (final type in ChartType.values)
            ButtonSegment<ChartType>(
              value: type,
              label: Text(labelOfChartType(type)),
            ),
        ],
        selected: <ChartType>{selected},
        showSelectedIcon: false,
        onSelectionChanged: (next) {
          if (next.first == selected) return;
          ref.read(selectedChartTypeProvider.notifier).state = next.first;
          // **選択は種別ごとの参照なので持ち越せない。** トランジットの
          // 太陽を選んだままネイタルへ切り替えると、参照は transit の
          // ままなのに円にはネイタルの太陽しか無い、という食い違いになる。
          // 表示状態だけを捨てるので計算結果には影響しない。
          ref.read(selectedChartPointProvider.notifier).state = null;
        },
      ),
    );
  }
}

class _ChartBody extends ConsumerWidget {
  const _ChartBody({required this.chart});

  final HoroscopeChart chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chartType = ref.watch(selectedChartTypeProvider);
    if (chartType == ChartType.progressed) {
      return _NotYetBody(chartType: chartType);
    }

    // トランジットではネイタルを内側、対象日時のトランジットを外側に重ねる。
    // 外側が未計算のうちは単円のまま出す（ネイタルは既に手元にある）。
    final isTransit = chartType == ChartType.transit;
    final transitAsync = isTransit
        ? ref.watch(transitChartProvider)
        : const AsyncValue<HoroscopeChart?>.data(null);
    final outerChart = transitAsync.valueOrNull;

    final points = ref.watch(visiblePointsProvider);
    final aspects = ref.watch(visibleAspectsProvider);
    final outerPoints = isTransit
        ? ref.watch(visibleTransitPointsProvider)
        : null;
    final crossChartAspects = isTransit
        ? ref.watch(visibleCrossChartAspectsProvider)
        : null;
    final selected = ref.watch(selectedChartPointProvider);
    final palette = WheelPalette.of(Theme.of(context));

    return Column(
      children: <Widget>[
        if (isTransit) const TransitDateBar(),
        if (isTransit && transitAsync.hasError)
          TransitErrorNotice(error: transitAsync.error!),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final placements = <PlacedPoint>[];
              final painter = HoroscopeWheelPainter(
                chart: chart,
                visiblePoints: points,
                visibleAspects: aspects,
                outerChart: outerChart,
                outerVisiblePoints: outerPoints ?? const <ChartPoint>[],
                crossChartAspects: crossChartAspects ?? const <Aspect>[],
                palette: palette,
                textDirection: Directionality.of(context),
                selected: selected,
                placements: placements,
              );

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final hit = _hitTest(placements, details.localPosition);
                  // どちらの環の点かまで含めて選択する。
                  ref.read(selectedChartPointProvider.notifier).state =
                      hit?.ref;
                },
                child: CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: painter,
                ),
              );
            },
          ),
        ),
        if (selected != null)
          PointSummarySheet(
            chart: selected.chartType == ChartType.transit && outerChart != null
                ? outerChart
                : chart,
            selected: selected,
          ),
        const _ChartActions(),
      ],
    );
  }

  /// タップ位置に最も近い感受点。どれにも当たらなければ null（= 選択解除）。
  PlacedPoint? _hitTest(List<PlacedPoint> placements, Offset position) {
    PlacedPoint? best;
    var bestDistance = double.infinity;

    for (final placed in placements) {
      if (!placed.contains(position)) continue;
      final distance = (placed.center - position).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = placed;
      }
    }

    return best;
  }
}

/// DST の切替にかかった出生時刻の警告。
///
/// **自動補正はしない。** どちら側のオフセットを採ったかを出して、
/// 利用者が入力時刻を見直せるようにするだけ。時刻が 1 時間ずれると
/// ハウスとアングルが大きく動くので、黙って進めない。
class _AmbiguousTimeWarning extends ConsumerWidget {
  const _AmbiguousTimeWarning();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolved = ref.watch(birthInstantProvider);
    if (resolved == null || !resolved.isAmbiguous) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final offset = resolved.offset;
    final sign = offset.isNegative ? '-' : '+';
    final absolute = offset.abs();
    final hours = absolute.inHours.toString().padLeft(2, '0');
    final minutes = (absolute.inMinutes % 60).toString().padLeft(2, '0');

    return Container(
      width: double.infinity,
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.warning_amber_outlined,
            size: 18,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '入力された出生時刻は夏時間の切替にかかっており、'
              'UTC が一意に定まりません。'
              '${resolved.abbreviation}（UTC$sign$hours:$minutes）'
              'として計算しています。時刻の見直しをおすすめします。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartActions extends ConsumerWidget {
  const _ChartActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 出力は計算結果から組み立てる。表示フィルタで隠している点も入る
    // （docs/ai-export-spec.md の原則）。未計算のうちは押せない。
    //
    // **押されるまで JSON を組み立てない。** ボタンの有効・無効を決めるために
    // 27 万文字を作るのは無駄で、コピーした時刻も出力に入らなくなる。
    final canCopy = ref.watch(canExportProvider);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            TextButton.icon(
              onPressed: () => showDisplayFilterSheet(context),
              icon: const Icon(Icons.visibility_outlined),
              label: const Text('表示'),
            ),
            TextButton.icon(
              onPressed: () => showAspectListSheet(context),
              icon: const Icon(Icons.show_chart),
              label: const Text('アスペクト'),
            ),
            TextButton.icon(
              onPressed: canCopy ? () => _copyToClipboard(context, ref) : null,
              icon: const Icon(Icons.copy_outlined),
              label: const Text('AIへコピー'),
            ),
            // 範囲はコピーとは別の導線にする。1 タップでコピーできる
            // ことを崩さず、絞りたいときだけ開く。
            IconButton(
              tooltip: 'AI 出力の範囲',
              icon: const Icon(Icons.tune),
              onPressed: canCopy ? () => showAiExportScopeSheet(context) : null,
            ),
          ],
        ),
      ),
    );
  }

  /// クリップボードへ入れて、入ったことだけ伝える。
  ///
  /// **中身は出さない。** 解釈もしないし、要約もしない（CLAUDE.md）。
  /// 貼り先は利用者が選ぶ。
  Future<void> _copyToClipboard(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    // 押された時点で組み立てる（`metadata.generatedAt` がコピー時刻になる）。
    final json = ref.read(aiExportJsonBuilderProvider)();
    if (json == null) return;

    await Clipboard.setData(ClipboardData(text: json));
    if (!context.mounted) return;

    messenger.showSnackBar(
      SnackBar(
        content: Text('JSON をコピーしました（${json.length} 文字）'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _NoBirthDataBody extends StatelessWidget {
  const _NoBirthDataBody();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          '出生情報が未設定です。\n設定タブから入力してください。',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _NotYetBody extends StatelessWidget {
  const _NotYetBody({required this.chartType});

  final ChartType chartType;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          '${labelOfChartType(chartType)}は Phase 5・6 で実装します。',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text('計算に失敗しました。\n$error', textAlign: TextAlign.center),
      ),
    );
  }
}
