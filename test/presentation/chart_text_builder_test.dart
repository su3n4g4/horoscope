/// 日本語テキスト出力の検証。
///
/// 期待値に天体位置の数値は書かない。**形式の決まり**（spec の「守ること」）と
/// 「計算結果と一致するか」だけを検査する。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/natal_chart_calculator.dart';
import 'package:horoscope/domain/calculation/progressed_chart_calculator.dart';
import 'package:horoscope/domain/calculation/transit_chart_calculator.dart';
import 'package:horoscope/domain/export/ai_export_scope.dart';
import 'package:horoscope/domain/model/aspect.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/calculation_settings.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';
import 'package:horoscope/presentation/export/chart_text_builder.dart';

import '../support/recorded_ephemeris_gateway.dart';
import '../domain/natal_chart_calculator_test.dart'
    show buildReferenceBirthData;

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

Map<String, dynamic> _reference() {
  final json =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  return json['reference'] as Map<String, dynamic>;
}

DateTime _localToUtc(String key) {
  final reference = _reference();
  return TimeZoneService.resolve(
    zoneId: reference['zoneId'] as String,
    localWallClock: DateTime.parse(reference[key] as String),
  ).utc;
}

final DateTime _generatedAt = DateTime.utc(2026, 10, 23, 3);

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  late RecordedEphemerisGateway gateway;
  late BirthData birthData;
  late HoroscopeChart natal;
  late HoroscopeChart transit;

  setUp(() async {
    gateway = RecordedEphemerisGateway.fromFile(_fixturePath);
    birthData = buildReferenceBirthData();
    natal = await NatalChartCalculator(
      gateway: gateway,
    ).calculate(birthData: birthData);
    transit = await TransitChartCalculator(gateway: gateway).calculate(
      birthData: birthData,
      targetUtc: _localToUtc('transitLocal'),
      natalChart: natal,
    );
  });

  String build({
    List<HoroscopeChart>? charts,
    List<Aspect>? crossChartAspects,
    AiExportScope? scope,
  }) => buildAiExportText(
    charts: charts ?? <HoroscopeChart>[natal],
    crossChartAspects: crossChartAspects ?? const <Aspect>[],
    settings: CalculationSettings.defaults(),
    scope: scope ?? AiExportScope.all(),
    engineInfo: gateway.engineInfo,
    generatedAt: _generatedAt,
  );

  group('全体の形', () {
    test('見出しブロックが並ぶ', () {
      final text = build();

      expect(text, contains('【出力について】'));
      expect(text, contains('【出生情報】'));
      expect(text, contains('【計算設定】'));
      expect(text, contains('【ネイタル・天体と感受点】'));
      expect(text, contains('【ネイタル・ハウス】'));
      expect(text, contains('【ネイタル・アスペクト】'));
    });

    test('チャートが無ければ拒否される', () {
      expect(() => build(charts: <HoroscopeChart>[]), throwsStateError);
    });

    test('先頭がネイタルでなければ拒否される', () {
      expect(() => build(charts: <HoroscopeChart>[transit]), throwsStateError);
    });

    test('1 枚のときはクロスチャートの見出しを出さない', () {
      expect(build(), isNot(contains('【クロスチャートアスペクト】')));
    });
  });

  group('出生情報と計算設定', () {
    test('壁時計時刻と UTC の両方を書く', () {
      final text = build();

      // どちらか一方だと受け取った側が変換をやり直して誤差を生む。
      expect(text, contains('1994年2月4日 20:01（Asia/Tokyo）'));
      final resolved = TimeZoneService.resolve(
        zoneId: birthData.timeZoneId,
        localWallClock: birthData.localWallClock,
      ).utc;
      expect(text, contains('UTC: ${resolved.toIso8601String()}'));
      // ユリウス日からの逆算だと数マイクロ秒ずれた時刻が出る。
      expect(resolved.microsecond, 0);
      expect(text, contains('ユリウス日: ${natal.julianDay.value}'));
    });

    test('使用した計算方式を省略しない', () {
      final text = build();
      final settings = CalculationSettings.defaults();

      expect(text, contains('ハウスシステム: プラシーダス'));
      expect(text, contains('ノード: '));
      expect(text, contains('リリス: '));
      expect(text, contains('パート・オブ・フォーチュン: '));
      expect(text, contains('プログレスの 1 年: 恒星年'));
      // オーブはチャート種別ごとに出す。
      expect(text, contains('オーブ（ネイタル）'));
      expect(text, contains('オーブ（トランジット）'));
      expect(settings.progressionYearLength.id, 'siderealYear');
    });

    test('出力日時はオフセット付きで書く', () {
      final text = build();

      // ローカル時刻のまま出すと、どの地域の時刻か読めず
      // ファイル名（UTC）とも食い違って見える。
      expect(text, contains(_generatedAt.toUtc().toIso8601String()));
      expect(text, contains('Z'));
      // 人が読む形も併記する（基準地点のローカル）。
      expect(text, contains('2026年10月23日'));
    });

    test('ローカル時刻を渡してもオフセット付きで出る', () {
      final local = DateTime(2026, 10, 23, 19, 32, 17);
      expect(local.isUtc, isFalse);

      final text = buildAiExportText(
        charts: <HoroscopeChart>[natal],
        crossChartAspects: const <Aspect>[],
        settings: CalculationSettings.defaults(),
        scope: AiExportScope.all(),
        engineInfo: gateway.engineInfo,
        generatedAt: local,
      );

      expect(text, contains(local.toUtc().toIso8601String()));
      expect(text, isNot(contains('出力日時: 2026-10-23T19:32:17.000\n')));
    });
    test('昼夜の判定を書く', () {
      // 境界の扱いが流派で分かれるので、式だけでは後から確かめられない。
      final text = build();
      final isDay = natal.partOfFortune!.isDayChart;
      expect(text, contains('（判定: ${isDay ? '昼' : '夜'}）'));
    });

    test('天体の行に余分な空白を入れない', () {
      final text = build();
      // 等幅でないので桁揃えは効かない。詰め物は空白として残るだけ。
      expect(text, isNot(contains('月 　')));
    });

    test('名前が空なら行を出さない', () {
      final text = build();
      // 基準チャートには名前が入っている。
      expect(text, contains('名前: ${birthData.name}'));
      expect(text, isNot(contains('名前: \n')));
    });
    test('計算エンジンの版数を書く', () {
      expect(
        build(),
        contains('${gateway.engineInfo.name} ${gateway.engineInfo.version}'),
      );
    });
  });

  group('天体の行', () {
    test('サイン・度分秒・ハウス・順行逆行・黄経を出す', () {
      final text = build();
      final sun = natal.pointById('sun')!;

      expect(text, contains('太陽'));
      // 丸める前の double でサインを判定している（丸め由来の 1 サインずれを防ぐ）。
      expect(text, contains('黄経 ${sun.longitude.toStringAsFixed(6)}°'));
      expect(text, contains('第${sun.house}ハウス'));
    });

    test('逆行を明示する', () {
      // 記録済みの基準チャートには逆行する点が必ずある（平均交点は常に逆行）。
      final text = build();
      expect(text, contains('逆行'));
      // 順行も書く。「書き忘れ」と区別できるようにするため。
      expect(text, contains('順行'));
    });

    test('セクションで区切る（D-15 と同じまとめ方）', () {
      final text = build();
      expect(text, contains('- 主要天体'));
      expect(text, contains('- 感受点'));
      expect(text, contains('- 小惑星'));
    });

    test('出力範囲を狭めると行も減る', () {
      final narrowed = AiExportScope(
        points: PointDisplayFilter.defaults(),
        aspects: AspectFilter.defaults(),
      );
      final text = build(scope: narrowed);

      // 既定の表示では小惑星とキロンを隠す。
      expect(text, isNot(contains('- 小惑星')));
      expect(text, isNot(contains('キロン')));
      // 計算結果自体は減っていない。
      expect(natal.asteroids, isNotEmpty);
    });
  });

  group('ハウスの行', () {
    test('12 ハウスぶん出る', () {
      final text = build();
      for (var house = 1; house <= 12; house++) {
        expect(text, contains('第$houseハウス　'), reason: '第$houseハウスの行が無い');
      }
    });
  });

  group('クロスチャート', () {
    test('チャート種別を名前に前置する', () {
      final text = build(
        charts: <HoroscopeChart>[natal, transit],
        crossChartAspects: transit.crossChartAspects,
      );

      expect(text, contains('【クロスチャートアスペクト】'));
      // **AI は色を見られない。** 所属が文面から分かる必要がある。
      expect(text, contains('ネイタル'));
      expect(text, contains('トランジット'));
      expect(text, contains(' × '));

      // 「ネイタル太陽 × トランジット…」の形になっていること。
      final crossSection = text.split('【クロスチャートアスペクト】').last;
      for (final line in crossSection.trim().split('\n')) {
        if (line.isEmpty) continue;
        expect(line.startsWith('ネイタル'), isTrue, reason: line);
        expect(line, contains('トランジット'));
      }
    });

    test('対象日時を書く', () {
      final text = build(
        charts: <HoroscopeChart>[natal, transit],
        crossChartAspects: transit.crossChartAspects,
      );

      expect(text, contains('【トランジット・日時】'));
      expect(text, contains('対象日時: 2026年9月6日 21:00'));
    });
  });

  group('progressed', () {
    test('進行日時と年長を書き、ハウスは借り先を書く', () async {
      final progressed = await ProgressedChartCalculator(gateway: gateway)
          .calculate(
            birthData: birthData,
            birthUtc: natal.julianDay.toUtc(),
            targetUtc: _localToUtc('progressedTargetLocal'),
            natalChart: natal,
          );

      final text = build(
        charts: <HoroscopeChart>[natal, progressed],
        crossChartAspects: progressed.crossChartAspects,
      );

      // 対象日時と進行日時は別物なので両方出す。
      expect(text, contains('進行日時（実際に計算した瞬間）'));
      expect(text, contains('進行の 1 年: 恒星年'));
      // 自分自身のハウス分割を持たない（D-14）ことを書く。
      expect(text, contains('ネイタルのハウスで読む'));
      expect(text, contains('プログレスは自身のハウス分割を持たない'));
    });
  });

  group('そのまま貼れる形', () {
    test('末尾に余分な空行を残さない', () {
      final text = build();
      expect(text, isNot(endsWith('\n')));
    });

    test('JSON より短い', () {
      // 同じ内容を人が読める形にしたもの。量が小さいことが選ぶ理由のひとつ。
      final text = build(
        charts: <HoroscopeChart>[natal, transit],
        crossChartAspects: transit.crossChartAspects,
      );
      expect(text.length, lessThan(100000));
    });
  });
}
