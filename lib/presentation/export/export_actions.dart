/// AI 出力の導線（コピーと保存）。
///
/// **出力の中身は作るが、解釈も要約もしない。** 画面に出すのは
/// 「渡した」「保存した」という事実と大きさだけ（CLAUDE.md）。
///
/// 形式は JSON だけ（`D-28`）。キーと ID は英語（`ChartJsonEncoder`、domain 層）。
/// コピーと保存は**同じ入力**から作る。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/export_providers.dart';
import '../../application/storage_providers.dart';
import '../../domain/storage/ai_export_repository.dart';
import '../chart/ai_export_scope_sheet.dart';

/// 出力の操作。画面の選択肢と 1 対 1 で対応させる。
enum _AiExportAction { copy, save, scope }

/// クリップボードへ入れて、入ったことだけ伝える。
///
/// **中身は出さない。** 貼り先は利用者が選ぶ。
Future<void> copyAiExport(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  // 押された時点で組み立てる。`metadata.generatedAt` が押した時刻になる。
  final contents = ref.read(aiExportJsonBuilderProvider)();
  if (contents == null) return;

  await Clipboard.setData(ClipboardData(text: contents));
  if (!context.mounted) return;

  messenger.showSnackBar(
    SnackBar(
      content: Text('JSON をコピーしました（${contents.length} 文字）'),
      duration: const Duration(seconds: 2),
    ),
  );
}

/// 端末へ保存する。
///
/// **まずダウンロードへ書く。** アプリのデータディレクトリへ書くと
/// ファイル管理アプリから見えず、取り出すのに `adb` が要る。
/// 対応していない環境（API 28 以下・Android 以外）だけアプリ内へ落とす。
///
/// **送信も同期もしない**（CLAUDE.md の前提）。ただしダウンロードは
/// アプリの外なので、**他のアプリからも読める**。出力には氏名・出生日時・
/// 出生地が入る。
///
/// 保存できなかったときは黙らせない。コピーと違って「できたつもり」で
/// 後から読めないのが一番困る。
Future<void> saveAiExport(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final contents = ref.read(aiExportJsonBuilderProvider)();
  if (contents == null) return;

  final at = ref.read(exportClockProvider)();

  try {
    final public = await ref
        .read(publicExportSaverProvider)
        .save(contents: contents, format: AiExportFormat.json, at: at);

    if (public != null) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('ダウンロードに保存しました: ${public.fileName}'),
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    // ここへ来るのは共有領域へ書けない環境。アプリ内へ残す。
    final repository = await ref.read(aiExportRepositoryProvider.future);
    final saved = await repository.save(
      contents: contents,
      format: AiExportFormat.json,
      at: at,
    );
    ref.invalidate(savedAiExportsProvider);
    if (!context.mounted) return;

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'アプリ内に保存しました: ${saved.fileName}\n'
          'この端末ではダウンロードへ保存できません',
        ),
        duration: const Duration(seconds: 5),
      ),
    );
  } on Object catch (error) {
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text('保存できませんでした\n$error'),
        duration: const Duration(seconds: 4),
      ),
    );
  }
}

/// AI 出力の導線のボタン。
///
/// 操作が 2 つ（コピー／保存）あるのでメニューにする。
/// ボタンを並べると操作列が読めなくなる。
class AiExportMenuButton extends ConsumerWidget {
  const AiExportMenuButton({required this.enabled, super.key});

  /// 出力できる状態か。未計算のうちは押せない。
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<_AiExportAction>(
      enabled: enabled,
      tooltip: 'AI へ出力',
      position: PopupMenuPosition.over,
      onSelected: (action) => switch (action) {
        _AiExportAction.copy => copyAiExport(context, ref),
        _AiExportAction.save => saveAiExport(context, ref),
        // 範囲は出力の操作の中で決める（円の「表示」とは別の状態のまま）。
        _AiExportAction.scope => showAiExportScopeSheet(context),
      },
      itemBuilder: (context) => const <PopupMenuEntry<_AiExportAction>>[
        PopupMenuItem<_AiExportAction>(
          value: _AiExportAction.copy,
          child: Text('JSON をコピー'),
        ),
        PopupMenuItem<_AiExportAction>(
          value: _AiExportAction.save,
          child: Text('JSON を端末に保存'),
        ),
        PopupMenuDivider(),
        PopupMenuItem<_AiExportAction>(
          value: _AiExportAction.scope,
          child: Text('出力範囲を選ぶ'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        // 中身の幅だけを取る（操作列が折り返すときに 1 行を占有しない）。
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.ios_share,
              size: 18,
              color: enabled
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).disabledColor,
            ),
            const SizedBox(width: 6),
            Text(
              'AIへ出力',
              style: TextStyle(
                color: enabled
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).disabledColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
