/// progressed チャートを**実測値**で検証する。
///
/// `progressed_chart_calculator_test.dart` は組み立ての形（何を進行させるか・
/// 在室判定の基準・クロスの向き）を合成ゲートウェイで見ている。
/// こちらは fixture に記録した**実機の Swiss Ephemeris の戻り値**を再生して、
/// 「progressed date の瞬間を実際に引けているか」を見る。
///
/// 期待値に天体位置の数値は書かない。fixture の値との一致と、
/// 天文学的事実から導ける関係だけを検査する。
///
/// fixture の progressed の瞬間は**対象日時を基準トランジットに固定**して
/// 採ってある（`reference.progressedTargetLocal`）。「現在」を使うと
/// 採り直すたびに別の瞬間になるため。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/natal_chart_calculator.dart';
import 'package:horoscope/domain/calculation/progressed_chart_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/settings/progression_year_length.dart';

import '../support/recorded_ephemeris_gateway.dart';
import 'natal_chart_calculator_test.dart' show buildReferenceBirthData;

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

Map<String, dynamic> _reference() {
  final json =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  return json['reference'] as Map<String, dynamic>;
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late RecordedEphemerisGateway gateway;
  late ProgressedChartCalculator calculator;
  late BirthData birthData;
  late DateTime birthUtc;
  late DateTime targetUtc;
  late ProgressionYearLength yearLength;
  late HoroscopeChart natal;

  setUp(() async {
    final reference = _reference();
    gateway = RecordedEphemerisGateway.fromFile(_fixturePath);
    calculator = ProgressedChartCalculator(gateway: gateway);
    birthData = buildReferenceBirthData();
    birthUtc = TimeZoneService.resolve(
      zoneId: reference['zoneId'] as String,
      localWallClock: DateTime.parse(reference['natalLocal'] as String),
    ).utc;
    // 採取時に使った対象日時と年長をそのまま使う。
    targetUtc = TimeZoneService.resolve(
      zoneId: reference['zoneId'] as String,
      localWallClock: DateTime.parse(
        reference['progressedTargetLocal'] as String,
      ),
    ).utc;
    yearLength = ProgressionYearLength.fromId(
      reference['progressedYearLength'] as String,
    );
    natal = await NatalChartCalculator(gateway: gateway).calculate(
      birthData: birthData,
    );
  });

  Future<HoroscopeChart> buildProgressed() => calculator.calculate(
    birthData: birthData,
    birthUtc: birthUtc,
    targetUtc: targetUtc,
    natalChart: natal,
    yearLength: yearLength,
  );

  group('記録した瞬間を引けている', () {
    test('progressed date のユリウス日が fixture と一致する', () async {
      // ここがずれると fixture を引けず例外になる。一致＝換算則が
      // 実機の採取時と同じ答えを出しているということ。
      final progressed = await buildProgressed();

      expect(
        progressed.julianDay.value,
        closeTo(_reference()['progressedJulianDay'] as double, 1e-9),
      );
    });

    test('主要 10 天体が実測値で埋まる', () async {
      final progressed = await buildProgressed();

      expect(progressed.planets, hasLength(10));
      for (final planet in progressed.planets) {
        expect(planet.longitude, inInclusiveRange(0.0, 360.0));
      }
    });

    test('ネイタルとは別の瞬間の位置になる', () async {
      final progressed = await buildProgressed();

      // 出生から約 33 日。太陽は 1°/日 なので 30° 以上動いている。
      final natalSun = natal.planetOf(EphemerisBody.sun)!;
      final progressedSun = progressed.planetOf(EphemerisBody.sun)!;
      expect(
        progressedSun.longitude,
        isNot(closeTo(natalSun.longitude, 1e-6)),
      );
    });

    test('太陽の進みが約 1°/日（天文学的事実による検証）', () async {
      final progressed = await buildProgressed();
      final elapsedDays = progressed.julianDay.value - natal.julianDay.value;
      final natalSun = natal.planetOf(EphemerisBody.sun)!;
      final progressedSun = progressed.planetOf(EphemerisBody.sun)!;

      var moved = progressedSun.longitude - natalSun.longitude;
      if (moved < 0) moved += 360.0;

      // 32〜33 日で 31〜34° 程度。記憶ではなく速度から導ける範囲。
      expect(moved / elapsedDays, inInclusiveRange(0.95, 1.05));
    });

    test('月の進みが 11〜15.5°/日の範囲に収まる', () async {
      final progressed = await buildProgressed();
      final progressedMoon = progressed.planetOf(EphemerisBody.moon)!;

      // 近似式で済ませていれば、この速度は fixture の実測値と合わない。
      expect(
        progressedMoon.longitudeSpeedPerDay,
        inInclusiveRange(11.0, 15.5),
      );
    });
  });

  group('年長の方式', () {
    test('fixture に記録された方式は恒星年（D-13）', () {
      expect(yearLength, ProgressionYearLength.siderealYear);
    });

    test('別の方式では fixture を引けない', () async {
      // 方式を変えると progressed date が変わり、記録に無い瞬間になる。
      // **近似値を黙って返さない**設計の確認でもある。
      expect(
        () => calculator.calculate(
          birthData: birthData,
          birthUtc: birthUtc,
          targetUtc: targetUtc,
          natalChart: natal,
          yearLength: ProgressionYearLength.julianYear,
        ),
        throwsA(isA<Object>()),
      );
    });
  });

  group('在室ハウスとアスペクト（実測値で）', () {
    test('ネイタルのハウスで判定されている（D-24）', () async {
      final progressed = await buildProgressed();

      expect(progressed.houseReference, ChartType.natal);
      expect(progressed.cusps, isEmpty);
      for (final point in progressed.points) {
        expect(point.house, inInclusiveRange(1, 12));
      }
    });

    test('ネイタルとのクロスチャートアスペクトが成立する', () async {
      final progressed = await buildProgressed();

      // 実測値なので「必ず何件」とは言えないが、progressed の太陽は
      // ネイタルの太陽から 30° 強しか離れていないため、
      // セミセクスタイル（30°）付近の組み合わせが必ず出る。
      expect(progressed.crossChartAspects, isNotEmpty);
      for (final aspect in progressed.crossChartAspects) {
        expect(aspect.from.chartType, ChartType.natal);
        expect(aspect.to.chartType, ChartType.progressed);
      }
    });
  });
}
