/// Phase 0 時点のプレースホルダ画面。
///
/// 各 Phase で中身を実装していく。設定画面だけは
/// 「実機で計算エンジンが生きているか」を目視確認できる診断カードを持つ。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/ephemeris_providers.dart';
import '../settings/birth_data_form.dart';

class ListPage extends StatelessWidget {
  const ListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _PlaceholderScaffold(
      title: '一覧',
      message: '天体／ハウス／アスペクトの一覧は Phase 7 で実装します。',
    );
  }
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initialization = ref.watch(ephemerisInitializationProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '計算エンジン',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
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
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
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
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '出生情報',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  const BirthDataForm(),
                ],
              ),
            ),
          ),
          const Card(
            child: ListTile(
              title: Text('占星術設定'),
              subtitle: Text('ハウス方式・Node・Lilith などの切替は後続で実装します'),
              enabled: false,
            ),
          ),
          const Card(
            child: ListTile(
              title: Text('表示設定'),
              subtitle: Text('チャート画面の「表示」から変更できます'),
              enabled: false,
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
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'ホロスコープ',
              ),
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
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _PlaceholderScaffold extends StatelessWidget {
  const _PlaceholderScaffold({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(message, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
