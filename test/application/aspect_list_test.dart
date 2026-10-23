/// アスペクト一覧の絞り込みと並びの検証。
///
/// 一覧のフィルタは**円の線のフィルタとは別の状態**で、
/// どちらを動かしても計算は走り直さない。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/ephemeris_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/model/aspect.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/display_settings.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';

import '../support/recorded_ephemeris_gateway.dart';
import 'chart_providers_test.dart' show buildReferenceBirthData;

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

/// 円に出ている感受点の ID。
Set<String> _visibleIds(ProviderContainer container) =>
    container.read(visiblePointsProvider).map((point) => point.id).toSet();

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late ProviderContainer container;

  setUp(() async {
    container = ProviderContainer(
      overrides: <Override>[
        ephemerisGatewayProvider.overrideWithValue(
          RecordedEphemerisGateway.fromFile(_fixturePath),
        ),
      ],
    );
    container.read(birthDataProvider.notifier).state =
        buildReferenceBirthData();
    await container.read(natalChartProvider.future);
  });

  tearDown(() => container.dispose());

  List<Aspect> listed() => container.read(listedAspectsProvider);

  group('一覧の既定', () {
    test('絞り込んでいない素の状態から始まる', () {
      expect(container.read(aspectListFilterProvider), AspectFilter.defaults());
    });

    test('円の既定（メジャーのみ）より広い', () {
      // D-09 の「一覧画面では既定で全件見られるようにすれば
      // 情報量は失われない」に対応する。
      expect(
        DisplaySettings.defaults().aspectFilter.enabledCategories,
        <AspectCategory>[AspectCategory.major],
      );
      expect(
        container.read(visibleAspectsProvider).length,
        lessThan(listed().length),
      );
    });

    test('感受点は円の表示に揃っている（D-20）', () {
      // 既定の感受点フィルタは小惑星などを円から外している。円から外した点の
      // アスペクトが一覧に並ぶと、読み筋から外れたものを数えることになる。
      expect(container.read(aspectListVisibleOnlyProvider), isTrue);
      expect(
        listed().every(
          (aspect) =>
              _visibleIds(container).contains(aspect.from.pointId) &&
              _visibleIds(container).contains(aspect.to.pointId),
        ),
        isTrue,
      );
    });
  });

  group('円に表示中の天体だけ（D-20）', () {
    test('切ると円に出していない感受点のアスペクトも並ぶ', () {
      final onlyVisible = listed();

      container.read(aspectListVisibleOnlyProvider.notifier).state = false;
      final all = listed();

      expect(all.length, greaterThan(onlyVisible.length));
      expect(
        all.any(
          (aspect) =>
              !_visibleIds(container).contains(aspect.from.pointId) ||
              !_visibleIds(container).contains(aspect.to.pointId),
        ),
        isTrue,
      );
    });

    test('円の感受点フィルタを広げると一覧も増える', () {
      final before = listed().length;

      container.read(pointDisplayFilterProvider.notifier).state =
          PointDisplayFilter.all();

      expect(listed().length, greaterThan(before));
    });

    test('一覧の絞り込みを切っても円の表示は変わらない', () {
      final before = container.read(visiblePointsProvider);

      container.read(aspectListVisibleOnlyProvider.notifier).state = false;

      expect(container.read(visiblePointsProvider), before);
    });
  });

  group('並び（D-19）', () {
    test('カテゴリ順に区切られる', () {
      final priorities = listed()
          .map((aspect) => aspect.category.priority)
          .toList();
      expect(priorities, orderedEquals(<int>[...priorities]..sort()));
    });

    test('同じカテゴリの中はオーブの狭い順', () {
      for (final category in AspectCategory.values) {
        final orbs = listed()
            .where((aspect) => aspect.category == category)
            .map((aspect) => aspect.orb)
            .toList();
        expect(
          orbs,
          orderedEquals(<double>[...orbs]..sort()),
          reason: category.id,
        );
      }
    });

    test('許容オーブの狭い種別が先頭を占めない', () {
      // オーブだけで並べると 9 ハーモニック（許容 1.0°）が構造的に
      // 上位へ来てしまう。カテゴリで区切ってそれを避けている。
      final first = listed().first;
      expect(first.category, AspectCategory.major);
    });
  });

  group('円の線とは独立', () {
    test('一覧のカテゴリを変えても円の線は変わらない', () {
      final before = container.read(visibleAspectsProvider);

      container
          .read(aspectListFilterProvider.notifier)
          .state = AspectFilter.defaults().withCategories(<AspectCategory>[
        AspectCategory.minor,
      ]);

      expect(container.read(visibleAspectsProvider), before);
      expect(
        listed().every((aspect) => aspect.category == AspectCategory.minor),
        isTrue,
      );
    });

    test('円の線を変えても一覧は変わらない', () {
      final before = listed();

      container
          .read(aspectFilterProvider.notifier)
          .state = AspectFilter.defaults().withCategories(<AspectCategory>[
        AspectCategory.harmonic7,
      ]);

      expect(listed(), before);
    });
  });

  group('選択中の感受点で絞る', () {
    test('絞ると関わるものだけになり、戻すと元に戻る', () async {
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planets.first.refIn(ChartType.natal);
      final all = listed();

      container.read(selectedChartPointProvider.notifier).state = sun;
      // 選択しただけでは絞らない。円の強調と一覧の絞り込みは別の操作。
      expect(listed(), all);

      container.read(aspectListSelectedOnlyProvider.notifier).state = true;
      expect(listed(), isNotEmpty);
      expect(listed().every((aspect) => aspect.involves(sun)), isTrue);

      container.read(aspectListSelectedOnlyProvider.notifier).state = false;
      expect(listed(), all);
    });

    test('未選択なら絞り込みは効かない', () {
      container.read(aspectListSelectedOnlyProvider.notifier).state = true;
      expect(container.read(selectedChartPointProvider), isNull);
      expect(listed(), isNotEmpty);
    });
  });

  group('計算結果は減らない', () {
    test('一覧を絞っても chart.aspects は全件のまま', () async {
      final chart = await container.read(natalChartProvider.future);
      final total = chart!.aspects.length;

      container
          .read(aspectListFilterProvider.notifier)
          .state = AspectFilter.defaults().withCategories(<AspectCategory>[
        AspectCategory.harmonic9,
      ]);

      expect(listed().length, lessThan(total));
      expect(
        (await container.read(natalChartProvider.future))!.aspects,
        hasLength(total),
      );
    });
  });
}
