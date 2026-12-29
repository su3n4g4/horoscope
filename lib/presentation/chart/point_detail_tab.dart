/// チャートのパネル「天体詳細」タブ。**選択中の 1 点の精密値**。
///
/// サイン・度分秒・黄経・黄経速度・逆行・在室。取得できる項目だけを出す
/// （感受点は速度を持たないものがある）。全件の比較は一覧の天体に置く（D-29）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analysis_panel_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/chart_point.dart';
import '../l10n/astrology_labels.dart';
import 'analysis_common.dart';
import 'chart_theme.dart';

class PointDetailTab extends ConsumerWidget {
  const PointDetailTab({this.scrollController, super.key});

  /// 分析シートのスクロール（シートの引き上げと連動する）。
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(selectedPointDetailProvider);
    final theme = Theme.of(context);
    final point = detail?.point;

    if (point == null) {
      return ListView(
        controller: scrollController,
        padding: panelHorizontalPadding.copyWith(top: 16, bottom: 16),
        children: <Widget>[
          Text(
            '円の天体を選ぶと、その天体の精密値を並べます',
            style: theme.textTheme.bodySmall?.copyWith(
              color: ChartColors.subtext,
            ),
          ),
        ],
      );
    }

    final moving = point is MovingChartPoint ? point : null;
    final house = point.house;

    return ListView(
      controller: scrollController,
      padding: panelHorizontalPadding.copyWith(top: 4, bottom: 16),
      children: <Widget>[
        _ValueRow('サイン', labelOfZodiacSign(point.sign)),
        _ValueRow(
          'サイン内度数',
          Dms.fromDegrees(point.degreeInSign).toDegreeMinuteSecondString(),
        ),
        _ValueRow('黄経', '${point.longitude.toStringAsFixed(6)}°'),
        if (moving != null) ...<Widget>[
          _ValueRow(
            '黄経速度',
            '${moving.longitudeSpeedPerDay.toStringAsFixed(6)}°/日',
          ),
          // **黄経速度が負なら逆行。** 天文学的事実であって慣習ではない。
          _ValueRow('進行', moving.isRetrograde ? '逆行' : '順行'),
        ],
        _ValueRow(
          '在室',
          house == null
              ? '–'
              : labelOfHouse(
                  house,
                  reference: detail!.chart.houseReference,
                  ownChartType: detail.chart.chartType,
                ),
        ),
      ],
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ChartColors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: ChartColors.subtext,
              ),
            ),
          ),
          // 文字拡大・狭い幅では折り返す。
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: ChartColors.text,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
