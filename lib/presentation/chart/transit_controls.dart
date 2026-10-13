/// トランジットの対象日時の表示。
///
/// 対象日時は UTC で持っているので、表示のときだけ**基準地点の
/// タイムゾーン**へ直す。端末のローカル時刻は使わない（出生地が
/// 端末の現在地と同じとは限らない）。
///
/// 前へ・次へ・現在へ戻るの操作は後続のタスクで足す。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/transit_providers.dart';
import '../../core/time_zone.dart';

class TransitHeader extends ConsumerWidget {
  const TransitHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final birthData = ref.watch(birthDataProvider);
    final targetUtc = ref.watch(targetDateTimeProvider);
    if (birthData == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.schedule_outlined,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              formatTargetDateTime(
                targetUtc: targetUtc,
                zoneId: birthData.timeZoneId,
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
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
