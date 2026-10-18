/// 感受点 1 件の詳細。
///
/// **解釈は出さない。** 並べるのは計算結果と定義値だけ（CLAUDE.md）。
/// 「この配置が何を意味するか」は書かない。
///
/// 円では読み取れない数値をここで出す。度分秒・生の黄経・黄緯・
/// 1 日あたりの黄経速度・逆行。関連アスペクトからアスペクト詳細へ繋ぐ。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../chart/aspect_detail_sheet.dart';
import '../chart/point_labels.dart';
import '../l10n/astrology_labels.dart';

Future<void> showPointDetailSheet(
  BuildContext context, {
  required HoroscopeChart chart,
  required ChartPoint point,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => PointDetailSheet(chart: chart, point: point),
  );
}

class PointDetailSheet extends ConsumerWidget {
  const PointDetailSheet({required this.chart, required this.point, super.key});

  final HoroscopeChart chart;
  final ChartPoint point;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final natal = ref.watch(natalChartProvider).valueOrNull;
    final house = point.house;
    final moving = point is MovingChartPoint ? point as MovingChartPoint : null;
    final body = point is BodyPosition ? point as BodyPosition : null;

    // 同一チャート内とクロスチャートの両方。相手を引くチャートが違うので
    // 分けて並べる。混ざると度数を読み違える。
    final related = chart.aspectsInvolving(point.refIn(chart.chartType));

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: <Widget>[
            Text(labelOfChartPoint(point), style: theme.textTheme.titleMedium),
            Text(
              labelOfChartType(chart.chartType),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),

            _Section('位置'),
            _Row('サイン', labelOfZodiacSign(point.sign)),
            _Row(
              'サイン内度数',
              Dms.fromDegrees(point.degreeInSign).toDegreeMinuteSecondString(),
            ),
            // 生の黄経。円にもサイン表記にも出てこない値。
            _Row('黄経', '${point.longitude.toStringAsFixed(6)}°'),
            if (house != null)
              _Row(
                '在室ハウス',
                labelOfHouse(
                  house,
                  reference: chart.houseReference,
                  ownChartType: chart.chartType,
                ),
              ),

            if (body != null) ...<Widget>[
              const Divider(height: 24),
              _Section('軌道'),
              _Row('黄緯', '${body.latitude.toStringAsFixed(6)}°'),
              _Row('地心距離', '${body.distanceAu.toStringAsFixed(6)} au'),
            ],

            if (moving != null) ...<Widget>[
              const Divider(height: 24),
              _Section('速度'),
              _Row(
                '黄経速度',
                '${moving.longitudeSpeedPerDay.toStringAsFixed(6)}°/日',
              ),
              // **黄経速度が負なら逆行。** 天文学的事実であって慣習ではない。
              _Row('進行', moving.isRetrograde ? '逆行' : '順行'),
            ],

            ..._typeSpecific(point),

            const Divider(height: 24),
            _Section('関連アスペクト'),
            if (related.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('関連アスペクトなし', style: theme.textTheme.bodySmall),
              ),
            for (final aspect in related)
              _RelatedAspectRow(
                aspect: aspect,
                point: point,
                chart: chart,
                natal: natal,
              ),
          ],
        ),
      ),
    );
  }

  /// 種別ごとに持っている方式や判定結果。
  ///
  /// **どの方式で出した値かを必ず出す。** 流派が分かれる項目は、
  /// 方式が分からないと後から解釈できない。
  List<Widget> _typeSpecific(ChartPoint point) {
    return switch (point) {
      LunarNodePosition(:final nodeType) => <Widget>[
        const Divider(height: 24),
        _Section('方式'),
        _Row('ノード', labelOfLunarNodeType(nodeType)),
      ],
      LilithPosition(:final type) => <Widget>[
        const Divider(height: 24),
        _Section('方式'),
        _Row('リリス', labelOfLilithType(type)),
      ],
      PartOfFortunePosition(:final formula, :final isDayChart) => <Widget>[
        const Divider(height: 24),
        _Section('方式'),
        _Row('式', labelOfPartOfFortuneFormula(formula)),
        // 境界付近の扱いが流派で分かれるので判定結果も出す。
        _Row('昼夜の判定', isDayChart ? '昼' : '夜'),
      ],
      AnglePosition(:final isDerived) => <Widget>[
        const Divider(height: 24),
        _Section('求め方'),
        _Row('算出', isDerived ? '対向から導出（180°）' : 'エンジンの戻り値'),
      ],
      _ => const <Widget>[],
    };
  }
}

/// 関連アスペクトの 1 行。タップでアスペクト詳細へ。
class _RelatedAspectRow extends StatelessWidget {
  const _RelatedAspectRow({
    required this.aspect,
    required this.point,
    required this.chart,
    required this.natal,
  });

  final Aspect aspect;
  final ChartPoint point;
  final HoroscopeChart chart;
  final HoroscopeChart? natal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counterpart = aspect.counterpartOf(point.refIn(chart.chartType));
    // 相手は自分のチャートにいるとは限らない。クロスチャートでは
    // ネイタル側から引く。
    final counterpartChart = counterpart?.chartType == chart.chartType
        ? chart
        : natal;
    final other = counterpart == null
        ? null
        : counterpartChart?.pointById(counterpart.pointId);

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        '${other == null ? counterpart?.pointId ?? '?' : labelOfChartPoint(other)}'
        '　${labelOfAspectType(aspect.type)}',
      ),
      subtitle: Text(
        '${labelOfAspectCategory(aspect.category)}'
        '　オーブ ${Dms.fromDegrees(aspect.orb).toDegreeMinuteString()}'
        '${aspect.isCrossChart ? '　${labelOfChartType(ChartType.natal)}との間' : ''}',
        style: theme.textTheme.bodySmall,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showAspectDetailSheet(context, aspect: aspect),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 120,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
