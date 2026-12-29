/// チャート画面。
///
/// **素案。** 情報密度と配色は実機で見てから調整する。
///
/// 選択状態は provider が持ち、計算データは書き換えない
/// （CLAUDE.md「表示状態と計算状態を分離する」）。
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import '../../application/chart_providers.dart';
import '../../application/export_providers.dart';
import '../../application/overlay_providers.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../l10n/astrology_labels.dart';
import '../export/export_actions.dart';
import 'analysis_common.dart';
import 'analysis_panel.dart';
import 'chart_theme.dart';
import 'display_filter_sheet.dart';
import 'horoscope_wheel_painter.dart';
import 'target_date_controls.dart';

class ChartPage extends ConsumerWidget {
  const ChartPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chartAsync = ref.watch(natalChartProvider);

    // 配色はチャート画面に限定する（docs/ui/ui-design-spec.md）。
    return Theme(
      data: chartThemeOf(Theme.of(context)),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('チャート'),
          // 文字を拡大しても切替が切れないよう、倍率ぶん高さを取る。
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(
              MediaQuery.textScalerOf(context).scale(40) + 8,
            ),
            child: const _ChartTypeSelector(),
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
          // 分析パネルはネイタルだけに出す。拡大したまま戻らないようにする。
          ref.read(analysisPanelExpandedProvider.notifier).state = false;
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
    // ネイタルを内側、重ねているチャート（トランジット / progressed）を
    // 外側に置く。**どちらも同じ導線**で、違うのは外側の中身だけ。
    // 外側が未計算のうちは単円のまま出す（ネイタルは既に手元にある）。
    final overlayType = ref.watch(overlayChartTypeProvider);
    final overlayAsync = ref.watch(overlayChartProvider);
    final outerChart = overlayAsync.valueOrNull;
    final hasOverlay = overlayType != null;

    final points = ref.watch(visiblePointsProvider);
    final aspects = ref.watch(visibleAspectsProvider);
    final outerPoints = hasOverlay
        ? ref.watch(visibleOverlayPointsProvider)
        : null;
    final crossChartAspects = hasOverlay
        ? ref.watch(visibleCrossChartAspectsProvider)
        : null;
    final selected = ref.watch(selectedChartPointProvider);
    final palette = WheelPalette.of(Theme.of(context));
    // ハウス詳細を見ている間は、選択点の室を円で強調する（C-03）。
    // 二重円でも室はネイタルのカスプで判定してある（D-22・D-24）。
    final highlightedHouse = ref.watch(analysisTabProvider) == AnalysisTab.house
        ? ref.watch(selectedPointDetailProvider)?.point.house
        : null;

    final wheel = LayoutBuilder(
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
          highlightedHouse: highlightedHouse,
          placements: placements,
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final hit = _hitTest(placements, details.localPosition);
            // どちらの環の点かまで含めて選択し、パネルのタブも合わせる
            // （同室ならハウス詳細を保つ）。
            pickPointOnWheel(ref, hit?.ref);
          },
          child: CustomPaint(
            size: Size(constraints.maxWidth, constraints.maxHeight),
            painter: painter,
          ),
        );
      },
    );

    // 円の下に分析シートを置く（D-29）。二重円でも同じシートを使い、
    // 上に対象日時の操作を残す。
    if (overlayType == null) {
      return _SheetBody(wheel: wheel);
    }

    // 対象日時の操作は円の上に置き、全面に引き上げたシートはそれも覆う
    // （狭い画面・文字拡大で、日時の段が表の高さを奪わないように）。
    return _SheetBody(
      wheel: wheel,
      top: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TargetDateBar(chartType: overlayType),
          // progressed は実際に計算した日時（progressed date）も出す。
          // どの瞬間の配置を見ているのかが分からないと読みを確かめられない。
          if (overlayType == ChartType.progressed) const ProgressedDateNotice(),
          if (overlayAsync.hasError)
            OverlayErrorNotice(
              chartType: overlayType,
              error: overlayAsync.error!,
            ),
        ],
      ),
    );
  }

  /// タップ位置に最も近い感受点。どれにも当たらなければ null（= 選択解除）。
  static PlacedPoint? _hitTest(List<PlacedPoint> placements, Offset position) {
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

/// 円と、引き上げられる分析シート（D-29）。ネイタルでも二重円でも使う。
///
/// シートは 3 段（畳む・標準・全面）で止まる。全面では円を覆う（= 隠す）。
/// 端末の戻る操作は、詳細のシートが開いていればそちらが先に閉じ
/// （別ルートなので自然にそうなる）、次に全面から標準へ戻す。
class _SheetBody extends ConsumerStatefulWidget {
  const _SheetBody({required this.wheel, this.top});

  final Widget wheel;

  /// 円の上に置く段（二重円の対象日時の操作）。標準の高さではこれと円を残す。
  final Widget? top;

  @override
  ConsumerState<_SheetBody> createState() => _SheetBodyState();
}

class _SheetBodyState extends ConsumerState<_SheetBody> {
  final DraggableScrollableController _sheet = DraggableScrollableController();

  /// 直近のレイアウトで決めた段（シートの高さの比）。
  double _minSize = 0.2;
  double _midSize = 0.45;
  double _height = 1.0;

  /// シートの見出しの実測の高さ。計測前は見積もりを使う。
  double? _headerHeight;

  /// 円の上の段の実測の高さ。
  double _topHeight = 0;

  void _onTopHeight(double height) {
    if (!mounted || (_topHeight - height).abs() < 0.5) return;
    setState(() => _topHeight = height);
  }

  /// 標準の高さで、見出しの下に最低限見せる表の高さ。
  static const double _minVisibleTable = 120.0;

  /// 標準の高さで残す円の最小の高さ。
  static const double _minWheel = 120.0;

  /// シートの中間の段。**値が変わったときだけ作り直す。**
  /// 毎回新しいリストを渡すと、シートが再構築のたびに近い段へ吸着し直し、
  /// 途中のアニメーション（関連を見る・拡大）が止まる。
  List<double> _snapSizes = const <double>[];

  List<double> _snapSizesFor(double mid, double min) {
    final next = <double>[if (mid > min && mid < 1.0) mid];
    if (!listEquals(next, _snapSizes)) _snapSizes = next;
    return _snapSizes;
  }

  void _onHeaderHeight(double height) {
    if (!mounted) return;
    if (_headerHeight != null && (_headerHeight! - height).abs() < 0.5) return;
    setState(() => _headerHeight = height);
  }

  static const Duration _snapDuration = Duration(milliseconds: 220);

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  void _animateTo(double size) {
    if (!_sheet.isAttached) return;
    _sheet.animateTo(size, duration: _snapDuration, curve: Curves.easeOut);
  }

  void _dragBy(double dy) {
    if (!_sheet.isAttached) return;
    _sheet.jumpTo((_sheet.size - dy / _height).clamp(_minSize, 1.0));
  }

  /// 指を離したら近い段へ。速く払えばその向きの次の段へ。
  void _settle(double velocity) {
    if (!_sheet.isAttached) return;
    final stops = <double>{_minSize, _midSize, 1.0}.toList()..sort();
    final size = _sheet.size;
    double target;
    if (velocity.abs() > 600) {
      target = velocity < 0
          ? stops.firstWhere((s) => s > size + 0.01, orElse: () => 1.0)
          : stops.lastWhere((s) => s < size - 0.01, orElse: () => _minSize);
    } else {
      target = stops.reduce(
        (a, b) => (a - size).abs() <= (b - size).abs() ? a : b,
      );
    }
    _animateTo(target);
  }

  void _toggleExpanded() {
    final expanded = ref.read(analysisPanelExpandedProvider);
    _animateTo(expanded ? _midSize : 1.0);
  }

  /// 円の上に段を置く。段は自然な高さで置き、残りに円を描く。
  /// 極端に狭いとき（文字拡大など）は段だけを見せて下を切る（はみ出させない）。
  Widget _withTop(double area) {
    final wheelHeight = area - _topHeight;
    return Stack(
      children: <Widget>[
        if (wheelHeight > 0)
          Positioned(
            left: 0,
            right: 0,
            top: _topHeight,
            height: wheelHeight,
            child: widget.wheel,
          ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: HeightReporter(onHeight: _onTopHeight, child: widget.top!),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final expanded = ref.watch(analysisPanelExpandedProvider);

    return PopScope(
      canPop: !expanded,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _animateTo(_midSize);
      },
      child: Column(
        children: <Widget>[
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final height = constraints.maxHeight;
                final width = constraints.maxWidth;
                _height = height;
                final header =
                    _headerHeight ??
                    analysisSheetHeaderHeight(MediaQuery.textScalerOf(context));
                // 畳んだ高さは見出しぶん。標準は円が正方形で収まる高さ
                // （ただし縦の半分まで）を残した残り。
                _minSize = (header / height).clamp(0.05, 1.0);
                final wheelHeight =
                    (width < height * 0.5 ? width : height * 0.5) + _topHeight;
                // 縦が小さい画面では円を縮めてでも、標準で表を数行見せる。
                // ただし円の最小限（_minWheel）は残す。収まらなければ表を諦め、
                // 見出しまで（引き上げれば読める）にする。
                final room = height - header - _minWheel - _topHeight;
                final table = room <= 0
                    ? 0.0
                    : (room < _minVisibleTable ? room : _minVisibleTable);
                final minMid = (header + table) / height;
                final byWheel = 1 - wheelHeight / height;
                _midSize = (byWheel > minMid ? byWheel : minMid).clamp(
                  _minSize,
                  1.0,
                );

                return NotificationListener<DraggableScrollableNotification>(
                  onNotification: (notification) {
                    final full = notification.extent >= 0.99;
                    if (full != ref.read(analysisPanelExpandedProvider)) {
                      ref.read(analysisPanelExpandedProvider.notifier).state =
                          full;
                    }
                    return false;
                  },
                  child: Stack(
                    children: <Widget>[
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: height * (1 - _midSize),
                        child: widget.top == null
                            ? widget.wheel
                            : _withTop(height * (1 - _midSize)),
                      ),
                      DraggableScrollableSheet(
                        controller: _sheet,
                        initialChildSize: _midSize,
                        minChildSize: _minSize,
                        maxChildSize: 1.0,
                        snap: true,
                        snapSizes: _snapSizesFor(_midSize, _minSize),
                        builder: (context, scrollController) => AnalysisPanel(
                          scrollController: scrollController,
                          onDragHeader: _dragBy,
                          onDragHeaderEnd: _settle,
                          onToggleExpanded: _toggleExpanded,
                          headerHeight: header,
                          onHeaderHeight: _onHeaderHeight,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const _ChartActions(),
        ],
      ),
    );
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
        // 狭い幅・文字拡大では折り返す（はみ出させない）。
        // 幅いっぱいに取り、広い画面では従来どおり均等に並べる。
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceEvenly,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              TextButton.icon(
                onPressed: () => showDisplayFilterSheet(context),
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('表示'),
              ),
              // 出力範囲はこのメニューの中で選ぶ（入口を増やさない）。
              AiExportMenuButton(enabled: canCopy),
            ],
          ),
        ),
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
