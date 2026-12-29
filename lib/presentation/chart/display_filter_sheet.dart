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
            // 項目はチップでまとめて並べ、縦に長くしない（探しやすさ優先）。
            _SectionTitle('天体・感受点'),
            _Chips(
              children: <Widget>[
                for (final group in ChartPointGroup.values)
                  _Chip(
                    label: labelOfChartPointGroup(group),
                    selected: pointFilter.allowsGroup(group),
                    onSelected: (enabled) {
                      ref.read(pointDisplayFilterProvider.notifier).state =
                          pointFilter.withGroupEnabled(group, enabled);
                    },
                  ),
              ],
            ),

            // 小惑星はグループを有効にしたうえで個別にも選べる。
            if (pointFilter.allowsGroup(ChartPointGroup.asteroids)) ...<Widget>[
              _SubTitle('小惑星を個別に'),
              _Chips(
                children: <Widget>[
                  for (final type in AsteroidType.values)
                    _Chip(
                      label: labelOfBody(type.body),
                      selected: pointFilter.enabledAsteroids.contains(type),
                      onSelected: (enabled) {
                        ref.read(pointDisplayFilterProvider.notifier).state =
                            pointFilter.withAsteroidEnabled(type, enabled);
                      },
                    ),
                ],
              ),
            ],

            const Divider(height: 24),
            _SectionTitle('アスペクト'),
            _Chips(
              children: <Widget>[
                for (final category in AspectCategory.values)
                  _Chip(
                    label: labelOfAspectCategory(category),
                    selected: aspectFilter.allowsCategory(category),
                    onSelected: (enabled) {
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
              ],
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
                ref.read(aspectFilterProvider.notifier).state = aspectFilter
                    .withSensitivePointPairs(enabled);
              },
            ),

            // 個別の種別は普段は畳んでおく。情報量は多くてよいが、
            // 常に全部を露出させない。開いたらカテゴリごとにチップで並べる。
            ExpansionTile(
              title: const Text('アスペクトを個別に選ぶ'),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final category in AspectCategory.values)
                  if (aspectFilter.allowsCategory(category)) ...<Widget>[
                    _SubTitle(labelOfAspectCategory(category)),
                    _Chips(
                      children: <Widget>[
                        for (final type in AspectType.inCategory(category))
                          _Chip(
                            label:
                                '${labelOfAspectType(type)}'
                                ' ${type.exactAngle.toStringAsFixed(type.exactAngle % 1 == 0 ? 0 : 2)}°',
                            selected: !aspectFilter.disabledTypes.contains(
                              type,
                            ),
                            onSelected: (enabled) {
                              ref.read(aspectFilterProvider.notifier).state =
                                  aspectFilter.withTypeEnabled(type, enabled);
                            },
                          ),
                      ],
                    ),
                  ],
                const SizedBox(height: 8),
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

class _SubTitle extends StatelessWidget {
  const _SubTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium),
    );
  }
}

/// チップを折り返して並べる。
class _Chips extends StatelessWidget {
  const _Chips({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(spacing: 6, runSpacing: 4, children: children),
    );
  }
}

/// 表示・非表示を切り替えるチップ。選択中はチェックを付け、色だけに頼らない。
class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: true,
      onSelected: onSelected,
    );
  }
}
