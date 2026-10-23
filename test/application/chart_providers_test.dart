/// 計算状態と表示状態の分離の検証。
///
/// **Phase 4 の完了条件そのもの。**
/// 表示フィルタや選択状態を変えても計算が走り直さないことを、
/// エンジンの呼び出し回数を数えて確認する。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/ephemeris_providers.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_gateway.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_point_ref.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/calculation_settings.dart';
import 'package:horoscope/domain/settings/house_system.dart';
import 'package:horoscope/domain/settings/lilith_type.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';

import '../support/recorded_ephemeris_gateway.dart';

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

BirthData buildReferenceBirthData() => BirthData(
  id: 'self',
  name: 'りょうこ',
  localWallClock: DateTime(1994, 2, 4, 20, 1),
  timeZoneId: 'Asia/Tokyo',
  placeName: 'Sendai (Miyagi)',
  latitude: 38.25,
  longitude: 140.88333333333333,
);

/// 問い合わせ回数を数えるゲートウェイ。
///
/// 「表示状態を変えても計算が走らない」を回数で確かめるために使う。
class CountingEphemerisGateway implements EphemerisGateway {
  CountingEphemerisGateway(this._inner);

  final RecordedEphemerisGateway _inner;

  int positionsCallCount = 0;
  int housesCallCount = 0;

  @override
  Future<void> initialize() => _inner.initialize();

  @override
  EphemerisEngineInfo get engineInfo => _inner.engineInfo;

  @override
  Future<EphemerisPosition> position(
    JulianDay julianDay,
    EphemerisBody body, {
    Zodiac zodiac = Zodiac.tropical,
  }) => _inner.position(julianDay, body, zodiac: zodiac);

  @override
  Future<Map<EphemerisBody, EphemerisPosition>> positions(
    JulianDay julianDay,
    List<EphemerisBody> bodies, {
    Zodiac zodiac = Zodiac.tropical,
  }) {
    positionsCallCount++;
    return _inner.positions(julianDay, bodies, zodiac: zodiac);
  }

  @override
  Future<EphemerisHouses> houses(
    JulianDay julianDay, {
    required double latitude,
    required double longitude,
    required HouseSystem system,
    Zodiac zodiac = Zodiac.tropical,
  }) {
    housesCallCount++;
    return _inner.houses(
      julianDay,
      latitude: latitude,
      longitude: longitude,
      system: system,
      zodiac: zodiac,
    );
  }
}

/// 初期化前の問い合わせを拒否するゲートウェイ。
///
/// 実機の `SwephEphemerisGateway` は初期化前に呼ぶと
/// 「エンジンが未初期化」で失敗する。[RecordedEphemerisGateway] は
/// 初期化を要求しないため、その順序の誤りをテストで捕まえられない。
class StrictEphemerisGateway implements EphemerisGateway {
  StrictEphemerisGateway(this._inner);

  final RecordedEphemerisGateway _inner;
  bool _initialized = false;

  @override
  Future<void> initialize() async {
    // 実機の初期化は即座には終わらない。順序の誤りを出しやすくする。
    await Future<void>.delayed(const Duration(milliseconds: 10));
    _initialized = true;
  }

  @override
  EphemerisEngineInfo get engineInfo => _inner.engineInfo;

  void _requireInitialized() {
    if (!_initialized) {
      throw StateError('天文計算エンジンが未初期化です');
    }
  }

  @override
  Future<EphemerisPosition> position(
    JulianDay julianDay,
    EphemerisBody body, {
    Zodiac zodiac = Zodiac.tropical,
  }) {
    _requireInitialized();
    return _inner.position(julianDay, body, zodiac: zodiac);
  }

  @override
  Future<Map<EphemerisBody, EphemerisPosition>> positions(
    JulianDay julianDay,
    List<EphemerisBody> bodies, {
    Zodiac zodiac = Zodiac.tropical,
  }) {
    _requireInitialized();
    return _inner.positions(julianDay, bodies, zodiac: zodiac);
  }

  @override
  Future<EphemerisHouses> houses(
    JulianDay julianDay, {
    required double latitude,
    required double longitude,
    required HouseSystem system,
    Zodiac zodiac = Zodiac.tropical,
  }) {
    _requireInitialized();
    return _inner.houses(
      julianDay,
      latitude: latitude,
      longitude: longitude,
      system: system,
      zodiac: zodiac,
    );
  }
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late CountingEphemerisGateway gateway;
  late ProviderContainer container;

