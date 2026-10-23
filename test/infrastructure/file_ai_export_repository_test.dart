/// AI 出力のローカル保存の検証。
///
/// **端末内にのみ保存する**（CLAUDE.md の前提）。送信も同期もしないので、
/// ここで見るのは「書けたか」「読み直せたか」「一覧に出るか」だけ。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/storage/ai_export_repository.dart';
import 'package:horoscope/domain/storage/birth_data_repository.dart';
import 'package:horoscope/infrastructure/storage/file_ai_export_repository.dart';

void main() {
  late Directory directory;
  late FileAiExportRepository repository;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('ai_export_test');
    repository = FileAiExportRepository(directory: directory);
  });

  tearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  group('保存', () {
    test('保存すると読み直せる', () async {
      final saved = await repository.save(
        contents: '{"charts":[]}',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 23, 12, 45),
      );

      expect(saved.fileName, 'horoscope-20261023-124500.json');
      expect(saved.format, AiExportFormat.json);
      expect(saved.sizeInBytes, greaterThan(0));
      expect(await repository.read(saved), '{"charts":[]}');
    });

    test('ファイル名の時刻は UTC', () async {
      // 端末のタイムゾーンで付けると、設定を変えたときに並び順が崩れる。
      final saved = await repository.save(
        contents: 'x',
        format: AiExportFormat.text,
        at: DateTime.utc(2026, 1, 2, 3, 4, 5),
      );

      expect(saved.fileName, 'horoscope-20260102-030405.txt');
      expect(saved.savedAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
    });

    test('形式ごとに拡張子が変わる', () async {
      final json = await repository.save(
        contents: '{}',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 23, 1),
      );
      final text = await repository.save(
        contents: '【出生情報】',
        format: AiExportFormat.text,
        at: DateTime.utc(2026, 10, 23, 2),
      );

      expect(json.fileName, endsWith('.json'));
      expect(text.fileName, endsWith('.txt'));
    });

    test('日本語がそのまま読み直せる', () async {
      const contents = '【天体】\n太陽　水瓶座 15°24\'05"　第5ハウス　順行';
      final saved = await repository.save(
        contents: contents,
        format: AiExportFormat.text,
        at: DateTime.utc(2026, 10, 23, 3),
      );

      expect(await repository.read(saved), contents);
    });

    test('ディレクトリが無ければ作る', () async {
      final folder = Directory(
        '${directory.path}${Platform.pathSeparator}'
        '${FileAiExportRepository.folderName}',
      );
      expect(folder.existsSync(), isFalse);

      await repository.save(
        contents: 'x',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 23),
      );

      expect(folder.existsSync(), isTrue);
    });
  });

  group('一覧', () {
    test('保存が無ければ空', () async {
      expect(await repository.list(), isEmpty);
    });

    test('新しい順に並ぶ', () async {
      await repository.save(
        contents: 'a',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 21, 10),
      );
      await repository.save(
        contents: 'b',
        format: AiExportFormat.text,
        at: DateTime.utc(2026, 10, 23, 10),
      );
      await repository.save(
        contents: 'c',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 22, 10),
      );

      final listed = await repository.list();
      expect(
        listed.map((saved) => saved.savedAt.day).toList(),
        <int>[23, 22, 21],
      );
    });

    test('自分が付けた名前以外は一覧に出さない', () async {
      final folder = Directory(
        '${directory.path}${Platform.pathSeparator}'
        '${FileAiExportRepository.folderName}',
      )..createSync(recursive: true);
      File(
        '${folder.path}${Platform.pathSeparator}memo.txt',
      ).writeAsStringSync('利用者が置いたファイル');
      File(
        '${folder.path}${Platform.pathSeparator}horoscope-bogus.json',
      ).writeAsStringSync('{}');

      await repository.save(
        contents: '{}',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 23),
      );

      final listed = await repository.list();
      expect(listed, hasLength(1));
      expect(listed.single.fileName, 'horoscope-20261023-000000.json');
    });
  });

  group('削除と欠落', () {
    test('消すと一覧から外れる', () async {
      final saved = await repository.save(
        contents: '{}',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 23),
      );
      expect(await repository.list(), hasLength(1));

      await repository.delete(saved);
      expect(await repository.list(), isEmpty);
      // 無いものを消しても落ちない。
      await repository.delete(saved);
    });

    test('無いファイルを読むと例外', () async {
      // 黙って空文字を返さない。
      final missing = SavedAiExport(
        path: 'nowhere/horoscope-20261023-000000.json',
        fileName: 'horoscope-20261023-000000.json',
        format: AiExportFormat.json,
        savedAt: DateTime.utc(2026, 10, 23),
        sizeInBytes: 0,
      );
      expect(
        () => repository.read(missing),
        throwsA(isA<StorageException>()),
      );
    });
  });
}
