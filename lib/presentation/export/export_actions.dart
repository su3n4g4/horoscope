/// AI 出力の導線（コピーと保存）。
///
/// **出力の中身は作るが、解釈も要約もしない。** 画面に出すのは
/// 「渡した」「保存した」という事実と大きさだけ（CLAUDE.md）。
///
/// 2 つの形式を出す。
///
/// - **JSON** — 再利用できる。キーと ID は英語（`ChartJsonEncoder`、domain 層）
/// - **日本語テキスト** — 人が読める。そのまま AI へ貼れる
///   （`buildAiExportText`、presentation 層）
///
/// どちらも**同じ入力**から作る。片方だけ別の状態を見ると、
/// コピーした内容と保存した内容が食い違う。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/ephemeris_providers.dart';
import '../../application/export_providers.dart';
import '../../application/storage_providers.dart';
import '../../domain/storage/ai_export_repository.dart';
import 'chart_text_builder.dart';

/// 出力の形式。画面の選択肢と 1 対 1 で対応させる。
enum AiExportKind {
  json('JSON'),
  text('日本語テキスト');

  const AiExportKind(this.label);

  /// 画面に出す名前。
  final String label;

  /// 「…をコピー」のように助詞を続けるときの表記。
  ///
  /// **和文の中の欧文は前後を空ける**（「JSON をコピー」）。
  /// 和文だけのときは空けない（「日本語テキストをコピー」）。
  String get labelWithParticle =>
      this == AiExportKind.json ? '$label を' : '$labelを';

  AiExportFormat get format => switch (this) {
    AiExportKind.json => AiExportFormat.json,
    AiExportKind.text => AiExportFormat.text,
  };
}

/// [kind] の出力を組み立てる。出力できないなら null。
///
/// **押された時点で組み立てる。** `metadata.generatedAt` が
/// 実際に押した時刻になり、ボタンの有効・無効のために
/// 27 万文字を作らずに済む。
String? buildAiExport(WidgetRef ref, AiExportKind kind) {
  final charts = ref.read(exportedChartsProvider);
  if (charts.isEmpty) return null;

  return switch (kind) {
    AiExportKind.json => ref.read(aiExportJsonBuilderProvider)(),
    AiExportKind.text => buildAiExportText(
      charts: charts,
      crossChartAspects: ref.read(exportedCrossChartAspectsProvider),
      settings: ref.read(calculationSettingsProvider),
      scope: ref.read(aiExportScopeProvider),
      engineInfo: ref.read(ephemerisGatewayProvider).engineInfo,
      generatedAt: ref.read(exportClockProvider)(),
    ),
  };
}

/// クリップボードへ入れて、入ったことだけ伝える。
///
/// **中身は出さない。** 貼り先は利用者が選ぶ。
Future<void> copyAiExport(
  BuildContext context,
  WidgetRef ref,
  AiExportKind kind,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final contents = buildAiExport(ref, kind);
  if (contents == null) return;

  await Clipboard.setData(ClipboardData(text: contents));
  if (!context.mounted) return;

  messenger.showSnackBar(
    SnackBar(
      content: Text('${kind.labelWithParticle}コピーしました（${contents.length} 文字）'),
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
Future<void> saveAiExport(
  BuildContext context,
  WidgetRef ref,
  AiExportKind kind,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final contents = buildAiExport(ref, kind);
  if (contents == null) return;

  final at = ref.read(exportClockProvider)();

  try {
    final public = await ref
        .read(publicExportSaverProvider)
        .save(contents: contents, format: kind.format, at: at);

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
      format: kind.format,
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
/// **形式が 2 つ・操作が 2 つ（コピー／保存）になったのでメニューにする。**
/// 1 タップで出せたほうが速いが、4 つの行き先をボタン 4 つに並べると
/// 操作列が読めなくなる。
class AiExportMenuButton extends ConsumerWidget {
  const AiExportMenuButton({required this.enabled, super.key});

  /// 出力できる状態か。未計算のうちは押せない。
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<(AiExportKind, bool)>(
      enabled: enabled,
      tooltip: 'AI へ出力',
      position: PopupMenuPosition.over,
      onSelected: (selected) {
        final (kind, save) = selected;
        if (save) {
          saveAiExport(context, ref, kind);
        } else {
          copyAiExport(context, ref, kind);
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<(AiExportKind, bool)>>[
        for (final kind in AiExportKind.values)
          PopupMenuItem<(AiExportKind, bool)>(
            value: (kind, false),
            child: Text('${kind.labelWithParticle}コピー'),
          ),
        const PopupMenuDivider(),
        for (final kind in AiExportKind.values)
          PopupMenuItem<(AiExportKind, bool)>(
            value: (kind, true),
            child: Text('${kind.labelWithParticle}端末に保存'),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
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
