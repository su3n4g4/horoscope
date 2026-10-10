/// 表示フィルタの Bottom Sheet。
///
/// **即時反映。保存ボタンは置かない。** 切り替えた瞬間に円へ反映され、
/// 変更は自動で保存される（`persistDisplaySettingsProvider`）。
///
/// ここで隠すのは表示だけで、計算結果は減らない。
/// 戻せば同じものがそのまま出る。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../domain/model/aspect_category.dart';
import '../../domain/model/aspect_type.dart';
import '../../domain/model/asteroid_type.dart';
import '../../domain/settings/point_display_filter.dart';
import '../l10n/astrology_labels.dart';

/// 表示グループの日本語名。
const Map<ChartPointGroup, String> _groupLabels = <ChartPointGroup, String>{
  ChartPointGroup.majorPlanets: '主要 10 天体',
  ChartPointGroup.nodes: 'ノード',
  ChartPointGroup.lilith: 'リリス',
  ChartPointGroup.chiron: 'キロン',
  ChartPointGroup.partOfFortune: 'パート・オブ・フォーチュン',
  ChartPointGroup.vertex: 'Vertex / Anti-Vertex',
  ChartPointGroup.asteroids: '小惑星',
};

Future<void> showDisplayFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const DisplayFilterSheet(),
  );
}

class DisplayFilterSheet extends ConsumerWidget {
  const DisplayFilterSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final pointFilter = ref.watch(pointDisplayFilterProvider);
    final aspectFilter = ref.watch(aspectFilterProvider);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          children: <Widget>[
            _SectionTitle('天体・感受点'),
            for (final group in ChartPointGroup.values)
              SwitchListTile(
                dense: true,
                title: Text(_groupLabels[group] ?? group.id),
                value: pointFilter.allowsGroup(group),
                onChanged: (enabled) {
                  ref.read(pointDisplayFilterProvider.notifier).state =
                      pointFilter.withGroupEnabled(group, enabled);
                },
              ),

            // 小惑星はグループを有効にしたうえで個別にも選べる。
            if (pointFilter.allowsGroup(ChartPointGroup.asteroids))
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Column(
                  children: <Widget>[
                    for (final type in AsteroidType.values)
                      CheckboxListTile(
                        dense: true,
                        title: Text(labelOfBody(type.body)),
                        value: pointFilter.enabledAsteroids.contains(type),
                        onChanged: (enabled) {
                          ref.read(pointDisplayFilterProvider.notifier).state =
                              pointFilter.withAsteroidEnabled(
                            type,
                            enabled ?? false,
                          );
                        },
                      ),
                  ],
                ),
              ),

            const Divider(height: 24),
            _SectionTitle('アスペクト'),
            for (final category in AspectCategory.values)
              SwitchListTile(
                dense: true,
                title: Text(labelOfAspectCategory(category)),
                value: aspectFilter.allowsCategory(category),
                onChanged: (enabled) {
                  final next = <AspectCategory>[
                    for (final existing in AspectCategory.values)
                      if (existing == category
                          ? enabled
                          : aspectFilter.allowsCategory(existing))
                        existing,
                  ];
                  ref.read(aspectFilterProvider.notifier).state =
                      aspectFilter.withCategories(next);
                },
              ),

            SwitchListTile(
              dense: true,
              title: const Text('感受点どうしのアスペクト'),
              subtitle: Text(
                'ノードとパート・オブ・フォーチュンなど。既定では隠す',
                style: theme.textTheme.bodySmall,
              ),
              value: aspectFilter.includeSensitivePointPairs,
              onChanged: (enabled) {
                ref.read(aspectFilterProvider.notifier).state =
                    aspectFilter.withSensitivePointPairs(enabled);
              },
            ),

            // 個別の種別は普段は畳んでおく。情報量は多くてよいが、
            // 常に全部を露出させない。
            ExpansionTile(
              title: const Text('アスペクトを個別に選ぶ'),
              children: <Widget>[
                for (final category in AspectCategory.values)
                  if (aspectFilter.allowsCategory(category))
                    for (final type in AspectType.inCategory(category))
                      CheckboxListTile(
                        dense: true,
                        title: Text(labelOfAspectType(type)),
                        subtitle: Text(
                          '${labelOfAspectCategory(category)}'
                          '　${type.exactAngle.toStringAsFixed(2)}°',
                          style: theme.textTheme.bodySmall,
                        ),
                        value: !aspectFilter.disabledTypes.contains(type),
                        onChanged: (enabled) {
                          ref.read(aspectFilterProvider.notifier).state =
                              aspectFilter.withTypeEnabled(
                            type,
                            enabled ?? false,
                          );
                        },
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }
}
