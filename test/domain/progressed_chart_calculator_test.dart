/// progressed チャートの組み立ての検証。
///
/// **天体位置の実測値は出てこない。** fixture に記録があるのは natal と
/// transit の 2 瞬間だけで、progressed date の瞬間は無い。
/// ここで検証するのは組み立ての形（何を進行させ、何を進行させないか・
/// 在室ハウスの基準・クロスチャートの向き）なので、
/// 任意の黄経を返す [SyntheticEphemerisGateway] を使う。
///
/// 実際の天体位置の検証は実機プローブで progressed date の瞬間を
/// 採取してから行う。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/house_calculator.dart';
import 'package:horoscope/domain/calculation/natal_chart_calculator.dart';
import 'package:horoscope/domain/calculation/point_calculator.dart';
import 'package:horoscope/domain/calculation/progressed_chart_calculator.dart';
import 'package:horoscope/domain/calculation/secondary_progression_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/settings/progression_year_length.dart';

import '../support/synthetic_ephemeris_gateway.dart';

BirthData _buildBirthData() => BirthData(
  id: 'self',
  name: 'テスト',
  localWallClock: DateTime(1994, 2, 4, 20, 1),
  timeZoneId: 'Asia/Tokyo',
  placeName: 'Sendai (Miyagi)',
  latitude: 38.25,
  longitude: 140.88333333333333,
);