  setUp(() {
    gateway = CountingEphemerisGateway(
      RecordedEphemerisGateway.fromFile(_fixturePath),
    );
    container = ProviderContainer(
      overrides: <Override>[
        ephemerisGatewayProvider.overrideWithValue(gateway),
      ],
    );
  });

  tearDown(() => container.dispose());

  Future<void> setUpChart() async {
    container.read(birthDataProvider.notifier).state =
        buildReferenceBirthData();
    await container.read(natalChartProvider.future);
  }

  group('計算 provider', () {
    test('出生情報が未設定なら null', () async {
      expect(await container.read(natalChartProvider.future), isNull);
      expect(gateway.positionsCallCount, 0);
    });

    test('出生情報を入れるとチャートが計算される', () async {
      await setUpChart();

      final chart = await container.read(natalChartProvider.future);
      expect(chart, isNotNull);
      expect(chart!.planets, hasLength(10));
      expect(chart.aspects, isNotEmpty);
      expect(gateway.positionsCallCount, 1);
    });

    test('エンジンの初期化を待ってから問い合わせる', () async {
      // 起動直後は保存済みの出生情報が復元された直後にチャート計算へ入る。
      // 初期化を待たずに問い合わせると実機で「未初期化」で失敗する。
      final strict = StrictEphemerisGateway(
        RecordedEphemerisGateway.fromFile(_fixturePath),
      );
      final strictContainer = ProviderContainer(
        overrides: <Override>[
          ephemerisGatewayProvider.overrideWithValue(strict),
        ],
      );
      addTearDown(strictContainer.dispose);

      strictContainer.read(birthDataProvider.notifier).state =
          buildReferenceBirthData();

      final chart = await strictContainer.read(natalChartProvider.future);
      expect(chart, isNotNull);
      expect(chart!.planets, hasLength(10));
    });

    test('計算設定を変えると計算し直す', () async {
      await setUpChart();
      final before = gateway.positionsCallCount;

      container.read(calculationSettingsProvider.notifier).state = container
          .read(calculationSettingsProvider)
          .copyWith(lilithType: LilithType.osculatingLilith);
      await container.read(natalChartProvider.future);

      expect(
        gateway.positionsCallCount,
        greaterThan(before),
        reason: '計算方式を変えたのに再計算されていない',
      );
    });
  });

  group('表示状態を変えても計算は走らない', () {
    test('表示フィルタ', () async {
      await setUpChart();
      final before = gateway.positionsCallCount;

      container.read(pointDisplayFilterProvider.notifier).state =
          PointDisplayFilter.all();
      container.read(visiblePointsProvider);

      expect(gateway.positionsCallCount, before);
    });

    test('アスペクトフィルタ', () async {
      await setUpChart();
      final before = gateway.positionsCallCount;

      container
          .read(aspectFilterProvider.notifier)
          .state = AspectFilter.defaults().withCategories(
        const <AspectCategory>[AspectCategory.major],
      );
      container.read(visibleAspectsProvider);

      expect(gateway.positionsCallCount, before);
    });

    test('選択中の感受点', () async {
      await setUpChart();
      final before = gateway.positionsCallCount;

      container.read(selectedChartPointProvider.notifier).state =
          const ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
      container.read(selectedPointAspectsProvider);

      expect(gateway.positionsCallCount, before);
    });

    test('チャート種別の切替', () async {
      await setUpChart();
      final before = gateway.positionsCallCount;

      container.read(selectedChartTypeProvider.notifier).state =
          ChartType.transit;

      expect(gateway.positionsCallCount, before);
      expect(gateway.housesCallCount, greaterThan(0));
    });

    test('表示状態をまとめて変えても計算結果は同一インスタンスのまま', () async {
      await setUpChart();
      final chartBefore = await container.read(natalChartProvider.future);

      container.read(pointDisplayFilterProvider.notifier).state =
          PointDisplayFilter.all();
      container.read(aspectFilterProvider.notifier).state =
          AspectFilter.defaults().withSensitivePointPairs(true);
      container.read(selectedChartPointProvider.notifier).state =
          const ChartPointRef(chartType: ChartType.natal, pointId: 'moon');

      final chartAfter = await container.read(natalChartProvider.future);
      expect(identical(chartBefore, chartAfter), isTrue);
    });
  });

