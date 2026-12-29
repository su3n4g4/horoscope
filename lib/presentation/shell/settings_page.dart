/// 設定画面（D-32）。上から出生情報 → 表示設定 → アプリ情報（計算エンジン・ライセンス）。
///
/// 計算エンジンの診断カードで「実機で計算エンジンが生きているか」を目視確認できる。
/// 初期化に失敗したときの案内は先頭にも出す。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/ephemeris_providers.dart';
import '../chart/display_filter_sheet.dart';
import '../settings/birth_data_form.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initialization = ref.watch(ephemerisInitializationProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 初期化に失敗したときは、診断を下へ移しても案内は先頭に出す。
          if (initialization.hasError)
            Card(
              color: theme.colorScheme.errorContainer,
              child: ListTile(
                leading: Icon(
                  Icons.error_outline,
                  color: theme.colorScheme.onErrorContainer,
                ),
                title: Text(
                  '計算エンジンの初期化に失敗しました',
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
                subtitle: Text(
                  '下の「アプリ情報」で詳細を確認できます',
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ),
          // 1. 出生情報（出生日時・出生地・座標・タイムゾーン）。
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('出生情報', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  const BirthDataForm(),
                ],
              ),
            ),
          ),
          // 2. 表示設定。円の「表示」と同じシート・同じ状態を開く（二重に保存しない）。
          Card(
            child: ListTile(
              title: const Text('表示設定'),
              subtitle: const Text('円に描く天体・アスペクトの種類（チャートの「表示」と共通）'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showDisplayFilterSheet(context),
            ),
          ),
          const Card(
            child: ListTile(
              title: Text('占星術設定'),
              subtitle: Text('ハウス方式・Node・Lilith などの切替は後続で実装します'),
              enabled: false,
            ),
          ),
          // 3. アプリ情報（診断とライセンス）。
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
            child: Text('アプリ情報', style: theme.textTheme.titleSmall),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('計算エンジン', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  initialization.when(
                    loading: () => const Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 12),
                        Text('初期化中…'),
                      ],
                    ),
                    error: (error, _) => Text(
                      '初期化に失敗しました\n$error',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    data: (info) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InfoRow(label: 'エンジン', value: info.name),
                        _InfoRow(label: 'バージョン', value: info.version),
                        _InfoRow(
                          label: '天体暦ファイル',
                          value: info.ephemerisFiles.join('\n'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // 同梱データの表示義務（CC BY 4.0）を果たす場所。
          // 全文は assets/places/LICENSE.txt と assets/fonts/OFL.txt。
          Card(
            child: ListTile(
              title: const Text('同梱データとライセンス'),
              subtitle: const Text(
                '地点データ: GeoNames（CC BY 4.0、改変あり）\n'
                '記号フォント: Noto Sans Symbols（SIL OFL 1.1）',
              ),
              onTap: () =>
                  showLicensePage(context: context, applicationName: 'ホロスコープ'),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
