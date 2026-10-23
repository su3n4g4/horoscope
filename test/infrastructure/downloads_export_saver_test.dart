/// ダウンロードへの保存の検証。
///
/// **プラットフォーム側（Kotlin）はここでは動かない。** ホスト側テストで
/// 見られるのは「チャネルへ何を渡すか」と「戻り値をどう読むか」まで。
/// MediaStore へ実際に書けるかは実機で確かめる。
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/storage/ai_export_repository.dart';
import 'package:horoscope/infrastructure/storage/downloads_export_saver.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('horoscope/downloads');
  final calls = <MethodCall>[];
  Object? reply;

  setUp(() {
    calls.clear();
    reply = <String, Object?>{
      'uri': 'content://media/external/downloads/42',
      'fileName': 'horoscope-20261023-124500.json',
      'sizeInBytes': 12,
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return reply;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  const saver = DownloadsExportSaver();

  group('チャネルへ渡すもの', () {
    test('ファイル名・MIME・中身を渡す', () async {
      await saver.save(
        contents: '{"charts":[]}',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 23, 12, 45),
      );

      expect(calls, hasLength(1));
      expect(calls.single.method, 'saveToDownloads');
      final arguments = calls.single.arguments as Map<Object?, Object?>;
      expect(arguments['fileName'], 'horoscope-20261023-124500.json');
      expect(arguments['mimeType'], 'application/json');
      expect(arguments['contents'], '{"charts":[]}');
    });

    test('テキストは text/plain で渡す', () async {
      await saver.save(
        contents: '【出生情報】',
        format: AiExportFormat.text,
        at: DateTime.utc(2026, 10, 23, 1, 2, 3),
      );

      final arguments = calls.single.arguments as Map<Object?, Object?>;
      expect(arguments['fileName'], 'horoscope-20261023-010203.txt');
      expect(arguments['mimeType'], 'text/plain');
    });

    test('ファイル名の時刻は UTC', () {
      // 端末のタイムゾーンで付けると設定を変えたときに並び順が崩れる。
      expect(
        DownloadsExportSaver.fileNameFor(
          format: AiExportFormat.json,
          at: DateTime.utc(2026, 1, 2, 3, 4, 5),
        ),
        'horoscope-20260102-030405.json',
      );
    });
  });

  group('戻り値の読み方', () {
    test('OS が付け替えた名前をそのまま返す', () async {
      // 同名があると MediaStore が `(1)` を足す。要求した名前ではなく
      // 実際に付いた名前を画面に出す必要がある。
      reply = <String, Object?>{
        'uri': 'content://media/external/downloads/43',
        'fileName': 'horoscope-20261023-124500 (1).json',
        'sizeInBytes': 12,
      };

      final saved = await saver.save(
        contents: '{}',
        format: AiExportFormat.json,
        at: DateTime.utc(2026, 10, 23, 12, 45),
      );

      expect(saved, isNotNull);
      expect(saved!.fileName, 'horoscope-20261023-124500 (1).json');
      expect(saved.location, 'content://media/external/downloads/43');
    });

    test('対応していない環境では null（例外にしない）', () async {
      // API 28 以下。呼び出し側がアプリ内保存へ切り替える。
      reply = null;

      expect(
        await saver.save(
          contents: '{}',
          format: AiExportFormat.json,
          at: DateTime.utc(2026, 10, 23),
        ),
        isNull,
      );
    });

    test('プラットフォーム側の失敗は例外として伝わる', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'save_failed', message: '書けません');
          });

      expect(
        () => saver.save(
          contents: '{}',
          format: AiExportFormat.json,
          at: DateTime.utc(2026, 10, 23),
        ),
        throwsA(isA<PlatformException>()),
      );
    });
  });
}