/// 主要 10 天体へ適当な黄経を割り当てる。
///
/// **どのユリウス日でも同じ値を返す**ので、progressed date が
/// fixture に無くても組み立てを検証できる。
SyntheticEphemerisGateway _buildGateway() => SyntheticEphemerisGateway(
  longitudes: <EphemerisBody, double>{
    EphemerisBody.sun: 10.0,
    EphemerisBody.moon: 70.0,
    EphemerisBody.mercury: 100.0,
    EphemerisBody.venus: 130.0,
    EphemerisBody.mars: 190.0,
    EphemerisBody.jupiter: 220.0,
    EphemerisBody.saturn: 250.0,
    EphemerisBody.uranus: 280.0,
    EphemerisBody.neptune: 310.0,
    EphemerisBody.pluto: 340.0,
    // ネイタルの組み立てには感受点も要る。
    EphemerisBody.trueNode: 40.0,
    EphemerisBody.meanLilith: 160.0,
    EphemerisBody.chiron: 200.0,
    EphemerisBody.ceres: 15.0,
    EphemerisBody.pallas: 45.0,
    EphemerisBody.juno: 75.0,
    EphemerisBody.vesta: 105.0,
  },
);

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late SyntheticEphemerisGateway gateway;
  late ProgressedChartCalculator calculator;
  late BirthData birthData;
  late DateTime birthUtc;
  late HoroscopeChart natal;

  final DateTime targetUtc = DateTime.utc(2026, 10, 17, 3);

  setUp(() async {
    gateway = _buildGateway();
    calculator = ProgressedChartCalculator(gateway: gateway);
    birthData = _buildBirthData();
    birthUtc = TimeZoneService.resolve(
      zoneId: birthData.timeZoneId,
      localWallClock: birthData.localWallClock,
    ).utc;
    natal = await NatalChartCalculator(
      gateway: gateway,
    ).calculate(birthData: birthData);
  });

  Future<HoroscopeChart> buildProgressed({
    DateTime? target,
    ProgressionYearLength yearLength = ProgressionYearLength.defaultLength,
  }) => calculator.calculate(
    birthData: birthData,
    birthUtc: birthUtc,
    targetUtc: target ?? targetUtc,
    natalChart: natal,
    yearLength: yearLength,
  );

  group('問い合わせる瞬間', () {
    test('progressed date の瞬間をエンジンへ問い合わせる', () async {
      gateway.positionCalls.clear();
      final progressed = await buildProgressed();

      final expected = const SecondaryProgressionCalculator().progressedDate(
        birthUtc: birthUtc,
        targetUtc: targetUtc,
      );

      expect(progressed.progressedDateTime, expected);
      expect(
        progressed.julianDay.value,
        closeTo(JulianDay.fromUtc(expected).value, 1e-9),
      );

      // **近似ではなく実際に問い合わせている。** 問い合わせた瞬間が
      // progressed date と一致していること。
      expect(gateway.positionCalls, isNotEmpty);
      for (final call in gateway.positionCalls) {
        expect(call.$1.value, closeTo(progressed.julianDay.value, 1e-9));
      }
    });

    test('対象日時ではなく progressed date を計算している', () async {
      final progressed = await buildProgressed();

      expect(progressed.targetDateTime, targetUtc);
      // 32 年の進行なので出生から 1 か月ほど。対象日時側ではない。
      expect(
        progressed.progressedDateTime!.difference(birthUtc).inDays,
        inInclusiveRange(30, 35),
      );
    });

    test('年長の方式を変えると問い合わせる瞬間が変わる', () async {
      final sidereal = await buildProgressed();
      final julian = await buildProgressed(
        yearLength: ProgressionYearLength.julianYear,
      );

      expect(
        julian.julianDay.value,
        isNot(closeTo(sidereal.julianDay.value, 1e-9)),
      );
    });

    test('対象日時を動かすと progressed date も動く', () async {
      final before = await buildProgressed();
      final after = await buildProgressed(
        target: targetUtc.add(const Duration(days: 365)),
      );

      expect(
        after.progressedDateTime!.isAfter(before.progressedDateTime!),
        isTrue,
      );
      // 1 年進めば progressed date は約 1 日進む。
      expect(
        after.progressedDateTime!
            .difference(before.progressedDateTime!)
            .inHours,
        inInclusiveRange(23, 25),
      );
    });
  });

  group('進行させる対象（D-14）', () {
    test('主要 10 天体だけを進行させる', () async {
      final progressed = await buildProgressed();

      expect(progressed.planets, hasLength(10));
      // ノード・Lilith・Part of Fortune・Chiron・小惑星は進行させない。
      expect(progressed.nodes, isEmpty);
      expect(progressed.lilith, isNull);
      expect(progressed.partOfFortune, isNull);
      expect(progressed.chiron, isNull);
      expect(progressed.asteroids, isEmpty);
      // ネイタル側には揃っている（計算を省いたのは progressed だけ）。
      expect(natal.nodes, isNotEmpty);
      expect(natal.chiron, isNotNull);
    });

    test('主要 10 天体しかエンジンへ問い合わせない', () async {
      gateway.positionCalls.clear();
      await buildProgressed();

      final bodies = gateway.positionCalls.map((call) => call.$2).toSet();
      expect(bodies, PointCalculator.majorPlanets.toSet());
    });

    test('アングルは空（進行 ASC / MC は扱わない）', () async {
      final progressed = await buildProgressed();
      expect(progressed.angles, isEmpty);
    });

    test('自分自身のハウス分割を持たない', () async {
      final progressed = await buildProgressed();

      expect(progressed.cusps, isEmpty);
      expect(progressed.hasOwnHouses, isFalse);
      // 持たないものを引こうとしたら黙って返さない。
      expect(() => progressed.cuspOf(1), throwsStateError);
      expect(natal.hasOwnHouses, isTrue);
    });
  });

  group('在室ハウスの基準（D-24）', () {
    test('ネイタルのカスプで判定する', () async {
      final progressed = await buildProgressed();
      const houses = HouseCalculator();

      expect(progressed.houseReference, ChartType.natal);
      for (final point in progressed.points) {
        expect(
          point.house,
          houses.houseOf(point.longitude, natal.cusps),
          reason: '${point.id} がネイタルのハウスで判定されていない',
        );
      }
    });

    test('ハウス番号が入っている', () async {
      // (b)「ハウスを持たせない」を選んでいたら null になる。
      final progressed = await buildProgressed();
      for (final point in progressed.points) {
        expect(point.house, inInclusiveRange(1, 12));
      }
    });
  });

  group('アスペクト', () {
    test('クロスチャートはネイタルが内側、progressed が外側', () async {
      final progressed = await buildProgressed();

      expect(progressed.crossChartAspects, isNotEmpty);
      for (final aspect in progressed.crossChartAspects) {
        expect(aspect.isCrossChart, isTrue);
        expect(aspect.from.chartType, ChartType.natal);
        expect(aspect.to.chartType, ChartType.progressed);
      }
    });

    test('同一チャート内のアスペクトも計算する', () async {
      final progressed = await buildProgressed();

      for (final aspect in progressed.aspects) {
        expect(aspect.isCrossChart, isFalse);
        expect(aspect.from.chartType, ChartType.progressed);
      }
    });

    test('オーブの既定は Progression プロファイル', () async {
      // 進行は遅いので、ネイタルと同じオーブでは常に成立してしまう。
      final progressed = await buildProgressed(target: targetUtc);
      // 合成ゲートウェイは 10° 刻みに置いてあるので、
      // セミセクスタイル（30°）が理論角度ちょうどで成立する。
      final exact = progressed.aspects.where(
        (aspect) => aspect.type == AspectType.semiSextile,
      );
      expect(exact, isNotEmpty);
      for (final aspect in exact) {
        expect(aspect.orb, closeTo(0.0, 1e-9));
      }
    });
  });

  group('受け付けない入力', () {
    test('ネイタル以外を渡すと拒否する', () async {
      final progressed = await buildProgressed();

      expect(
        () => calculator.calculate(
          birthData: birthData,
          birthUtc: birthUtc,
          targetUtc: targetUtc,
          natalChart: progressed,
        ),
        throwsArgumentError,
      );
    });

    test('別人のネイタルを渡すと拒否する', () async {
      final other = BirthData(
        id: 'other',
        name: '別の人',
        localWallClock: DateTime(1994, 2, 4, 20, 1),
        timeZoneId: 'Asia/Tokyo',
        placeName: 'Sendai (Miyagi)',
        latitude: 38.25,
        longitude: 140.88333333333333,
      );

      expect(
        () => calculator.calculate(
          birthData: other,
          birthUtc: birthUtc,
          targetUtc: targetUtc,
          natalChart: natal,
        ),
        throwsArgumentError,
      );
    });

    test('出生前の対象日時は拒否する', () async {
      expect(
        () =>
            buildProgressed(target: birthUtc.subtract(const Duration(days: 1))),
        throwsArgumentError,
      );
    });
  });
}
