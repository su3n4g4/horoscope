/// 表示設定の永続化の検証。
///
/// 出生情報と違い、**壊れていても落とさず既定値へ落とす**のが要点。
/// 表示設定が読めないことはアプリが使えない理由にならない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/domain/model/asteroid_type.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/display_settings.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';
import 'package:horoscope/infrastructure/storage/file_display_settings_repository.dart';

void main() {
  late Directory directory;
  late FileDisplaySettingsRepository repository;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('horoscope_display_test');
    repository = FileDisplaySettingsRepository(directory: directory);
  });

  tearDown(() {
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  });

  File settingsFile() => File(
    '${directory.path}${Platform.pathSeparator}'
    '${FileDisplaySettingsRepository.fileName}',
  );

  group('往復', () {
    test('既定値を保存して読み戻せる', () async {
      final original = DisplaySettings.defaults();
      await repository.save(original);
      expect(await repository.load(), original);
    });

    test('変更した設定が保たれる', () async {
      final changed = DisplaySettings(
        pointFilter: PointDisplayFilter.all().withAsteroidEnabled(
          AsteroidType.juno,
          false,
        ),
        aspectFilter: AspectFilter.defaults()
            .withCategories(const <AspectCategory>[AspectCategory.major])
            .withTypeEnabled(AspectType.sextile, false)
            .withSensitivePointPairs(true),
      );

      await repository.save(changed);
      final loaded = await repository.load();

      expect(loaded, changed);
      expect(loaded.aspectFilter.includeSensitivePointPairs, isTrue);
      expect(loaded.aspectFilter.allowsType(AspectType.sextile), isFalse);
      expect(
        loaded.pointFilter.enabledAsteroids,
        isNot(contains(AsteroidType.juno)),
      );
    });

    test('空のフィルタも保たれる', () async {
      const empty = DisplaySettings(
        pointFilter: PointDisplayFilter(enabledGroups: <ChartPointGroup>{}),
        aspectFilter: AspectFilter(enabledCategories: <AspectCategory>[]),
      );

      await repository.save(empty);
      final loaded = await repository.load();

      expect(loaded.pointFilter.enabledGroups, isEmpty);
      expect(loaded.aspectFilter.enabledCategories, isEmpty);
    });
  });

  group('未保存・壊れたファイル', () {
    test('ファイルが無ければ既定値', () async {
      expect(await repository.load(), DisplaySettings.defaults());
    });

    test('JSON として壊れていても既定値（例外にしない）', () async {
      await settingsFile().writeAsString('{ broken');
      expect(await repository.load(), DisplaySettings.defaults());
    });

    test('未知の版なら既定値', () async {
      await settingsFile().writeAsString(
        jsonEncode(<String, Object?>{
          'schemaVersion': 999,
          'enabledPointGroups': <String>['majorPlanets'],
        }),
      );
      expect(await repository.load(), DisplaySettings.defaults());
    });

    test('知らない内部 ID は黙って捨てる', () async {
      // 将来 ID が増えた版で保存したファイルを古い版が読んでも、
      // 読める範囲で動く。
      await settingsFile().writeAsString(
        jsonEncode(<String, Object?>{
          'schemaVersion': displaySettingsSchemaVersion,
          'enabledPointGroups': <String>['majorPlanets', 'unknownGroup'],
          'enabledAsteroids': <String>['ceres', 'psyche'],
          'enabledAspectCategories': <String>['major', 'harmonic11'],
          'disabledAspectTypes': <String>['undecile'],
          'includeSensitivePointPairs': false,
        }),
      );

      final loaded = await repository.load();
      expect(loaded.pointFilter.enabledGroups, {ChartPointGroup.majorPlanets});
      expect(loaded.pointFilter.enabledAsteroids, {AsteroidType.ceres});
      expect(loaded.aspectFilter.enabledCategories, <AspectCategory>[
        AspectCategory.major,
      ]);
      expect(loaded.aspectFilter.disabledTypes, isEmpty);
    });

    test('項目が欠けていても落ちない', () async {
      await settingsFile().writeAsString(
        jsonEncode(<String, Object?>{
          'schemaVersion': displaySettingsSchemaVersion,
        }),
      );

      final loaded = await repository.load();
      expect(loaded.pointFilter.enabledGroups, isEmpty);
      expect(loaded.aspectFilter.includeSensitivePointPairs, isFalse);
    });
  });

  group('保存形式', () {
    test('JSON キーが英語で、値も内部 ID', () async {
      await repository.save(DisplaySettings.defaults());
      final decoded =
          jsonDecode(await settingsFile().readAsString())
              as Map<String, Object?>;

      for (final key in decoded.keys) {
        expect(RegExp(r'^[a-zA-Z]+$').hasMatch(key), isTrue, reason: key);
      }
      for (final value in decoded.values) {
        if (value is! List) continue;
        for (final entry in value) {
          expect(
            RegExp(r'^[a-zA-Z0-9]+$').hasMatch(entry! as String),
            isTrue,
            reason: '$entry',
          );
        }
      }
    });

    test('形式の版が記録される', () async {
      await repository.save(DisplaySettings.defaults());
      final decoded =
          jsonDecode(await settingsFile().readAsString())
              as Map<String, Object?>;
      expect(decoded['schemaVersion'], displaySettingsSchemaVersion);
    });

    test('一時ファイルが残らない', () async {
      await repository.save(DisplaySettings.defaults());
      final leftovers = directory
          .listSync()
          .where((entity) => entity.path.endsWith('.tmp'))
          .toList();
      expect(leftovers, isEmpty);
    });

    test('上書き保存できる', () async {
      await repository.save(DisplaySettings.defaults());
      final changed = DisplaySettings.defaults().copyWith(
        pointFilter: PointDisplayFilter.all(),
      );
      await repository.save(changed);

      expect(await repository.load(), changed);
    });
  });

  group('既定値（D-09 / D-10）', () {
    test('既定では主要天体とノードだけ', () {
      final defaults = DisplaySettings.defaults();
      expect(defaults.pointFilter.enabledGroups, {
        ChartPointGroup.majorPlanets,
        ChartPointGroup.nodes,
      });
      expect(defaults.pointFilter.enabledAsteroids, isEmpty);
    });

    test('既定では感受点どうしを表示しない', () {
      expect(
        DisplaySettings.defaults().aspectFilter.includeSensitivePointPairs,
        isFalse,
      );
    });
  });
}
