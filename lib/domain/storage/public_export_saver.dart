/// AI 出力を**端末の共有領域**へ保存するポート。
///
/// アプリのデータディレクトリ（[AiExportRepository]）はファイル管理アプリから
/// 見えない。利用者が自分で開ける場所へ置くための別の口。
///
/// **端末内にのみ保存する**（CLAUDE.md の前提）。外へ送らない。
/// ただしアプリの外へ出るので、**他のアプリからも読める**ことになる。
/// 出力には氏名・出生日時・出生地が入るので、置き場所の意味が変わる。
///
/// 置き場所は OS ごとに違う（Android はダウンロード）。対応していない
/// 環境では [save] が null を返し、呼び出し側がアプリ内保存へ切り替える。
library;

import 'ai_export_repository.dart';

/// 共有領域へ保存した 1 件。
class SavedPublicExport {
  const SavedPublicExport({
    required this.fileName,
    required this.location,
    required this.sizeInBytes,
  });

  /// 実際に付いた名前。**要求した名前と違うことがある**
  /// （同名があると OS が `(1)` などを足す）。
  final String fileName;

  /// 保存先を指す文字列（Android では `content://` の URI）。
  ///
  /// 画面に出すためのもので、パスとして開き直す前提にしない。
  final String location;

  final int sizeInBytes;
}

abstract interface class PublicExportSaver {
  /// [contents] を共有領域へ保存する。
  ///
  /// 対応していない環境では **null**（例外にしない）。
  /// 保存を試みて失敗した場合は例外。
  ///
  /// [at] は保存時刻。ファイル名に使うので呼び出し側が渡す。
  Future<SavedPublicExport?> save({
    required String contents,
    required AiExportFormat format,
    required DateTime at,
  });
}
