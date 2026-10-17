/// アスペクト 1 件の詳細。
///
/// **解釈は出さない。** アプリ側では占星術的な読みを行わない（CLAUDE.md）。
/// ここに並べるのは計算結果と定義値だけで、「このアスペクトが何を意味するか」
/// は書かない。読みは利用者が行い、必要なら AI 出力（Phase 8）へ渡す。
///
/// 両端の位置・種別の定義・角度の内訳・同時に成立した他の候補を出す。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/overlay_providers.dart';
import '../../core/angle.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_point_ref.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../l10n/astrology_labels.dart';
import 'point_labels.dart';

Future<void> showAspectDetailSheet(
  BuildContext context, {
  required Aspect aspect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => AspectDetailSheet(aspect: aspect),
  );
}

class AspectDetailSheet extends ConsumerWidget {
  const AspectDetailSheet({required this.aspect, super.key});

  final Aspect aspect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chart = ref.watch(natalChartProvider).valueOrNull;
    if (chart == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final settings = ref.watch(calculationSettingsProvider);

    // **クロスチャートのオーブは外側のチャートのプロファイルで判定している**
    // （`TransitChartCalculator` が Transit のオーブを渡す）。
    // `from` 側（ネイタル）のプロファイルを引くと、設定を変えたときに
    // 表示だけが食い違う。
    final orbProfileType = aspect.isCrossChart
        ? aspect.to.chartType
        : aspect.from.chartType;
    final allowedOrb = settings.orbProfiles
        .forChart(orbProfileType)
        .orbFor(aspect.type);

    // 点はそれぞれ自分のチャートから引く。同じ ID の点が両方にあるので、
    // ネイタルから引くと別の瞬間の位置を出してしまう。
    // 重ねているチャート（トランジット / progressed）。
    final overlay = ref.watch(overlayChartProvider).valueOrNull;
    HoroscopeChart? chartOf(ChartPointRef target) => switch (target.chartType) {
      ChartType.natal => chart,
      ChartType.transit =>
        overlay?.chartType == ChartType.transit ? overlay : null,
      ChartType.progressed =>
        overlay?.chartType == ChartType.progressed ? overlay : null,
    };

    // 同じペアに同時に成立した他の種別（120° は Trine でもあり
    // Trinovile でもある）。主を選ばずそのまま並べる。
    final samePair =
        (aspect.isCrossChart
                ? (overlay?.crossChartAspects ?? const <Aspect>[])
                      .where(
                        (other) =>
                            other.from == aspect.from && other.to == aspect.to,
                      )
                      .toList(growable: false)
                : chart.aspectsForPair(aspect.from, aspect.to))
            .where((other) => other.type != aspect.type)
            .toList(growable: false);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: <Widget>[
            Text(
              '${_labelOf(chartOf(aspect.from), aspect.from)}'
              '　${labelOfAspectType(aspect.type)}　'
              '${_labelOf(chartOf(aspect.to), aspect.to)}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),

            _Section('種別'),
            _Row(
              '名称',
              '${labelOfAspectType(aspect.type)}'
                  '（${labelOfAspectTypeEn(aspect.type)}）',
            ),
            _Row('分類', labelOfAspectCategory(aspect.category)),
            _Row('harmonic', '${aspect.harmonic} 分割'),
            _Row('理論角度', '${aspect.exactAngle.toStringAsFixed(4)}°'),

            const Divider(height: 24),
            _Section('角度'),
            _Row('実分離角', '${aspect.actualSeparation.toStringAsFixed(4)}°'),
            _Row(
              'オーブ',
              Dms.fromDegrees(aspect.orb).toDegreeMinuteSecondString(),
            ),
            _Row('許容オーブ', '${allowedOrb.toStringAsFixed(2)}°'),
            // 許容オーブのどこまで使っているか。狭いほど理論角度に近い。
            // 「近いほど強い」は占星術的な解釈なので書かない。
            _Row(
              '許容オーブに対する比',
              '${(aspect.orb / allowedOrb * 100).toStringAsFixed(1)}%',
            ),

            const Divider(height: 24),
            _Section('両端の位置'),
            _PointTile(chart: chartOf(aspect.from), pointRef: aspect.from),
            _PointTile(chart: chartOf(aspect.to), pointRef: aspect.to),

            if (samePair.isNotEmpty) ...<Widget>[
              const Divider(height: 24),
              _Section('同じペアに成立した他の種別'),
              // 候補は捨てない（D-06）。角度が同じでも別の種別として扱う。
              for (final other in samePair)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(labelOfAspectType(other.type)),
                  subtitle: Text(
                    '${labelOfAspectCategory(other.category)}'
                    '　理論角度 ${other.exactAngle.toStringAsFixed(2)}°'
                    '　オーブ '
                    '${Dms.fromDegrees(other.orb).toDegreeMinuteString()}',
                    style: theme.textTheme.bodySmall,
                  ),
                  onTap: () {
                    Navigator.of(context).pop();
                    showAspectDetailSheet(context, aspect: other);
                  },
                ),
            ],

            const Divider(height: 24),
            // 円の該当天体を強調する導線。選択は表示状態で、
            // 計算データは書き換えない。
            Wrap(
              spacing: 8,
              children: <Widget>[
                for (final target in <ChartPointRef>[aspect.from, aspect.to])
                  OutlinedButton(
                    onPressed: () {
                      // **その点が載っているチャートへ切り替える。**
                      // トランジットの点をネイタル表示で選んでも、円には
                      // その点が無いので強調されない。
                      if (ref.read(selectedChartTypeProvider) !=
                          target.chartType) {
                        ref.read(selectedChartTypeProvider.notifier).state =
                            target.chartType;
                      }
                      ref.read(selectedChartPointProvider.notifier).state =
                          target;
                      // 詳細だけ閉じると一覧が残って円が見えない。
                      // 円まで戻す。
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    },
                    child: Text('${_labelOf(chartOf(target), target)}を円で見る'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _labelOf(HoroscopeChart? chart, ChartPointRef target) {
    final point = chart?.pointById(target.pointId);
    return point == null ? target.pointId : labelOfChartPoint(point);
  }
}

class _PointTile extends StatelessWidget {
  const _PointTile({required this.chart, required this.pointRef});

  final HoroscopeChart? chart;
  final ChartPointRef pointRef;

  @override
  Widget build(BuildContext context) {
    final source = chart;
    final point = source?.pointById(pointRef.pointId);
    if (source == null || point == null) {
      return _Row('—', pointRef.pointId);
    }

    final dms = Dms.fromDegrees(point.degreeInSign);
    final house = point.house;
    final retrograde = point is MovingChartPoint && point.isRetrograde
        ? '　逆行'
        : '';

    // ハウス番号はどちらのチャートのカスプで判定したものかを添える（D-22）。
    final houseText = house == null
        ? ''
        : '　${labelOfHouse(house, reference: source.houseReference, ownChartType: source.chartType)}';

    return _Row(
      labelOfChartPoint(point),
      '${labelOfZodiacSign(point.sign)} ${dms.toDegreeMinuteString()}'
      '$houseText$retrograde',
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
            width: 148,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
