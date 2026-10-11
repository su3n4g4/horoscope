/// HoroscopeChart にアスペクトを載せる配線の検証。
///
/// fixture（実機プローブの実測値）を再生して、基準チャートのネイタルに
/// アスペクトが載ること、同一チャート内とクロスチャートが混ざらないことを見る。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/aspect_overlap_resolver.dart';
import 'package:horoscope/domain/calculation/natal_chart_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/aspect.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/domain/model/chart_point_ref.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/orb_profile.dart';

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

/// 向きを問わないペアの識別子。同一ペアの重複を数えるために使う。
String _pairKey(Aspect aspect) {
  final ids = <String>[aspect.from.pointId, aspect.to.pointId]..sort();
  return ids.join('|');
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late NatalChartCalculator calculator;
  late BirthData birthData;

  setUp(() {
    calculator = NatalChartCalculator(
      gateway: RecordedEphemerisGateway.fromFile(_fixturePath),
    );
    birthData = buildReferenceBirthData();
  });

  group('実チャートへの配線', () {
    late HoroscopeChart chart;

    setUp(() async {
      chart = await calculator.calculate(birthData: birthData);
    });

    test('ネイタルにアスペクトが載る', () {
      expect(chart.aspects, isNotEmpty);
    });

    test('ネイタル単独ではクロスチャートアスペクトは空', () {
      expect(chart.crossChartAspects, isEmpty);
    });

    test('すべて同一チャート内で、ネイタルに属する', () {
      for (final aspect in chart.aspects) {
        expect(aspect.isCrossChart, isFalse);
        expect(aspect.from.chartType, ChartType.natal);
        expect(aspect.to.chartType, ChartType.natal);
      }
    });

    test('アスペクトの両端がチャート上の点を指す', () {
      final pointIds = chart.points.map((point) => point.id).toSet();
      for (final aspect in chart.aspects) {
        expect(pointIds, contains(aspect.from.pointId));
        expect(pointIds, contains(aspect.to.pointId));
      }
    });

    test('導出関係ペアが含まれない', () {
      // ASC-DSC、MC-IC、Vertex-AntiVertex、NN-SN。
      const derivedPairs = <List<String>>[
        <String>['ascendant', 'descendant'],
        <String>['midheaven', 'ic'],
        <String>['vertex', 'antiVertex'],
        <String>['northNode', 'southNode'],
      ];
      for (final aspect in chart.aspects) {
        final pair = <String>{aspect.from.pointId, aspect.to.pointId};
        for (final derived in derivedPairs) {
          expect(
            pair,
            isNot(derived.toSet()),
            reason: '${derived.join('-')} が残っている',
          );
        }
      }
    });

    test('オーブが種別の既定以内に収まる', () {
      final profile = OrbProfile.natalDefaults();
      for (final aspect in chart.aspects) {
        expect(
          aspect.orb,
          lessThanOrEqualTo(profile.orbFor(aspect.type)),
          reason: '${aspect.type.id}: orb ${aspect.orb}',
        );
      }
    });
  });

  group('オーブ設定が効く', () {
    test('狭いオーブでは件数が減る', () async {
      final wide = await calculator.calculate(
        birthData: birthData,
        orbProfile: OrbProfile.natalDefaults(),
      );
      final narrow = await calculator.calculate(
        birthData: birthData,
        orbProfile: OrbProfile.progressionDefaults(),
      );

      expect(narrow.aspects.length, lessThan(wide.aspects.length));
    });

    test('種別を絞ると他の種別が出ない', () async {
      final chart = await calculator.calculate(
        birthData: birthData,
        aspectTypes: const <AspectType>[AspectType.conjunction],
      );
      for (final aspect in chart.aspects) {
        expect(aspect.type, AspectType.conjunction);
      }
    });
  });

  group('振り分けの検証', () {
    test('クロスチャートアスペクトを aspects に入れると拒否される', () async {
      final chart = await calculator.calculate(birthData: birthData);
      final crossAspect = Aspect(
        from: const ChartPointRef(chartType: ChartType.natal, pointId: 'sun'),
        to: const ChartPointRef(
          chartType: ChartType.transit,
          pointId: 'saturn',
        ),
        type: AspectType.square,
        actualSeparation: 90.0,
      );

      expect(
        () => chart.withAspects(aspects: <Aspect>[crossAspect]),
        throwsArgumentError,
      );
    });

    test('同一チャート内のアスペクトを crossChartAspects に入れると拒否される', () async {
      final chart = await calculator.calculate(birthData: birthData);
      final sameChart = Aspect(
        from: const ChartPointRef(chartType: ChartType.natal, pointId: 'sun'),
        to: const ChartPointRef(chartType: ChartType.natal, pointId: 'moon'),
        type: AspectType.trine,
        actualSeparation: 120.0,
      );

      expect(
        () => chart.withAspects(crossChartAspects: <Aspect>[sameChart]),
        throwsArgumentError,
      );
    });

    test('このチャートが関わらないアスペクトは拒否される', () async {
      final chart = await calculator.calculate(birthData: birthData);
      final unrelated = Aspect(
        from: const ChartPointRef(
          chartType: ChartType.transit,
          pointId: 'sun',
        ),
        to: const ChartPointRef(
          chartType: ChartType.progressed,
          pointId: 'moon',
        ),
        type: AspectType.trine,
        actualSeparation: 120.0,
      );

      expect(
        () => chart.withAspects(crossChartAspects: <Aspect>[unrelated]),
        throwsArgumentError,
      );
    });
  });

  group('絞り込みは計算結果を減らさない', () {
    late HoroscopeChart chart;

    setUp(() async {
      chart = await calculator.calculate(birthData: birthData);
    });

    test('フィルタを通しても chart.aspects は変わらない', () {
      final before = chart.aspects.length;
      final filtered = AspectFilter.defaults()
          .withCategories(const <AspectCategory>[AspectCategory.major])
          .apply(chart.aspects);

      expect(filtered.length, lessThanOrEqualTo(before));
      expect(chart.aspects, hasLength(before), reason: '計算結果が減っている');
    });

    test('重複解決を通しても総数が変わらない', () {
      final resolved = const AspectOverlapResolver().resolve(chart.aspects);
      final total = resolved.fold<int>(0, (sum, item) => sum + item.all.length);
      expect(total, chart.aspects.length);
    });

    test('選択した点に関わるアスペクトだけ取り出せる', () {
      final sunRef = const ChartPointRef(
        chartType: ChartType.natal,
        pointId: 'sun',
      );
      final involving = chart.aspectsInvolving(sunRef);

      for (final aspect in involving) {
        expect(aspect.involves(sunRef), isTrue);
      }
      // 絞り込んでも元は減らない。
      expect(chart.aspects.length, greaterThanOrEqualTo(involving.length));
    });

    test('存在しない点を指定すると空', () {
      expect(
        chart.aspectsInvolving(
          const ChartPointRef(chartType: ChartType.natal, pointId: 'eris'),
        ),
        isEmpty,
      );
    });
  });

  group('感受点どうしの扱い（D-07）', () {
    test('計算はされているが既定フィルタでは出ない', () async {
      final chart = await calculator.calculate(birthData: birthData);

      final sensitive =
          chart.aspects.where(isSensitivePointPair).toList(growable: false);
      final shown = AspectFilter.defaults().apply(chart.aspects);

      // 計算結果には含まれる（0 件のこともあるが、その場合も矛盾はない）。
      for (final aspect in sensitive) {
        expect(shown, isNot(contains(aspect)));
      }
      // 天体が絡むものは残る。
      expect(
        shown.every((aspect) => !isSensitivePointPair(aspect)),
        isTrue,
      );
    });

    test('有効化すると現れる', () async {
      final chart = await calculator.calculate(birthData: birthData);
      final withSensitive =
          AspectFilter.defaults().withSensitivePointPairs(true);

      expect(
        withSensitive.apply(chart.aspects).length,
        greaterThanOrEqualTo(
          AspectFilter.defaults().apply(chart.aspects).length,
        ),
      );
    });
  });

  group('ペア単位の取り出し（詳細表示が使う）', () {
    test('向きを入れ替えても同じものが返る', () async {
      final chart = await calculator.calculate(birthData: birthData);
      final aspect = chart.aspects.first;

      final forward = chart.aspectsForPair(aspect.from, aspect.to);
      final reversed = chart.aspectsForPair(aspect.to, aspect.from);

      expect(forward, contains(aspect));
      expect(reversed, forward);
    });

    test('同一ペアに複数成立していれば全件返る', () async {
      final chart = await calculator.calculate(birthData: birthData);
      final sun = chart.planetOf(EphemerisBody.sun)!.refIn(ChartType.natal);
      final moon = chart.planetOf(EphemerisBody.moon)!.refIn(ChartType.natal);

      // 120° は Trine でもあり Trinovile でもある。重複を確実に作るため、
      // 両方の理論角度（どちらも定義値）で 2 件を組み立てて差し替える。
      // 天体位置の実測値には触っていない。
      expect(AspectType.trinovile.exactAngle, AspectType.trine.exactAngle);
      final overlapping = <Aspect>[
        for (final type in <AspectType>[
          AspectType.trine,
          AspectType.trinovile,
        ])
          Aspect(
            from: sun,
            to: moon,
            type: type,
            actualSeparation: type.exactAngle,
          ),
      ];

      final replaced = chart.withAspects(aspects: overlapping);

      expect(replaced.aspectsForPair(sun, moon), hasLength(2));
      expect(
        replaced.aspectsForPair(moon, sun).map((aspect) => aspect.type),
        containsAll(<AspectType>[AspectType.trine, AspectType.trinovile]),
      );
    });

    test('同一ペアの重複は実チャートでも取りこぼさない', () async {
      final chart = await calculator.calculate(birthData: birthData);

      // 計算結果に実際に含まれている重複を、期待値を書かずに数えて照合する。
      // 重複が無い日なら何も検査しない（上のテストが重複側を押さえている）。
      final counts = <String, int>{};
      for (final aspect in chart.aspects) {
        final key = _pairKey(aspect);
        counts[key] = (counts[key] ?? 0) + 1;
      }

      for (final entry in counts.entries) {
        final sample = chart.aspects.firstWhere(
          (aspect) => _pairKey(aspect) == entry.key,
        );
        expect(
          chart.aspectsForPair(sample.from, sample.to),
          hasLength(entry.value),
          reason: entry.key,
        );
      }
    });

    test('アスペクトの無いペアでは空', () async {
      final chart = await calculator.calculate(birthData: birthData);
      final sun = chart.planetOf(EphemerisBody.sun)!.refIn(ChartType.natal);

      // 太陽と、太陽にアスペクトを持たない点の組を探す。
      final related = chart
          .aspectsInvolving(sun)
          .map((aspect) => aspect.counterpartOf(sun)!.pointId)
          .toSet();
      final unrelated = chart.points
          .map((point) => point.refIn(ChartType.natal))
          .where((ref) => ref != sun && !related.contains(ref.pointId));

      for (final ref in unrelated) {
        expect(chart.aspectsForPair(sun, ref), isEmpty, reason: ref.pointId);
      }
    });
  });

  group('太陽が関わるアスペクトの整合', () {
    test('太陽の関連アスペクトが実測値と整合する', () async {
      final chart = await calculator.calculate(birthData: birthData);
      final sun = chart.planetOf(EphemerisBody.sun)!;
      final sunRef = sun.refIn(ChartType.natal);

      for (final aspect in chart.aspectsInvolving(sunRef)) {
        final counterpart = aspect.counterpartOf(sunRef)!;
        final other = chart.pointById(counterpart.pointId)!;
        // 記録されている黄経から分離角を引き直しても一致する。
        expect(
          aspect.actualSeparation,
          closeTo(
            (sun.longitude - other.longitude).abs() > 180.0
                ? 360.0 - (sun.longitude - other.longitude).abs()
                : (sun.longitude - other.longitude).abs(),
            1e-9,
          ),
          reason: counterpart.pointId,
        );
      }
    });
  });
}
