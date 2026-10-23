/// AI 出力をローカルのファイルへ保存する実装。
///
/// 保存先のディレクトリは外から渡す（他の repository と同じ）。
/// その下に `ai_exports/` を作り、保存時刻をファイル名にする。
///
/// ```
/// <渡されたディレクトリ>/ai_exports/horoscope-20261023-124500.json
/// ```
///
/// **保存時刻は UTC でファイル名にする。** 端末のタイムゾーンで付けると、
/// 端末設定を変えたときに並び順が崩れる。
library;

import 'dart:io';

import '../../domain/storage/ai_export_repository.dart';
import '../../domain/storage/birth_data_repository.dart';

class FileAiExportRepository implements AiExportRepository {
  FileAiExportRepository({required Directory directory})
    : _directory = directory;

  final Directory _directory;

  /// 出力を入れるサブディレクトリ名。
  static const String folderName = 'ai_exports';

  /// ファイル名の接頭辞。
  static const String filePrefix = 'horoscope-';

  Directory get _folder =>
      Directory('${_directory.path}${Platform.pathSeparator}$folderName');

  @override
  Future<SavedAiExport> save({
    required String contents,
    required AiExportFormat format,
    required DateTime at,
  }) async {
    final utc = at.toUtc();
    final folder = _folder;
    await folder.create(recursive: true);

    final fileName = '$filePrefix${_stamp(utc)}.${format.extension}';
    final file = File('${folder.path}${Platform.pathSeparator}$fileName');

    try {
      await file.writeAsString(contents, flush: true);
    } on FileSystemException catch (error) {
      // 保存できなかったことは黙らせない。コピーと違って
      // 「できたつもり」で後から読めないのが一番困る。
      throw StorageException('AI 出力を保存できませんでした: ${file.path}', cause: error);
    }

    return SavedAiExport(
      path: file.path,
      fileName: fileName,
      format: format,
      savedAt: utc,
      sizeInBytes: await file.length(),
    );
  }

  @override
  Future<List<SavedAiExport>> list() async {
    final folder = _folder;
    if (!folder.existsSync()) return const <SavedAiExport>[];

    final saved = <SavedAiExport>[];
    for (final entity in folder.listSync()) {
      if (entity is! File) continue;
      final fileName = entity.uri.pathSegments.last;
      final parsed = _parse(fileName);
      if (parsed == null) continue;

      saved.add(
        SavedAiExport(
          path: entity.path,
          fileName: fileName,
          format: parsed.$2,
          savedAt: parsed.$1,
          sizeInBytes: entity.lengthSync(),
        ),
      );
    }

    // 新しい順。読み直すのは直近のものが多い。
    saved.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return saved;
  }

  @override
  Future<String> read(SavedAiExport export) async {
    final file = File(export.path);
    if (!file.existsSync()) {
      throw StorageException('保存済みの出力が見つかりません: ${export.path}');
    }
    return file.readAsString();
  }

  @override
  Future<void> delete(SavedAiExport export) async {
    final file = File(export.path);
    if (file.existsSync()) await file.delete();
  }

  /// `20261023-124500`（UTC）。
  static String _stamp(DateTime utc) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${utc.year}${two(utc.month)}${two(utc.day)}'
        '-${two(utc.hour)}${two(utc.minute)}${two(utc.second)}';
  }

  /// ファイル名から保存時刻と形式を読む。読めなければ null。
  ///
  /// 自分が付けた名前以外（利用者が置いたファイル等）は一覧に出さない。
  static (DateTime, AiExportFormat)? _parse(String fileName) {
    if (!fileName.startsWith(filePrefix)) return null;

    final dot = fileName.lastIndexOf('.');
    if (dot < 0) return null;

    final extension = fileName.substring(dot + 1);
    final format = AiExportFormat.values
        .where((candidate) => candidate.extension == extension)
        .firstOrNull;
    if (format == null) return null;

    final stamp = fileName.substring(filePrefix.length, dot);
    if (stamp.length != 15 || stamp[8] != '-') return null;

    final year = int.tryParse(stamp.substring(0, 4));
    final month = int.tryParse(stamp.substring(4, 6));
    final day = int.tryParse(stamp.substring(6, 8));
    final hour = int.tryParse(stamp.substring(9, 11));
    final minute = int.tryParse(stamp.substring(11, 13));
    final second = int.tryParse(stamp.substring(13, 15));
    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null ||
        second == null) {
      return null;
    }

    return (DateTime.utc(year, month, day, hour, minute, second), format);
  }
}
