/// 円の下の分析シート（`D-29`）。選択中の 1 点の「アスペクト」「天体詳細」
/// 「ハウス詳細」の 3 タブ。全件の比較は一覧画面に置く。
///
/// 指で引き上げて高さを変える（畳む・標準・全面）。全面では円が隠れる。
/// 見出し（つまみ・選択要約・タブ）は常に見える。
///
/// タブ・高さ・選択はすべて表示状態。計算結果・AI 出力・保存設定は変えない。
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import 'analysis_common.dart';
import 'chart_theme.dart';
import 'house_detail_tab.dart';
import 'point_detail_tab.dart';
import 'related_aspects_tab.dart';
import 'selection_bar.dart';

const Map<AnalysisTab, String> _tabLabels = {
  AnalysisTab.aspects: 'アスペクト',
  AnalysisTab.point: '天体詳細',
  AnalysisTab.house: 'ハウス詳細',
};

/// 見出しの高さの目安（つまみ＋要約 2 段＋タブ列）。畳んだときのシートの高さに使う。
double analysisSheetHeaderHeight(TextScaler textScaler) =>
    20 + // つまみ
    (textScaler.scale(20) + textScaler.scale(16) + 8).clamp(
      minTapTarget,
      double.infinity,
    ) +
    (textScaler.scale(18) + 8).clamp(minTapTarget, double.infinity) +
    12;

class AnalysisPanel extends ConsumerWidget {
  const AnalysisPanel({
    required this.scrollController,
    required this.onDragHeader,
    required this.onDragHeaderEnd,
    required this.onToggleExpanded,
    required this.headerHeight,
    required this.onHeaderHeight,
    super.key,
  });

  /// 見出しの実測の高さ（未計測なら見積もり）。
  final double headerHeight;

  /// 見出しの高さが変わったとき（文字拡大・要約の折り返し）。
  final ValueChanged<double> onHeaderHeight;

  /// シートのスクロール。中身の一覧に渡し、引き上げと連動させる。
  final ScrollController scrollController;

  /// 見出しのドラッグ（論理 px。上向きが負）。
  final ValueChanged<double> onDragHeader;
  final ValueChanged<double> onDragHeaderEnd;

  /// つまみのタップ（全面 ↔ 標準）。ドラッグできない利用者向けの同等操作。
  final VoidCallback onToggleExpanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(analysisTabProvider);
    // ハウス詳細は室が替わったら先頭から、同じ室なら位置を保つ
    // （二重円の外側の点もネイタルの室で比べる）。
    final house = tab == AnalysisTab.house
        ? ref.watch(selectedPointDetailProvider)?.point.house
        : null;
    final pageKey = house == null ? tab.id : '${tab.id}-$house';
    final header = HeightReporter(
      onHeight: onHeaderHeight,
      child: _SheetHeader(
        onDrag: onDragHeader,
        onDragEnd: onDragHeaderEnd,
        onToggleExpanded: onToggleExpanded,
      ),
    );

    return Material(
      color: ChartColors.panel,
      elevation: 6,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // **構造を常に同じに保つ。** 高さに応じて中身の組み立てを替えると、
          // シートと連動するスクロールが付け替わり、引き上げのアニメーションが
          // 止まる。見出しが収まらない高さでは、下を切り取る（はみ出しにしない）。
          final listHeight = constraints.maxHeight - headerHeight - 1;
          return ClipRect(
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: 0,
              maxHeight: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  header,
                  const Divider(height: 1, color: ChartColors.border),
                  SizedBox(
                    height: listHeight > 0 ? listHeight : 0,
                    // タブを替えたら先頭から表示する（前回の位置を復元しない）。
                    child: PageStorage(
                      key: ValueKey<String>(pageKey),
                      bucket: PageStorageBucket(),
                      child: switch (tab) {
                        AnalysisTab.aspects => RelatedAspectsTab(
                          scrollController: scrollController,
                        ),
                        AnalysisTab.point => PointDetailTab(
                          scrollController: scrollController,
                        ),
                        AnalysisTab.house => HouseDetailTab(
                          scrollController: scrollController,
                        ),
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SheetHeader extends ConsumerWidget {
  const _SheetHeader({
    required this.onDrag,
    required this.onDragEnd,
    required this.onToggleExpanded,
  });

  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onToggleExpanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(analysisTabProvider);
    final expanded = ref.watch(analysisPanelExpandedProvider);
    final handleLabel = expanded ? '表を縮小' : '表を拡大';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => onDrag(details.delta.dy),
      onVerticalDragEnd: (details) =>
          onDragEnd(details.velocity.pixelsPerSecond.dy),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // つまみ。タップでも全面 ↔ 標準を切り替えられる。
          Tooltip(
            message: handleLabel,
            child: Semantics(
              button: true,
              label: handleLabel,
              excludeSemantics: true,
              child: InkWell(
                onTap: onToggleExpanded,
                child: SizedBox(
                  width: 96,
                  height: 20,
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: ChartColors.subtext,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
            child: const SelectionBar(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
            child: Row(
              children: <Widget>[
                for (final value in AnalysisTab.values)
                  Expanded(
                    child: _TabButton(
                      label: _tabLabels[value]!,
                      selected: value == tab,
                      onTap: () =>
                          ref.read(analysisTabProvider.notifier).state = value,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: 13,
      color: selected ? ChartColors.accent : ChartColors.text,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: '$labelタブ',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Material(
          color: selected ? ChartColors.selectedFill : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: selected
                ? const BorderSide(color: ChartColors.accent)
                : BorderSide.none,
          ),
          child: InkWell(
            key: ValueKey<String>('analysis-tab-$label'),
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: minTapTarget),
              child: Center(
                // 文字拡大・狭い幅でもタブ列を 1 行に保つ。
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: style, maxLines: 1),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 子の高さを親へ知らせる。シートの段（畳む・標準）を見出しの実測で決めるため。
class HeightReporter extends SingleChildRenderObjectWidget {
  const HeightReporter({
    required this.onHeight,
    required super.child,
    super.key,
  });

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderHeightReporter(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderHeightReporter renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class RenderHeightReporter extends RenderProxyBox {
  RenderHeightReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    // レイアウト中に親の状態を変えない。次のフレームで知らせる。
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}
