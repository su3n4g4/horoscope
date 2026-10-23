/// AI 出力を端末内へ保存するポート。
///
/// **端末内にのみ保存する**（CLAUDE.md の前提）。送信も同期もしない。
/// 保存するのは出力した文字列そのもので、解釈や要約は付けない。
///
/// クリップボードへのコピーとは別の導線。コピーは「いま貼る」ため、
/// 保存は「後から読み直す」ため。
library;

/// 保存する出力の形式。拡張子とまとめて持つ。
enum AiExportFormat {
  json('json'),
  text('txt');

  const AiExportFormat(this.extension);

  /// ファイル名に使う拡張子。
  final String extension;
}

/// 保存した 1 件。
class SavedAiExport {
  const SavedAiExport({
    required this.path,
    required this.fileName,
    required this.format,
    required this.savedAt,
    required this.sizeInBytes,
  });

  final String path;
  final String fileName;
  final AiExportFormat format;

  /// ファイル名に埋め込んだ保存時刻（UTC）。
  final DateTime savedAt;
  final int sizeInBytes;
}

abstract interface class AiExportRepository {
  /// [contents] を保存して、保存結果を返す。
  ///
  /// [at] は保存時刻。ファイル名に使うので、呼び出し側が渡す
  /// （`DateTime.now()` を実装の中で呼ばない。テストで固定できなくなる）。
  Future<SavedAiExport> save({
    required String contents,
    required AiExportFormat format,
    required DateTime at,
  });

  /// 保存済みの出力を新しい順に返す。
  Future<List<SavedAiExport>> list();

  /// 保存済みの出力を読む。
  Future<String> read(SavedAiExport export);

  /// 保存済みの出力を 1 件消す。
  Future<void> delete(SavedAiExport export);
}
