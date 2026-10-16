/// AI 出力の範囲を決める Bottom Sheet。
///
/// **円の表示フィルタとは別の状態**（docs/ai-export-spec.md の原則）。
/// ここを絞っても円の見た目は変わらないし、円から外した点をここで
/// 含めることもできる。
///
/// 既定は**計算した全件**。ただし全件はトランジットを重ねると
/// 27 万文字規模になり、AI へ渡すと読み落とされる。**出力サイズを
/// その場に出して、絞った効果が見えるようにする。**
///
/// 即時反映で保存ボタンは置かない。ただし**保存はしない**（探索のための
/// 一時状態。アプリを閉じると全件へ戻る）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/export_providers.dart';
import '../../domain/export/ai_export_scope.dart';
import '../../domain/model/aspect_category.dart';
import '../../domain/model/aspect_type.dart';
import '../../domain/model/asteroid_type.dart';
import '../../domain/settings/point_display_filter.dart';
import '../l10n/astrology_labels.dart';

Future<void> showAiExportScopeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const AiExportScopeSheet(),
  );
}

class AiExportScopeSheet extends ConsumerWidget {
  const AiExportScopeSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scope = ref.watch(aiExportScopeProvider);
    final points = scope.points;
    final aspects = scope.aspects;

    void update(AiExportScope next) {
      ref.read(aiExportScopeProvider.notifier).state = next;
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const _SheetHeader(),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                children: <Widget>[
                  _SectionTitle('天体・感受点'),
                  for (final group in ChartPointGroup.values)
                    SwitchListTile(
                      dense: true,
                      title: Text(labelOfChartPointGroup(group)),
                      value: points.allowsGroup(group),
                      onChanged: (enabled) => update(
                        scope.copyWith(
                          points: points.withGroupEnabled(group, enabled),
                        ),
                      ),
                    ),

                  if (points.allowsGroup(ChartPointGroup.asteroids))
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Column(
                        children: <Widget>[
                          for (final type in AsteroidType.values)
                            CheckboxListTile(
                              dense: true,
                              title: Text(labelOfBody(type.body)),
                              value: points.enabledAsteroids.contains(type),
                              onChanged: (enabled) => update(
                                scope.copyWith(
                                  points: points.withAsteroidEnabled(
                                    type,
                                    enabled ?? false,
                                  ),
                                ),
                              ),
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
                      subtitle: Text(
                        '${AspectType.inCategory(category).length} 種類',
                        style: theme.textTheme.bodySmall,
                      ),
                      value: aspects.allowsCategory(category),
                      onChanged: (enabled) {
                        final next = <AspectCategory>[
                          for (final existing in AspectCategory.values)
                            if (existing == category
                                ? enabled
                                : aspects.allowsCategory(existing))
                              existing,
                        ];
                        update(
                          scope.copyWith(aspects: aspects.withCategories(next)),
                        );
                      },
                    ),

                  // ここが件数に最も効く。全件だとクロスチャートが
                  // 300 件規模まで増える。
                  SwitchListTile(
                    dense: true,
                    title: const Text('感受点どうしのアスペクト'),
                    subtitle: Text(
                      '件数が大きく増える。外すと出力が短くなる',
                      style: theme.textTheme.bodySmall,
                    ),
                    value: aspects.includeSensitivePointPairs,
                    onChanged: (enabled) => update(
                      scope.copyWith(
                        aspects: aspects.withSensitivePointPairs(enabled),
                      ),
                    ),
                  ),

                  ExpansionTile(
                    title: const Text('アスペクトを個別に選ぶ'),
                    children: <Widget>[
                      for (final category in AspectCategory.values)
                        if (aspects.allowsCategory(category))
                          for (final type in AspectType.inCategory(category))
                            CheckboxListTile(
                              dense: true,
                              title: Text(labelOfAspectType(type)),
                              subtitle: Text(
                                '${labelOfAspectCategory(category)}'
                                '　${type.exactAngle.toStringAsFixed(2)}°',
                                style: theme.textTheme.bodySmall,
                              ),
                              value: !aspects.disabledTypes.contains(type),
                              onChanged: (enabled) => update(
                                scope.copyWith(
                                  aspects: aspects.withTypeEnabled(
                                    type,
                                    enabled ?? false,
                                  ),
                                ),
                              ),
                            ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 見出しと**いまの出力サイズ**。
///
/// 絞った効果がその場で分かるように、文字数を出す。
/// 「どのくらい大きいのか」が分からないまま渡すと、AI 側で
/// 読み落とされていることに気づけない。
class _SheetHeader extends ConsumerWidget {
  const _SheetHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final json = ref.watch(aiExportJsonBuilderProvider)();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('AI 出力の範囲', style: theme.textTheme.titleMedium),
                Text(
                  json == null
                      ? '円の表示とは別の設定です'
                      : 'いまの出力 ${_formatLength(json.length)}　／　'
                            '円の表示とは別の設定です',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              ref.read(aiExportScopeProvider.notifier).state =
                  AiExportScope.all();
            },
            child: const Text('全件に戻す'),
          ),
        ],
      ),
    );
  }

  /// 1,234 文字 / 12.3 万文字。桁が多いと読み取れないので丸める。
  static String _formatLength(int length) {
    if (length < 10000) return '$length 文字';
    return '約 ${(length / 10000).toStringAsFixed(1)} 万文字';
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
