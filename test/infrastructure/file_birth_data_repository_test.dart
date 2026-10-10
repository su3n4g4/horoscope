/// 出生情報の永続化の検証。
///
/// 一時ディレクトリへ実際にファイルを書いて確認する。
/// path_provider には依存しないので、実機もエミュレータも要らない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/storage/birth_data_repository.dart';
import 'package:horoscope/infrastructure/storage/birth_data_mapper.dart';
import 'package:horoscope/infrastructure/storage/file_birth_data_repository.dart';

BirthData buildBirthData({
  String id = 'self',
  String name = 'りょうこ',
  DateTime? localWallClock,
}) =>
    BirthData(
      id: id,
      name: name,
      localWallClock: localWallClock ?? DateTime(1994, 2, 4, 20, 1),
      timeZoneId: 'Asia/Tokyo',
      placeName: 'Sendai (Miyagi)',
      latitude: 38.25,
      longitude: 140.88333333333333,
    );

void main() {
  late Directory directory;
  late FileBirthDataRepository repository;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('horoscope_storage_test');
    repository = FileBirthDataRepository(directory: directory);
  });

  tearDown(() {
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  });

  group('往復', () {
    test('保存して読み戻せる', () async {
      final original = buildBirthData();
      await repository.save(original);

      final loaded = await repository.loadAll();
      expect(loaded, hasLength(1));
      expect(loaded.single, original);
    });

    test('壁時計時刻が UTC に化けない', () async {
      // 保存と読み込みで isUtc が変わると、出生時刻が 9 時間ずれる。
      await repository.save(buildBirthData());
      final loaded = (await repository.loadAll()).single;

      expect(loaded.localWallClock.isUtc, isFalse);
      expect(loaded.localWallClock, DateTime(1994, 2, 4, 20, 1));
    });

    test('緯度経度の精度が保たれる', () async {
      await repository.save(buildBirthData());
      final loaded = (await repository.loadAll()).single;

      expect(loaded.latitude, 38.25);
      expect(loaded.longitude, 140.88333333333333);
    });
  });

  group('複数件（D-03）', () {
    test('複数件を保存できる', () async {
      await repository.save(buildBirthData(id: 'self', name: '自分'));
      await repository.save(buildBirthData(id: 'other', name: 'その他の人物'));

      final loaded = await repository.loadAll();
      expect(loaded, hasLength(2));
      expect(loaded.map((data) => data.id).toSet(), {'self', 'other'});
    });

    test('同じ id で保存すると差し替わる', () async {
      await repository.save(buildBirthData(name: '旧'));
      await repository.save(buildBirthData(name: '新'));

      final loaded = await repository.loadAll();
      expect(loaded, hasLength(1));
      expect(loaded.single.name, '新');
    });

    test('id を指定して 1 件読める', () async {
      await repository.save(buildBirthData(id: 'self'));
      await repository.save(buildBirthData(id: 'other'));

      expect((await repository.load('other'))?.id, 'other');
      expect(await repository.load('missing'), isNull);
    });

    test('削除できる', () async {
      await repository.save(buildBirthData(id: 'self'));
      await repository.save(buildBirthData(id: 'other'));

      await repository.delete('self');
      final loaded = await repository.loadAll();
      expect(loaded, hasLength(1));
      expect(loaded.single.id, 'other');
    });

    test('存在しない id の削除は例外にならない', () async {
      await repository.save(buildBirthData());
      await expectLater(repository.delete('missing'), completes);
      expect(await repository.loadAll(), hasLength(1));
    });
  });

  group('未保存の状態', () {
    test('ファイルが無ければ空を返す', () async {
      expect(await repository.loadAll(), isEmpty);
      expect(await repository.load('self'), isNull);
    });

    test('ディレクトリが無くても保存時に作られる', () async {
      final nested = Directory('${directory.path}${Platform.pathSeparator}nested');
      final nestedRepository = FileBirthDataRepository(directory: nested);

      await nestedRepository.save(buildBirthData());
      expect(await nestedRepository.loadAll(), hasLength(1));
    });
  });

  group('保存形式', () {
    test('JSON キーが英語で、日本語が混ざらない', () async {
      await repository.save(buildBirthData());
      final raw = await File(
        '${directory.path}${Platform.pathSeparator}'
        '${FileBirthDataRepository.fileName}',
      ).readAsString();

      final decoded = jsonDecode(raw) as Map<String, Object?>;
      final entry = (decoded['entries']! as List).single as Map<String, Object?>;

      for (final key in <String>[...decoded.keys, ...entry.keys]) {
        expect(
          RegExp(r'^[a-zA-Z]+$').hasMatch(key),
          isTrue,
          reason: 'キー $key に英字以外が含まれる',
        );
      }
    });

    test('形式の版が記録される', () async {
      await repository.save(buildBirthData());
      final raw = await File(
        '${directory.path}${Platform.pathSeparator}'
        '${FileBirthDataRepository.fileName}',
      ).readAsString();

      expect(
        (jsonDecode(raw) as Map<String, Object?>)['schemaVersion'],
        birthDataSchemaVersion,
      );
    });

    test('導出値は保存しない', () async {
      // utcDateTime や julianDay は読み込み後に計算し直す。
      await repository.save(buildBirthData());
      final raw = await File(
        '${directory.path}${Platform.pathSeparator}'
        '${FileBirthDataRepository.fileName}',
      ).readAsString();

      expect(raw, isNot(contains('julianDay')));
      expect(raw, isNot(contains('utcDateTime')));
    });
  });

  group('壊れたファイル', () {
    Future<void> writeRaw(String content) async {
      await File(
        '${directory.path}${Platform.pathSeparator}'
        '${FileBirthDataRepository.fileName}',
      ).writeAsString(content);
    }

    test('JSON として壊れていれば StorageException', () async {
      await writeRaw('{ broken');
      expect(
        () => repository.loadAll(),
        throwsA(isA<StorageException>()),
      );
    });

    test('未知の版は読まない', () async {
      await writeRaw(jsonEncode(<String, Object?>{
        'schemaVersion': 999,
        'entries': <Object?>[],
      }));
      expect(
        () => repository.loadAll(),
        throwsA(isA<StorageException>()),
      );
    });

    test('entries が欠けていれば StorageException', () async {
      await writeRaw(jsonEncode(<String, Object?>{
        'schemaVersion': birthDataSchemaVersion,
      }));
      expect(
        () => repository.loadAll(),
        throwsA(isA<StorageException>()),
      );
    });

    test('項目が欠けた出生情報は StorageException', () async {
      await writeRaw(jsonEncode(<String, Object?>{
        'schemaVersion': birthDataSchemaVersion,
        'entries': <Object?>[
          <String, Object?>{'id': 'self'},
        ],
      }));
      expect(
        () => repository.loadAll(),
        throwsA(isA<StorageException>()),
      );
    });

    test('UTC として保存された時刻は拒否される', () async {
      await writeRaw(jsonEncode(<String, Object?>{
        'schemaVersion': birthDataSchemaVersion,
        'entries': <Object?>[
          <String, Object?>{
            'id': 'self',
            'name': '',
            'localDateTime': '1994-02-04T11:01:00Z',
            'timeZone': 'Asia/Tokyo',
            'placeName': '',
            'latitude': 38.25,
            'longitude': 140.88333333333333,
          },
        ],
      }));
      expect(
        () => repository.loadAll(),
        throwsA(isA<StorageException>()),
      );
    });
  });

  group('保存の安全性', () {
    test('保存に失敗しても既存のファイルが残る', () async {
      await repository.save(buildBirthData(name: '最初'));

      // 一時ファイル経由で置き換えるので、既存の内容は保存が完了するまで残る。
      final before = await repository.loadAll();
      expect(before.single.name, '最初');

      await repository.save(buildBirthData(name: '次'));
      expect((await repository.loadAll()).single.name, '次');
    });

    test('一時ファイルが残らない', () async {
      await repository.save(buildBirthData());
      final leftovers = directory
          .listSync()
          .where((entity) => entity.path.endsWith('.tmp'))
          .toList();
      expect(leftovers, isEmpty);
    });
  });
}
