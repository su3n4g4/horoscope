/// トランジットの対象日時と計算結果の検証。
///
/// 対象日時は**入力**なので、変えればトランジットは計算し直される。
/// 一方でネイタルは対象日時を watch しないので、日付を動かしても
/// 再計算されない（計算状態と入力の切り分け）。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/ephemeris_providers.dart';
import 'package:horoscope/application/overlay_providers.dart';
import 'package:horoscope/application/transit_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/date_step.dart';

import '../support/recorded_ephemeris_gateway.dart';
import 'chart_providers_test.dart' show buildReferenceBirthData;

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

/// fixture に記録されているトランジットの瞬間（2026-09-06T21:00 JST）。
///
/// **他の日時では fixture を引けない。** 値を捏造せず、記録済みの瞬間を
/// 時計として差し込む。
DateTime _recordedTransitUtc() => TimeZoneService.resolve(
  zoneId: 'Asia/Tokyo',
  localWallClock: DateTime(2026, 9, 6, 21),
).utc;

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: <Override>[
        ephemerisGatewayProvider.overrideWithValue(
          RecordedEphemerisGateway.fromFile(_fixturePath),
        ),
        // 既定の対象日時は「現在日時」なので、fixture に記録のある瞬間へ
        // 時計を固定する。
        clockProvider.overrideWithValue(_recordedTransitUtc),
      ],
    );
    container.read(birthDataProvider.notifier).state =
        buildReferenceBirthData();
  });

  tearDown(() => container.dispose());

  group('既定値（D-12）', () {
    test('対象日時の既定は現在日時（UTC 保持）', () {
      final target = container.read(targetDateTimeProvider);
      expect(target, _recordedTransitUtc());
      expect(target.isUtc, isTrue);
    });

    test('移動単位の既定は 1 日', () {
      expect(container.read(dateStepProvider(ChartType.transit)), DateStep.day);
    });
  });

  group('日付の移動', () {
    test('次へ・前へで移動単位 1 つぶん動く', () {
      final controller = container.read(targetDateTimeProvider.notifier);
      final start = container.read(targetDateTimeProvider);

      controller.next(ChartType.transit);
      expect(
        container.read(targetDateTimeProvider),
        start.add(const Duration(days: 1)),
      );

      controller.previous(ChartType.transit);
      expect(container.read(targetDateTimeProvider), start);
    });

    test('移動単位を変えると移動幅が変わる', () {
      final controller = container.read(targetDateTimeProvider.notifier);
      final start = container.read(targetDateTimeProvider);

      container.read(dateStepProvider(ChartType.transit).notifier).state =
          DateStep.hour;
      controller.next(ChartType.transit);

      expect(
        container.read(targetDateTimeProvider),
        start.add(const Duration(hours: 1)),
      );
    });

    test('現在日時へ戻せる', () {
      final controller = container.read(targetDateTimeProvider.notifier);
      controller.next(ChartType.transit);
      controller.next(ChartType.transit);
      expect(
        container.read(targetDateTimeProvider),
        isNot(_recordedTransitUtc()),
      );

      controller.resetToNow();
      expect(container.read(targetDateTimeProvider), _recordedTransitUtc());
    });

    test('ローカル時刻は指定できない', () {
      expect(
        () => container
            .read(targetDateTimeProvider.notifier)
            .setTarget(DateTime(2026, 9, 6, 21)),
        throwsArgumentError,
      );
    });
  });

  group('トランジットの計算', () {
    test('対象日時のチャートが組み立てられる', () async {
      final transit = await container.read(transitChartProvider.future);

      expect(transit, isNotNull);
      expect(transit!.chartType, ChartType.transit);
      expect(transit.targetDateTime, _recordedTransitUtc());
      expect(transit.planets, hasLength(10));
    });

    test('ネイタルとのクロスチャートアスペクトが入る', () async {
      final transit = await container.read(transitChartProvider.future);

      // チャート自身は常に持っている（計算結果）。
      final crossChart = transit!.crossChartAspects;
      expect(crossChart, isNotEmpty);
      expect(
        crossChart.every(
          (aspect) =>
              aspect.from.chartType == ChartType.natal &&
              aspect.to.chartType == ChartType.transit,
        ),
        isTrue,
      );
    });

    test('取り出し口はトランジット表示のときだけ返す', () async {
      // ネイタルを見ている間は「重ねているもの」が無いので空。
      await container.read(transitChartProvider.future);
      expect(container.read(crossChartAspectsProvider), isEmpty);

      container.read(selectedChartTypeProvider.notifier).state =
          ChartType.transit;
      await container.read(transitChartProvider.future);
      expect(container.read(crossChartAspectsProvider), isNotEmpty);
    });

    test('出生情報が無ければ null', () async {
      container.read(birthDataProvider.notifier).state = null;
      expect(await container.read(transitChartProvider.future), isNull);
      expect(container.read(crossChartAspectsProvider), isEmpty);
    });
  });

  group('再計算の範囲', () {
    test('対象日時を動かしてもネイタルは計算し直さない', () async {
      final natalBefore = await container.read(natalChartProvider.future);

      container
          .read(targetDateTimeProvider.notifier)
          .next(ChartType.transit); // fixture に無い日時へ動かす

      // ネイタルは対象日時を watch しないので、同じインスタンスのまま。
      expect(
        await container.read(natalChartProvider.future),
        same(natalBefore),
      );
    });

    test('対象日時を動かすとトランジットは作り直される', () async {
      final before = await container.read(transitChartProvider.future);
      expect(before, isNotNull);

      container.read(targetDateTimeProvider.notifier).next(ChartType.transit);

      // 動かした先は fixture に無いので、捏造せず失敗する。
      await expectLater(
        container.read(transitChartProvider.future),
        throwsA(isA<Object>()),
      );
    });
  });
}
