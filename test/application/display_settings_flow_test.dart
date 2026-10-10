/// 表示設定の既定値・即時反映・自動保存の検証。
///
/// 「毎回保存ボタンを押させない」要件なので、変更のたびに書き込む。
/// **保存できなくても操作は続けられる**ことも固定する。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/storage_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/display_settings.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';
import 'package:horoscope/domain/storage/birth_data_repository.dart';
import 'package:horoscope/domain/storage/display_settings_repository.dart';

/// 保存内容を覚えておくだけの置き換え。
class RecordingDisplaySettingsRepository implements DisplaySettingsRepository {
  RecordingDisplaySettingsRepository({this.initial, this.failOnSave = false});

  final DisplaySettings? initial;
  final bool failOnSave;

  final List<DisplaySettings> saved = <DisplaySettings>[];

  @override
  Future<DisplaySettings> load() async => initial ?? DisplaySettings.defaults();

  @override
  Future<void> save(DisplaySettings settings) async {
    if (failOnSave) throw StorageException('保存できない');
    saved.add(settings);
  }
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  group('既定値（D-09 / D-10）', () {
    test('アスペクト線はメジャーのみから始まる', () {
      final defaults = DisplaySettings.defaults();
      expect(
        defaults.aspectFilter.enabledCategories,
        <AspectCategory>[AspectCategory.major],
      );
      expect(defaults.aspectFilter.allowsCategory(AspectCategory.harmonic7),
          isFalse);
    });

    test('円に出すのは主要天体とノードだけ', () {
      expect(
        DisplaySettings.defaults().pointFilter.enabledGroups,
        <ChartPointGroup>{
          ChartPointGroup.majorPlanets,
          ChartPointGroup.nodes,
        },
      );
    });

    test('provider の初期値が既定値と一致する', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(pointDisplayFilterProvider),
        DisplaySettings.defaults().pointFilter,
      );
      expect(
        container.read(aspectFilterProvider),
        DisplaySettings.defaults().aspectFilter,
      );
    });

    test('素の AspectFilter は全カテゴリ有効のまま', () {
      // 一覧や AI 出力の基準になる「絞り込んでいない状態」。
      // 円の既定（メジャーのみ）とは別物。
      for (final category in AspectCategory.values) {
        expect(AspectFilter.defaults().allowsCategory(category), isTrue);
      }
    });
  });

  group('自動保存', () {
    late RecordingDisplaySettingsRepository repository;
    late ProviderContainer container;

    setUp(() {
      repository = RecordingDisplaySettingsRepository();
      container = ProviderContainer(
        overrides: <Override>[
          displaySettingsRepositoryProvider.overrideWith(
            (ref) async => repository,
          ),
        ],
      );
      container.read(persistDisplaySettingsProvider);
    });

    tearDown(() => container.dispose());

    test('感受点フィルタの変更が保存される', () async {
      container.read(pointDisplayFilterProvider.notifier).state =
          PointDisplayFilter.all();
      await Future<void>.delayed(Duration.zero);

      expect(repository.saved, hasLength(1));
      expect(
        repository.saved.single.pointFilter,
        PointDisplayFilter.all(),
      );
    });

    test('アスペクトフィルタの変更が保存される', () async {
      container.read(aspectFilterProvider.notifier).state =
          AspectFilter.defaults().withSensitivePointPairs(true);
      await Future<void>.delayed(Duration.zero);

      expect(repository.saved, hasLength(1));
      expect(
        repository.saved.single.aspectFilter.includeSensitivePointPairs,
        isTrue,
      );
    });

    test('両方の現在値がまとめて保存される', () async {
      container.read(pointDisplayFilterProvider.notifier).state =
          PointDisplayFilter.all();
      await Future<void>.delayed(Duration.zero);

      container.read(aspectFilterProvider.notifier).state =
          AspectFilter.defaults().withSensitivePointPairs(true);
      await Future<void>.delayed(Duration.zero);

      final last = repository.saved.last;
      expect(last.pointFilter, PointDisplayFilter.all());
      expect(last.aspectFilter.includeSensitivePointPairs, isTrue);
    });

    test('変更していなければ保存しない', () async {
      await Future<void>.delayed(Duration.zero);
      expect(repository.saved, isEmpty);
    });
  });

  group('保存に失敗しても操作は続く', () {
    test('例外が外へ漏れず、状態は変わったまま', () async {
      final container = ProviderContainer(
        overrides: <Override>[
          displaySettingsRepositoryProvider.overrideWith(
            (ref) async => RecordingDisplaySettingsRepository(failOnSave: true),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(persistDisplaySettingsProvider);

      container.read(pointDisplayFilterProvider.notifier).state =
          PointDisplayFilter.all();
      await Future<void>.delayed(Duration.zero);

      // フィルタが保存できないことは操作を止める理由にならない。
      expect(container.read(pointDisplayFilterProvider), PointDisplayFilter.all());
    });
  });

  group('起動時の復元', () {
    test('保存済みの表示設定が provider へ戻る', () async {
      final stored = DisplaySettings(
        pointFilter: PointDisplayFilter.all(),
        aspectFilter: AspectFilter.defaults().withSensitivePointPairs(true),
      );
      final container = ProviderContainer(
        overrides: <Override>[
          birthDataRepositoryProvider.overrideWith(
            (ref) async => _EmptyBirthDataRepository(),
          ),
          displaySettingsRepositoryProvider.overrideWith(
            (ref) async => RecordingDisplaySettingsRepository(initial: stored),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(restoreSavedStateProvider.future);

      expect(container.read(pointDisplayFilterProvider), stored.pointFilter);
      expect(container.read(aspectFilterProvider), stored.aspectFilter);
    });
  });
}

class _EmptyBirthDataRepository implements BirthDataRepository {
  @override
  Future<void> delete(String id) async {}

  @override
  Future<BirthData?> load(String id) async => null;

  @override
  Future<List<BirthData>> loadAll() async => const <BirthData>[];

  @override
  Future<void> save(BirthData birthData) async {}
}
