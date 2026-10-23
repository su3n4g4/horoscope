/// 端末のダウンロードへ保存する実装（Android）。
///
/// MediaStore 経由で書く。アプリのデータディレクトリと違い、
/// **ファイル管理アプリから見える**。権限の要求は要らない
/// （API 29 以降の Downloads コレクションは自分が追加したものだけ扱える）。
///
/// プラットフォーム側は `android/app/src/main/kotlin/.../MainActivity.kt`。
/// 対応していない環境（API 28 以下・Android 以外）では null を返し、
/// 呼び出し側がアプリ内保存へ切り替える。
///
/// **将来 iOS で動かすときはここを差し替える。** iOS に「ダウンロード」は
/// 無いので、共有シートか Files アプリへ書き出す実装になる。
/// ポート（[PublicExportSaver]）はそのまま使える。
library;

import 'package:flutter/services.dart';

import '../../domain/storage/ai_export_repository.dart';
import '../../domain/storage/public_export_saver.dart';

/// ファイル名に使う接頭辞。アプリ内保存と揃える。
const String downloadsFilePrefix = 'horoscope-';

class DownloadsExportSaver implements PublicExportSaver {
  const DownloadsExportSaver({MethodChannel channel = _defaultChannel})
    : _channel = channel;

  static const MethodChannel _defaultChannel = MethodChannel(
    'horoscope/downloads',
  );

  final MethodChannel _channel;

  @override
  Future<SavedPublicExport?> save({
    required String contents,
    required AiExportFormat format,
    required DateTime at,
  }) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'saveToDownloads',
      <String, Object?>{
        'fileName': fileNameFor(format: format, at: at),
        'mimeType': _mimeTypeOf(format),
        'contents': contents,
      },
    );

    // null は「この環境では共有領域へ保存できない」の意味。
    if (result == null) return null;

    return SavedPublicExport(
      fileName: result['fileName'] as String? ?? '',
      location: result['uri'] as String? ?? '',
      sizeInBytes: result['sizeInBytes'] as int? ?? contents.length,
    );
  }

  /// `horoscope-20261023-124500.json`。
  ///
  /// 保存時刻は **UTC**。端末のタイムゾーンで付けると、設定を変えたときに
  /// 並び順が崩れる（アプリ内保存と同じ規則）。
  static String fileNameFor({
    required AiExportFormat format,
    required DateTime at,
  }) {
    final utc = at.toUtc();
    String two(int value) => value.toString().padLeft(2, '0');

    return '$downloadsFilePrefix'
        '${utc.year}${two(utc.month)}${two(utc.day)}'
        '-${two(utc.hour)}${two(utc.minute)}${two(utc.second)}'
        '.${format.extension}';
  }

  static String _mimeTypeOf(AiExportFormat format) => switch (format) {
    AiExportFormat.json => 'application/json',
    // `text/plain; charset=utf-8` にすると拡張子が付け替えられる端末がある。
    AiExportFormat.text => 'text/plain',
  };
}
