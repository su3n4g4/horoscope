/// トランジットの対象日時の表示と操作。
///
/// 対象日時は UTC で持っているので、表示と入力のときだけ**基準地点の
/// タイムゾーン**へ直す。端末のローカル時刻は使わない（出生地が
/// 端末の現在地と同じとは限らない）。
///
/// 操作は前へ・次へ・日時の直接指定・現在日時へ戻るの 4 つ。
/// 移動幅は移動単位（`D-12`。既定は 1 日）で決まる。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/transit_providers.dart';
import '../../core/time_zone.dart';
import '../../domain/settings/date_step.dart';
import '../l10n/astrology_labels.dart';

class TransitDateBar extends ConsumerWidget {
  const TransitDateBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final birthData = ref.watch(birthDataProvider);
    final targetUtc = ref.watch(targetDateTimeProvider);
    final step = ref.watch(dateStepProvider);
    if (birthData == null) return const SizedBox.shrink();

    final controller = ref.read(targetDateTimeProvider.notifier);
    final stepLabel = labelOfDateStep(step);

    return Container(
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                tooltip: '$stepLabel前へ',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left),
                onPressed: controller.previous,
              ),
              // 日時そのものを押すと直接指定できる。前後ボタンだけだと
              // 離れた日付へ行くのに何度も押すことになる。
              Expanded(
                child: TextButton(
                  onPressed: () => _pickDateTime(
                    context: context,
                    ref: ref,
                    targetUtc: targetUtc,
                    zoneId: birthData.timeZoneId,
                  ),
                  child: Text(
                    formatTargetDateTime(
                      targetUtc: targetUtc,
                      zoneId: birthData.timeZoneId,
                    ),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
              IconButton(
                tooltip: '$stepLabel次へ',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right),
                onPressed: controller.next,
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: DropdownButton<DateStep>(
                  value: step,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  // 前後ボタンの移動幅。ここを変えても対象日時は動かない。
                  items: <DropdownMenuItem<DateStep>>[
                    for (final candidate in DateStep.values)
                      DropdownMenuItem<DateStep>(
                        value: candidate,
                        child: Text(labelOfDateStep(candidate)),
                      ),
                  ],
                  onChanged: (next) {
                    if (next == null) return;
                    ref.read(dateStepProvider.notifier).state = next;
                  },
                ),
              ),
              TextButton.icon(
                onPressed: controller.resetToNow,
                icon: const Icon(Icons.today_outlined, size: 18),
                label: const Text('現在へ'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 日付と時刻を基準地点のローカル時刻で選ばせ、UTC へ直して渡す。
  ///
  /// **選んだ壁時計時刻はタイムゾーンを通して UTC 化する。**
  /// 端末のオフセットで引き算しない。
  Future<void> _pickDateTime({
    required BuildContext context,
    required WidgetRef ref,
    required DateTime targetUtc,
    required String zoneId,
  }) async {
    final zoned = TimeZoneService.toZone(zoneId: zoneId, utc: targetUtc);

    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(zoned.year, zoned.month, zoned.day),
      // 同梱の天体暦ファイルの範囲（西暦 1800〜2400）に合わせる。
      firstDate: DateTime(1800),
      lastDate: DateTime(2400),
    );
    if (date == null || !context.mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: zoned.hour, minute: zoned.minute),
    );
    if (time == null) return;

    final resolved = TimeZoneService.resolve(
      zoneId: zoneId,
      localWallClock: DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
    ref.read(targetDateTimeProvider.notifier).setTarget(resolved.utc);
  }
}

/// トランジットの計算が失敗したときの案内。
///
/// **ネイタルは出し続ける。** 外側が計算できないことは、内側を
/// 隠す理由にならない。
class TransitErrorNotice extends StatelessWidget {
  const TransitErrorNotice({required this.error, super.key});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(
        'この日時のトランジットを計算できませんでした。\n$error',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
    );
  }
}

/// 対象日時を基準地点のローカル時刻として書く。
///
/// 例: `2026年9月6日 21:00 JST`。タイムゾーンの略称まで出すのは、
/// どの地点の時刻として読むのかを曖昧にしないため。
String formatTargetDateTime({
  required DateTime targetUtc,
  required String zoneId,
}) {
  final zoned = TimeZoneService.toZone(zoneId: zoneId, utc: targetUtc);
  final hour = zoned.hour.toString().padLeft(2, '0');
  final minute = zoned.minute.toString().padLeft(2, '0');

  return '${zoned.year}年${zoned.month}月${zoned.day}日 '
      '$hour:$minute ${zoned.timeZoneName}';
}
