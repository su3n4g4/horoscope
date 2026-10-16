/// AI 出力（JSON）の provider の検証。
///
/// 見ているチャートに応じて出力に入る枚数が変わり、**表示フィルタを
/// 動かしても出力は変わらない**ことを確かめる。
/// JSON の中身そのものは `test/domain/chart_json_encoder_test.dart`。
library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/ephemeris_providers.dart';
import 'package:horoscope/application/export_providers.dart';
import 'package:horoscope/application/transit_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/export/ai_export_scope.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';

import '../support/recorded_ephemeris_gateway.dart';
import 'chart_providers_test.dart' show buildReferenceBirthData;

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

/// fixture に記録されているトランジットの瞬間（2026-09-06T21:00 JST）。
DateTime _recordedTransitUtc() => TimeZoneService.resolve(
  zoneId: 'Asia/Tokyo',
  localWallClock: DateTime(2026, 9, 6, 21),
).utc;

final DateTime _generatedAt = DateTime.utc(2026, 10, 15, 12, 30);

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: <Override>[
        ephemerisGatewayProvider.overrideWithValue(
          RecordedEphemerisGateway.fromFile(_fixturePath),
        ),
        clockProvider.overrideWithValue(_recordedTransitUtc),
        exportClockProvider.overrideWithValue(() => _generatedAt),
      ],
    );
  });

  tearDown(() => container.dispose());

  /// ネイタルの計算が終わるまで待つ。
  Future<void> prepare() async {
    container.read(birthDataProvider.notifier).state =
        buildReferenceBirthData();
    await container.read(natalChartProvider.future);
  }

  Future<Map<String, dynamic>> exported() async {
    final text = container.read(aiExportJsonBuilderProvider)();
    expect(text, isNotNull);
    return jsonDecode(text!) as Map<String, dynamic>;
  }

  group('出生情報が無いとき', () {
    test('出力は null', () {
      expect(container.read(aiExportJsonBuilderProvider)(), isNull);
      expect(container.read(exportedChartsProvider), isEmpty);
    });
  });

  group('出力に入るチャート', () {
    test('ネイタル表示ではネイタル 1 枚', () async {
      await prepare();

      final map = await exported();
      final charts = map['charts'] as List<dynamic>;
      expect(charts, hasLength(1));
      expect((charts.single as Map)['chartType'], 'natal');
      expect(map['crossChartAspects'], isEmpty);
    });

    test('トランジット表示ではネイタルとトランジットの 2 枚', () async {
      await prepare();
      container.read(selectedChartTypeProvider.notifier).state =
          ChartType.transit;
      await container.read(transitChartProvider.future);

      final map = await exported();
      final charts = map['charts'] as List<dynamic>;
      expect(charts, hasLength(2));
      expect((charts[1] as Map)['chartType'], 'transit');
      // 重ねているのでクロスチャートアスペクトも出る。
      expect(map['crossChartAspects'], isNotEmpty);
    });

    test('ネイタル表示ではトランジットを計算しない', () async {
      await prepare();
      container.read(aiExportJsonBuilderProvider)();

      // 出力のためにトランジットが走ってしまうと、見ている内容と
      // 渡す内容が食い違う。
      expect(container.read(transitChartProvider).isLoading, isTrue);
    });

    test('出力のトランジットはいま見ている対象日時のもの', () async {
      await prepare();
      container.read(selectedChartTypeProvider.notifier).state =
          ChartType.transit;
      await container.read(transitChartProvider.future);

      final charts = (await exported())['charts'] as List<dynamic>;
      expect(
        (charts[1] as Map)['targetDateTime'],
        container.read(targetDateTimeProvider).toIso8601String(),
      );
    });
  });

  group('表示フィルタと独立していること', () {
    test('円の表示を切っても出力は変わらない', () async {
      await prepare();
      final before = container.read(aiExportJsonBuilderProvider)();

      // 円から主要 10 天体を外しても出力は減らない。
      // （ASC / MC / DSC / IC は骨格なので円からは外れない）
      container.read(pointDisplayFilterProvider.notifier).state =
          const PointDisplayFilter(enabledGroups: <ChartPointGroup>{});
      expect(
        container.read(visiblePointsProvider).whereType<PlanetPosition>(),
        isEmpty,
      );

      expect(container.read(aiExportJsonBuilderProvider)(), before);
      final charts = (await exported())['charts'] as List<dynamic>;
      expect((charts.single as Map)['planets'], hasLength(10));
    });

    test('円のアスペクト種別を切っても出力は変わらない', () async {
      await prepare();
      final before = container.read(aiExportJsonBuilderProvider)();

      container.read(aspectFilterProvider.notifier).state = const AspectFilter(
        enabledCategories: <AspectCategory>[],
      );
      expect(container.read(visibleAspectsProvider), isEmpty);

      expect(container.read(aiExportJsonBuilderProvider)(), before);
    });

    test('出力範囲を狭めると出力だけが減る', () async {
      await prepare();
      final before = await exported();

      container.read(aiExportScopeProvider.notifier).state = AiExportScope(
        points: PointDisplayFilter.defaults(),
        aspects: AspectFilter.defaults(),
      );
      final after = await exported();

      final beforeChart = (before['charts'] as List<dynamic>).first as Map;
      final afterChart = (after['charts'] as List<dynamic>).first as Map;
      expect(beforeChart['lilith'], isNotNull);
      expect(afterChart['lilith'], isNull);

      // 円の表示は動いていない。
      expect(container.read(visiblePointsProvider), isNotEmpty);
    });
  });

  group('出力できるかの判定', () {
    test('出生情報が無ければ出力できない', () {
      expect(container.read(canExportProvider), isFalse);
    });

    test('ネイタルが計算できれば出力できる', () async {
      await prepare();
      expect(container.read(canExportProvider), isTrue);
    });

    test('判定だけでは JSON を組み立てない', () async {
      await prepare();
      // トランジット表示でも、判定のためにトランジットを待たない
      // （全件は 27 万文字規模になるので、押されるまで作らない）。
      container.read(selectedChartTypeProvider.notifier).state =
          ChartType.transit;

      expect(container.read(canExportProvider), isTrue);
      expect(container.read(transitChartProvider).isLoading, isTrue);
    });
  });

  group('出力時刻', () {
    test('組み立てた時点の時刻が入る', () async {
      await prepare();
      final times = <DateTime>[
        DateTime.utc(2026, 10, 16, 9),
        DateTime.utc(2026, 10, 16, 10),
      ];
      var index = 0;

      final local = ProviderContainer(
        overrides: <Override>[
          ephemerisGatewayProvider.overrideWithValue(
            RecordedEphemerisGateway.fromFile(_fixturePath),
          ),
          clockProvider.overrideWithValue(_recordedTransitUtc),
          exportClockProvider.overrideWithValue(() => times[index]),
        ],
      );
      addTearDown(local.dispose);
      local.read(birthDataProvider.notifier).state = buildReferenceBirthData();
      await local.read(natalChartProvider.future);

      final first = local.read(aiExportJsonBuilderProvider)();
      index = 1;
      final second = local.read(aiExportJsonBuilderProvider)();

      Object? generatedAt(String? json) =>
          ((jsonDecode(json!) as Map<String, dynamic>)['metadata']
              as Map<String, dynamic>)['generatedAt'];

      // provider に文字列をキャッシュしていたら 2 回目も同じ時刻になる。
      expect(generatedAt(first), times.first.toIso8601String());
      expect(generatedAt(second), times.last.toIso8601String());
    });
  });
}
