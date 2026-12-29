/// チャートのパネル「アスペクト」タブ。**選択中の 1 点の関連行**とカテゴリ切替。
///
/// 円に引いている線と同じものを出す。二重円ではネイタルの中と、重ねた
/// チャートとの間を分ける。
///
/// 行は `selectedPointAspectsProvider`（円と同じ表示条件）。行を押すと既存の
/// `showAspectDetailSheet` を開く。全ペアの比較（マトリクス）は一覧に置く（D-29）。
///
/// カテゴリの切替は円の線の条件（`aspectFilterProvider`）を変える。
/// 一覧専用の絞り込み・AI 出力範囲には触れない。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import '../../application/chart_providers.dart';
import '../../application/overlay_providers.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/aspect_category.dart';
import '../../domain/model/chart_type.dart';
import '../l10n/astrology_labels.dart';
import 'analysis_common.dart';
import 'aspect_detail_sheet.dart';
import 'aspect_matrix.dart';
import 'chart_symbols.dart';
import 'chart_theme.dart';
import 'point_labels.dart';

class RelatedAspectsTab extends ConsumerWidget {
  const RelatedAspectsTab({this.scrollController, super.key});

  /// 分析シートのスクロール（シートの引き上げと連動する）。
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(aspectFilterProvider);
    final selected = ref.watch(selectedChartPointProvider);
    final detail = ref.watch(selectedPointDetailProvider);
    final overlayType = ref.watch(overlayChartTypeProvider);
    final theme = Theme.of(context);
    final note = theme.textTheme.bodySmall?.copyWith(
      color: ChartColors.subtext,
    );

    List<Aspect> byOrb(List<Aspect> aspects) =>
        <Aspect>[...aspects]..sort((a, b) => a.orb.compareTo(b.orb));

    // 円に引いている線と同じ。ネイタルの点はネイタルの中と重ねたチャートとの
    // 間、外側の点は重ねたチャートとの間だけ（外側どうしは円に引かない）。
    final point = detail?.point;
    final isNatal = detail?.chart.chartType == ChartType.natal;
    final inside = isNatal
        ? byOrb(ref.watch(selectedPointAspectsProvider))
        : const <Aspect>[];
    final cross = byOrb(ref.watch(selectedPointCrossChartAspectsProvider));

    String otherName(Aspect aspect) {
      final counterpart = aspect.counterpartOf(selected!);
      if (counterpart == null) return '?';
      final other = ref
          .read(chartOfTypeProvider(counterpart.chartType))
          ?.pointById(counterpart.pointId);
      return other == null ? counterpart.pointId : labelOfChartPoint(other);
    }

    return ListView(
      controller: scrollController,
      padding: panelHorizontalPadding.copyWith(bottom: 16),
      children: <Widget>[
        const SizedBox(height: 8),
        AspectCategoryChips(
          isSelected: filter.allowsCategory,
          onChanged: (category, enabled) {
            // 表示設定のシートと同じ更新のしかた（円とパネルに同じ条件）。
            final next = <AspectCategory>[
              for (final existing in AspectCategory.values)
                if (existing == category
                    ? enabled
                    : filter.allowsCategory(existing))
                  existing,
            ];
            ref.read(aspectFilterProvider.notifier).state = filter
                .withCategories(next);
          },
        ),
        if (point == null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text('円の天体を選ぶと、その天体のアスペクトを並べます', style: note),
          )
        else ...<Widget>[
          // 二重円では重ねたチャートとの間を先に出す（その表示で見たいもの）。
          if (overlayType != null) ...<Widget>[
            // 相手のチャートを見出しにする（外側の点の相手はネイタル）。
            PanelHeading(
              '${labelOfChartType(isNatal ? overlayType : ChartType.natal)}'
              'とのアスペクト　${cross.length}件',
            ),
            if (cross.isEmpty) Text('表示中の種別・天体では成立していません', style: note),
            for (final aspect in cross)
              _RelatedRow(aspect: aspect, otherName: otherName(aspect)),
          ],
          if (isNatal) ...<Widget>[
            PanelHeading(
              overlayType == null
                  ? '${labelOfChartPoint(point)}のアスペクト　${inside.length}件'
                  : '${labelOfChartType(ChartType.natal)}の中　${inside.length}件',
            ),
            if (inside.isEmpty) Text('表示中の種別・天体では成立していません', style: note),
            for (final aspect in inside)
              _RelatedRow(aspect: aspect, otherName: otherName(aspect)),
          ],
        ],
      ],
    );
  }
}

class _RelatedRow extends StatelessWidget {
  const _RelatedRow({required this.aspect, required this.otherName});

  final Aspect aspect;
  final String otherName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label:
          '$otherName　${labelOfAspectType(aspect.type)}'
          '　オーブ ${degreeMinuteText(aspect.orb)}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => showAspectDetailSheet(context, aspect: aspect),
        child: Container(
          constraints: const BoxConstraints(minHeight: minTapTarget),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: ChartColors.border)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 28,
                child: Text(
                  symbolOfAspectType(aspect.type),
                  style: TextStyle(
                    fontFamily: symbolFontFamily,
                    fontSize: 16,
                    color: aspectSymbolColor(aspect),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '$otherName　${labelOfAspectType(aspect.type)}',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              Text(
                'オーブ ${degreeMinuteText(aspect.orb)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: ChartColors.subtext,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