  group('計算結果が破棄されない', () {
    test('フィルタを絞っても chart.points は全件のまま', () async {
      await setUpChart();
      final chart = await container.read(natalChartProvider.future);
      final total = chart!.points.length;

      container.read(pointDisplayFilterProvider.notifier).state =
          const PointDisplayFilter(enabledGroups: <ChartPointGroup>{});

      final visible = container.read(visiblePointsProvider);
      expect(visible.length, lessThan(total));

      final chartAfter = await container.read(natalChartProvider.future);
      expect(chartAfter!.points, hasLength(total));
    });

    test('アスペクトを絞っても chart.aspects は全件のまま', () async {
      await setUpChart();
      final chart = await container.read(natalChartProvider.future);
      final total = chart!.aspects.length;

      container
          .read(aspectFilterProvider.notifier)
          .state = AspectFilter.defaults().withCategories(
        const <AspectCategory>[AspectCategory.harmonic7],
      );
      container.read(visibleAspectsProvider);

      final chartAfter = await container.read(natalChartProvider.future);
      expect(chartAfter!.aspects, hasLength(total));
    });
  });

  group('導出ビュー', () {
    test('既定では Lilith と小惑星が表示されない（D-09）', () async {
      await setUpChart();
      final visibleIds = container
          .read(visiblePointsProvider)
          .map((p) => p.id)
          .toSet();

      expect(visibleIds, contains('sun'));
      expect(visibleIds, contains('ascendant'));
      expect(visibleIds, contains('northNode'));
      expect(visibleIds, isNot(contains('lilith')));
      expect(visibleIds, isNot(contains('ceres')));
      expect(visibleIds, isNot(contains('vertex')));
    });

    test('ASC / MC / DSC / IC は常に表示される', () async {
      await setUpChart();
      container.read(pointDisplayFilterProvider.notifier).state =
          const PointDisplayFilter(enabledGroups: <ChartPointGroup>{});

      final visibleIds = container
          .read(visiblePointsProvider)
          .map((p) => p.id)
          .toSet();
      expect(
        visibleIds,
        containsAll(<String>['ascendant', 'midheaven', 'descendant', 'ic']),
      );
    });

    test('表示されていない点のアスペクト線は引かれない', () async {
      await setUpChart();
      final visibleIds = container
          .read(visiblePointsProvider)
          .map((p) => p.id)
          .toSet();

      for (final aspect in container.read(visibleAspectsProvider)) {
        expect(visibleIds, contains(aspect.from.pointId));
        expect(visibleIds, contains(aspect.to.pointId));
      }
    });

    test('選択した点に関係するアスペクトだけ取り出せる', () async {
      await setUpChart();
      const sunRef = ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
      container.read(selectedChartPointProvider.notifier).state = sunRef;

      final related = container.read(selectedPointAspectsProvider);
      for (final aspect in related) {
        expect(aspect.involves(sunRef), isTrue);
      }
      expect(
        related.length,
        lessThanOrEqualTo(container.read(visibleAspectsProvider).length),
      );
    });

    test('選択を解除すると関連アスペクトは空になる', () async {
      await setUpChart();
      container.read(selectedChartPointProvider.notifier).state =
          const ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
      expect(container.read(selectedPointAspectsProvider), isNotEmpty);

      container.read(selectedChartPointProvider.notifier).state = null;
      expect(container.read(selectedPointAspectsProvider), isEmpty);
    });
  });

  group('既定値', () {
    test('計算設定の既定が decisions.md と一致する', () {
      final settings = CalculationSettings.defaults();
      expect(settings.houseSystem, HouseSystem.placidus);
      expect(settings.lilithType, LilithType.meanLilith);
    });

    test('チャート種別の既定はネイタル', () {
      expect(container.read(selectedChartTypeProvider), ChartType.natal);
    });

    test('選択状態の既定は未選択', () {
      expect(container.read(selectedChartPointProvider), isNull);
    });
  });
}
