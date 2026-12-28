/// AI 出力 JSON の検証。
///
/// 期待値に天体位置の数値を書かない。**チャートの計算結果と一致するか**と、
/// スキーマから導ける性質（キーが英語である・chartType が落ちない・
/// 丸め桁数）だけを検査する。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/app_version.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/natal_chart_calculator.dart';
import 'package:horoscope/domain/calculation/progressed_chart_calculator.dart';
import 'package:horoscope/domain/calculation/transit_chart_calculator.dart';
import 'package:horoscope/domain/export/ai_export_scope.dart';
import 'package:horoscope/domain/export/chart_json_encoder.dart';
import 'package:horoscope/domain/model/aspect.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/horoscope_chart.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/calculation_settings.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';

import '../support/recorded_ephemeris_gateway.dart';
import 'natal_chart_calculator_test.dart' show buildReferenceBirthData;

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';

DateTime _referenceUtc(String key) {
  final json =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  final reference = json['reference'] as Map<String, dynamic>;
  return TimeZoneService.resolve(
    zoneId: reference['zoneId'] as String,
    localWallClock: DateTime.parse(reference[key] as String),
  ).utc;
}

DateTime _referenceTransitUtc() => _referenceUtc('transitLocal');

/// 出力時刻は固定する（`DateTime.now()` を検証に混ぜない）。
final DateTime _generatedAt = DateTime.utc(2026, 10, 15, 12, 30);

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
      targetUtc: _referenceTransitUtc(),
      natalChart: natal,
    );
  });

  ChartJsonEncoder encoderFor(
    List<HoroscopeChart> charts, {
    List<Aspect>? crossChartAspects,
    AiExportScope? scope,
  }) => ChartJsonEncoder(
    charts: charts,
    crossChartAspects: crossChartAspects ?? const <Aspect>[],
    settings: CalculationSettings.defaults(),
    scope: scope ?? AiExportScope.all(),
    engineInfo: gateway.engineInfo,
    generatedAt: _generatedAt,
  );

  Map<String, Object?> mapOf(
    List<HoroscopeChart> charts, {
    List<Aspect>? crossChartAspects,
    AiExportScope? scope,
  }) => encoderFor(
    charts,
    crossChartAspects: crossChartAspects,
    scope: scope,
  ).toMap();

  group('トップレベルの形（D-23）', () {
    test('metadata / settings / charts / crossChartAspects', () {
      final map = mapOf(<HoroscopeChart>[natal]);
      expect(
        map.keys,
        containsAll(<String>[
          'metadata',
          'settings',
          'charts',
          'crossChartAspects',
        ]),
      );
      // 単独でも配列。受け取る側が分岐しなくて済む。
      expect(map['charts'], isA<List<Object?>>());
    });

    test('charts は内側から外側の順で、先頭はネイタル', () {
      final charts =
          mapOf(<HoroscopeChart>[natal, transit])['charts'] as List<Object?>;
      expect(charts, hasLength(2));
      expect((charts[0] as Map)['chartType'], 'natal');
      expect((charts[1] as Map)['chartType'], 'transit');
    });

    test('先頭がネイタルでなければ拒否される', () {
      // 取り違えると birthData のユリウス日が出生時刻のものでなくなる。
      expect(() => mapOf(<HoroscopeChart>[transit]), throwsStateError);
    });

    test('チャートが無ければ拒否される', () {
      expect(() => mapOf(<HoroscopeChart>[]), throwsStateError);
    });

    test('クロスチャートアスペクトはトップレベルに出る', () {
      final map = mapOf(<HoroscopeChart>[
        natal,
        transit,
      ], crossChartAspects: transit.crossChartAspects);
      final cross = map['crossChartAspects'] as List<Object?>;

      expect(cross, isNotEmpty);
      expect(cross, hasLength(transit.crossChartAspects.length));
      // チャートの要素側には入れない。
      for (final chart in map['charts'] as List<Object?>) {
        expect((chart as Map).containsKey('crossChartAspects'), isFalse);
      }
    });

    test('from と to の chartType が落ちない', () {
      final cross =
          mapOf(
                <HoroscopeChart>[natal, transit],
                crossChartAspects: transit.crossChartAspects,
              )['crossChartAspects']
              as List<Object?>;

      for (final aspect in cross) {
        final map = aspect as Map<String, Object?>;
        expect((map['from'] as Map)['chartType'], 'natal');
        expect((map['to'] as Map)['chartType'], 'transit');
      }
    });
  });

  group('metadata', () {
    test('エンジン名と版数は fixture のエンジン情報から出る', () {
      final metadata =
          mapOf(<HoroscopeChart>[natal])['metadata'] as Map<String, Object?>;

      expect(metadata['calculationEngine'], gateway.engineInfo.name);
      expect(metadata['calculationEngineVersion'], gateway.engineInfo.version);
      expect(metadata['appVersion'], appVersion);
      expect(metadata['schemaVersion'], aiExportSchemaVersion);
      // **オフセット付き**（spec の決まり）。ローカル時刻のままだと
      // どの地域の時刻か読めず、ファイル名（UTC）とも食い違う。
      expect(metadata['generatedAt'], _generatedAt.toUtc().toIso8601String());
      expect(metadata['generatedAt'], endsWith('Z'));
    });
  });

  test('ローカル時刻を渡してもオフセット付きで出る', () {
    // **ここが本題。** `DateTime.now()` はローカル時刻なので、
    // そのまま書くと「2026-10-23T19:32:17」のようにオフセットの無い値になり、
    // ファイル名（UTC）とも食い違って見える。
    final local = DateTime(2026, 10, 23, 19, 32, 17);
    expect(local.isUtc, isFalse);

    final metadata =
        ChartJsonEncoder(
              charts: <HoroscopeChart>[natal],
              crossChartAspects: const <Aspect>[],
              settings: CalculationSettings.defaults(),
              scope: AiExportScope.all(),
              engineInfo: gateway.engineInfo,
              generatedAt: local,
            ).toMap()['metadata']
            as Map<String, Object?>;

    expect(metadata['generatedAt'], endsWith('Z'));
    expect(metadata['generatedAt'], local.toUtc().toIso8601String());
  });

  group('settings', () {
    test('使用した計算方式がすべて入る', () {
      final settings =
          mapOf(<HoroscopeChart>[natal])['settings'] as Map<String, Object?>;
      final defaults = CalculationSettings.defaults();

      expect(settings['houseSystem'], defaults.houseSystem.id);
      expect(settings['lunarNodeType'], defaults.lunarNodeType.id);
      expect(settings['lilithType'], defaults.lilithType.id);
      expect(
        settings['partOfFortuneFormula'],
        defaults.partOfFortuneFormula.id,
      );
      expect(settings['zodiac'], defaults.zodiac.id);
    });

    test('オーブはチャート種別ごとに出る', () {
      final settings =
          mapOf(<HoroscopeChart>[natal])['settings'] as Map<String, Object?>;
      final orbs = settings['orbProfiles'] as Map<String, Object?>;

      expect(
        orbs.keys,
        containsAll(<String>['natal', 'transit', 'progressed']),
      );
      expect(orbs['natal'], isNotEmpty);
    });

    test('progressionYearLength は設定値が入る（D-13）', () {
      // progressed を出力していなくても「どの方式で計算する設定か」は出す。
      final settings =
          mapOf(<HoroscopeChart>[natal])['settings'] as Map<String, Object?>;
      expect(
        settings['progressionYearLength'],
        CalculationSettings.defaults().progressionYearLength.id,
      );
      expect(settings['progressionYearLength'], 'siderealYear');
    });

    test('出力範囲を狭めると enabled の一覧も狭まる', () {
      final narrowed = AiExportScope(
        points: PointDisplayFilter.defaults(),
        aspects: const AspectFilter(
          enabledCategories: <AspectCategory>[AspectCategory.major],
        ),
      );
      final settings =
          mapOf(<HoroscopeChart>[natal], scope: narrowed)['settings']
              as Map<String, Object?>;

      final types = settings['enabledAspectTypes'] as List<Object?>;
      expect(types, isNotEmpty);
      expect(
        types.length,
        lessThan(
          ((mapOf(<HoroscopeChart>[natal])['settings']
                      as Map<String, Object?>)['enabledAspectTypes']
                  as List<Object?>)
              .length,
        ),
      );

      // 既定の表示では Chiron を隠すので、出力範囲も同じ形で狭まる。
      expect(settings['enabledPoints'], isNot(contains('chiron')));
      expect(settings['enabledAsteroids'], isEmpty);
    });
  });

  group('charts の各要素', () {
    Map<String, Object?> natalMap() =>
        (mapOf(<HoroscopeChart>[natal])['charts'] as List<Object?>).first
            as Map<String, Object?>;

    test('在室判定の基準が出る（D-22）', () {
      expect(natalMap()['houseReference'], 'natal');

      final charts =
          mapOf(<HoroscopeChart>[natal, transit])['charts'] as List<Object?>;
      // トランジットはネイタルのハウスで読んでいる。
      expect((charts[1] as Map)['houseReference'], 'natal');
    });

    test('出生情報は壁時計時刻と UTC の両方を出す', () {
      final data = natalMap()['birthData'] as Map<String, Object?>;

      expect(data['localDateTime'], birthData.localWallClock.toIso8601String());
      expect(data['timeZone'], birthData.timeZoneId);
      // **実際に計算へ渡した UTC**。ユリウス日から逆算すると往復の丸めで
      // 数マイクロ秒ずれる（`...T11:01:00.000010Z`）。
      final resolved = TimeZoneService.resolve(
        zoneId: birthData.timeZoneId,
        localWallClock: birthData.localWallClock,
      ).utc;
      expect(data['utcDateTime'], resolved.toIso8601String());
      expect(resolved.microsecond, 0);
      expect(data['utcDateTime'], endsWith('Z'));
      // 計算の起点はそのまま出す（角度ではないので丸めない）。
      expect(data['julianDay'], natal.julianDay.value);
    });

    test('トランジットでも出生情報のユリウス日は出生時刻のまま', () {
      final charts =
          mapOf(<HoroscopeChart>[natal, transit])['charts'] as List<Object?>;
      final data = (charts[1] as Map)['birthData'] as Map<String, Object?>;

      expect(data['julianDay'], natal.julianDay.value);
      expect(data['julianDay'], isNot(transit.julianDay.value));
      // 対象日時はチャート側に出る。
      expect(
        (charts[1] as Map)['targetDateTime'],
        transit.targetDateTime!.toIso8601String(),
      );
      expect((charts[0] as Map)['targetDateTime'], isNull);
    });

    test('感受点の位置はチャートの計算結果と一致する', () {
      final planets = natalMap()['planets'] as List<Object?>;

      expect(planets, hasLength(natal.planets.length));
      for (final entry in planets) {
        final map = entry as Map<String, Object?>;
        final point = natal.pointById(map['id'] as String)!;

        expect(map['sign'], point.sign.id);
        expect(map['house'], point.house);
        expect(map['longitude'], closeTo(point.longitude, 1e-6));
      }
    });

    test('ハウスは 12 件のカスプが出る', () {
      final houses = natalMap()['houses'] as List<Object?>;

      expect(houses, hasLength(12));
      expect((houses.first as Map)['house'], 1);
      expect(
        (houses.first as Map)['cuspLongitude'],
        closeTo(natal.cusps.first.longitude, 1e-6),
      );
    });

    test('重ねたチャートの自前のカスプは ownHouses に出る（D-27）', () {
      final charts =
          mapOf(<HoroscopeChart>[natal, transit])['charts'] as List<Object?>;
      final transitMap = charts[1] as Map<String, Object?>;

      // **`houses` と名乗ってはいけない。** 点の `house` はネイタル基準なので、
      // 同じ名前で並べると同じ番号が別のカスプを指す。
      expect(transitMap.containsKey('houses'), isFalse);
      final own = transitMap['ownHouses'] as List<Object?>;
      expect(own, hasLength(12));
      expect(
        (own.first as Map)['cuspLongitude'],
        closeTo(transit.cusps.first.longitude, 1e-6),
      );
      // 計算結果は捨てていない。トランジット自身の分割は残っている。
      expect(transit.cusps, hasLength(12));
      expect(transitMap['houseReference'], 'natal');
    });

    test('自前の分割を持たないチャートは ownHouses が空（D-14 / D-27）', () async {
      final progressed = await ProgressedChartCalculator(gateway: gateway)
          .calculate(
            birthData: birthData,
            birthUtc: natal.julianDay.toUtc(),
            targetUtc: _referenceUtc('progressedTargetLocal'),
            natalChart: natal,
          );

      final charts =
          mapOf(<HoroscopeChart>[natal, progressed])['charts'] as List<Object?>;
      final progressedMap = charts[1] as Map<String, Object?>;

      // 「キーが無い」ではなく「空」。分割を持たないことがデータとして読める。
      expect(progressedMap['ownHouses'], isEmpty);
      expect(progressedMap.containsKey('houses'), isFalse);
      expect(progressedMap['houseReference'], 'natal');
    });

    test('在室判定に使ったカスプが houses に入る（D-27）', () {
      final charts =
          mapOf(<HoroscopeChart>[natal, transit])['charts'] as List<Object?>;
      final natalMap = charts[0] as Map<String, Object?>;
      final houses = natalMap['houses'] as List<Object?>;

      // トランジットの点もこのカスプで判定してある。番号の出どころが
      // 出力の中で 1 つに決まる。
      expect(natalMap['houseReference'], 'natal');
      expect(houses, hasLength(12));
      expect(natalMap.containsKey('ownHouses'), isFalse);

      final transitSun =
          ((charts[1] as Map)['planets'] as List<Object?>).firstWhere(
                (planet) => (planet as Map)['id'] == 'sun',
              )
              as Map<String, Object?>;
      expect(transitSun['house'], transit.pointById('sun')!.house);
    });

    test('アングルは導出かどうかを持つ', () {
      final angles = natalMap()['angles'] as List<Object?>;
      final descendant = angles.firstWhere(
        (angle) => (angle as Map)['id'] == 'descendant',
      );

      expect((descendant as Map)['isDerived'], isTrue);
      expect((descendant)['kind'], 'descendant');
    });

    test('Part of Fortune は判定に使った昼夜を持つ', () {
      final partOfFortune = natalMap()['partOfFortune'] as Map<String, Object?>;

      expect(partOfFortune['formula'], natal.partOfFortune!.formula.id);
      expect(partOfFortune['isDayChart'], natal.partOfFortune!.isDayChart);
    });

    test('範囲外の天体を参照するアスペクトは出さない', () {
      // 片端だけ入っていると「位置が出力に無い点とのアスペクト」が並び、
      // 受け取った側が相手の度数を知れない（D-23 と同じ理由）。
      final narrowed = AiExportScope(
        points: PointDisplayFilter.defaults(),
        aspects: const AspectFilter(includeSensitivePointPairs: true),
      );
      final chart =
          (mapOf(<HoroscopeChart>[natal], scope: narrowed)['charts']
                      as List<Object?>)
                  .first
              as Map<String, Object?>;

      final included = <String>{
        for (final entry in chart['planets'] as List<Object?>)
          (entry as Map)['id'] as String,
        for (final entry in chart['angles'] as List<Object?>)
          (entry as Map)['id'] as String,
        for (final entry in chart['nodes'] as List<Object?>)
          (entry as Map)['id'] as String,
      };

      final aspects = chart['aspects'] as List<Object?>;
      expect(aspects, isNotEmpty);
      for (final entry in aspects) {
        final aspect = entry as Map<String, Object?>;
        expect(included, contains((aspect['from'] as Map)['pointId']));
        expect(included, contains((aspect['to'] as Map)['pointId']));
      }
      // 全件なら Chiron を含むアスペクトが出る（絞ったから消えたと分かる）。
      final all =
          (mapOf(<HoroscopeChart>[natal])['charts'] as List<Object?>).first
              as Map<String, Object?>;
      final mentionsChiron = (all['aspects'] as List<Object?>).any((entry) {
        final aspect = entry as Map<String, Object?>;
        return (aspect['from'] as Map)['pointId'] == 'chiron' ||
            (aspect['to'] as Map)['pointId'] == 'chiron';
      });
      expect(mentionsChiron, isTrue);
    });
    test('出力範囲から外した点は null / 空になる', () {
      final narrowed = AiExportScope(
        points: PointDisplayFilter.defaults(),
        aspects: AspectFilter.defaults(),
      );
      final chart =
          (mapOf(<HoroscopeChart>[natal], scope: narrowed)['charts']
                      as List<Object?>)
                  .first
              as Map<String, Object?>;

      // 既定の表示では Lilith・Chiron・小惑星を隠す。
      expect(chart['lilith'], isNull);
      expect(chart['chiron'], isNull);
      expect(chart['asteroids'], isEmpty);
      // 計算結果自体は減っていない。
      expect(natal.lilith, isNotNull);
      expect(natal.chiron, isNotNull);
      expect(natal.asteroids, isNotEmpty);
    });
  });

  group('表示フィルタと独立していること', () {
    test('既定の出力範囲は計算した全件', () {
      final chart =
          (mapOf(<HoroscopeChart>[natal])['charts'] as List<Object?>).first
              as Map<String, Object?>;

      // 円の既定（D-09 / D-10）では隠れているものも入る。
      expect(chart['lilith'], isNotNull);
      expect(chart['chiron'], isNotNull);
      expect(chart['asteroids'], hasLength(natal.asteroids.length));
      expect((chart['aspects'] as List<Object?>).length, natal.aspects.length);
    });
  });

  group('出力時の整形（D-17）', () {
    test('角度は小数 6 桁へ丸める', () {
      final planets =
          ((mapOf(<HoroscopeChart>[natal])['charts'] as List<Object?>).first
                  as Map<String, Object?>)['planets']
              as List<Object?>;

      for (final entry in planets) {
        final longitude = (entry as Map)['longitude'] as double;
        final text = longitude.toString();
        final fraction = text.contains('.') ? text.split('.').last.length : 0;
        expect(fraction, lessThanOrEqualTo(exportedAngleFractionDigits));
      }
    });

    test('丸めは出力時だけで、計算結果は元の精度のまま', () {
      final sun = natal.planets.first;
      final encoded =
          ((mapOf(<HoroscopeChart>[natal])['charts'] as List<Object?>).first
                  as Map<String, Object?>)['planets']
              as List<Object?>;
      final encodedSun = (encoded.first as Map)['longitude'] as double;

      expect(encodedSun, closeTo(sun.longitude, 1e-6));
      // 元の値は丸められていない。
      expect(sun.longitude.toStringAsFixed(9), isNot(endsWith('000')));
    });
  });

  group('JSON 文字列', () {
    test('そのまま jsonDecode できる', () {
      final text = encoderFor(<HoroscopeChart>[
        natal,
        transit,
      ], crossChartAspects: transit.crossChartAspects).toJsonString();

      final decoded = jsonDecode(text) as Map<String, dynamic>;
      expect(decoded['charts'], hasLength(2));
      // 人が読める整形（そのまま AI へ貼るため）。
      expect(text, contains('\n'));
    });

    test('キーと値に日本語が含まれない（氏名と地名を除く）', () {
      final map = mapOf(<HoroscopeChart>[
        natal,
        transit,
      ], crossChartAspects: transit.crossChartAspects);

      // 氏名・地名は利用者の入力なので対象外。
      final charts = map['charts'] as List<Object?>;
      for (final chart in charts) {
        (chart as Map).remove('birthData');
      }

      final japanese = RegExp(r'[぀-ゟ゠-ヿ一-鿿]');
      expect(japanese.hasMatch(jsonEncode(map)), isFalse);
    });
  });
}
