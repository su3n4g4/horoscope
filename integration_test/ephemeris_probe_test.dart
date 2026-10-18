/// 実機で Swiss Ephemeris を動かし、実測値を採取・検証するプローブ。
///
/// 目的は 2 つ。
///  1. エンジンが実機で正しく初期化され、天体暦ファイルが本当に読めているかの検証
///  2. ホスト側テスト用 fixture（test/fixtures/reference_ephemeris.json）の生成
///
/// 実行方法:
///   flutter test integration_test/ephemeris_probe_test.dart
/// （Android 実機またはエミュレータを接続した状態で実行する）
///
/// 出力された JSON をフィクスチャ開始／終了マーカーの間から取り出し、
/// test/fixtures/reference_ephemeris.json に保存する。
///
/// 加えて、外部ソース（astro.com 等）と目視照合するための一覧を
/// COMPARISON_BEGIN / COMPARISON_END の間に出力する。
/// 照合手順は docs/external-verification.md を参照。
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/secondary_progression_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_gateway.dart';
import 'package:horoscope/domain/settings/house_system.dart';
import 'package:horoscope/domain/settings/progression_year_length.dart';
import 'package:horoscope/infrastructure/ephemeris/sweph_ephemeris_gateway.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/sign_notation.dart';

/// 基準となる出生情報。fixture のキーを安定させるため固定値を使う。
///
/// 緯度経度は astro.com の表記（38n15 / 140e53）をそのまま度分で書く。
/// 十進に丸めた値を書くと外部ソースとの照合でわずかな差が出るため、
/// 分を 60 で割る式のまま保持する。
const String referenceZoneId = 'Asia/Tokyo';
const double referenceLatitude = 38.0 + 15.0 / 60.0;
const double referenceLongitude = 140.0 + 53.0 / 60.0;

/// fixture を標準出力から切り出すためのマーカー。
const String fixtureBeginMarker = 'FIXTURE_BEGIN';
const String fixtureEndMarker = 'FIXTURE_END';

/// 外部ソース照合用の一覧を切り出すためのマーカー。
const String comparisonBeginMarker = 'COMPARISON_BEGIN';
const String comparisonEndMarker = 'COMPARISON_END';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  TimeZoneService.ensureInitialized();

  final gateway = SwephEphemerisGateway();

  final natalJd = JulianDay.fromUtc(
    TimeZoneService.resolve(
      zoneId: referenceZoneId,
      localWallClock: DateTime(1994, 2, 4, 20, 1),
    ).utc,
  );
  final birthUtc = TimeZoneService.resolve(
    zoneId: referenceZoneId,
    localWallClock: DateTime(1994, 2, 4, 20, 1),
  ).utc;
  final transitUtc = TimeZoneService.resolve(
    zoneId: referenceZoneId,
    localWallClock: DateTime(2026, 9, 6, 21, 0),
  ).utc;
  final transitJd = JulianDay.fromUtc(transitUtc);

  // **progressed の瞬間は対象日時から導出する。** 日付を書き写さない。
  // 対象日時は基準トランジットと同じ瞬間に固定する（「現在」を使うと
  // 採り直すたびに別の瞬間になり、fixture が安定しない）。
  const progressedYearLength = ProgressionYearLength.siderealYear;
  final progressedJd = const SecondaryProgressionCalculator()
      .progressedJulianDay(
        birthUtc: birthUtc,
        targetUtc: transitUtc,
        yearLength: progressedYearLength,
      );

  setUpAll(() async {
    await gateway.initialize();
  });

  test('エンジンが初期化され版数を返す', () {
    final info = gateway.engineInfo;
    expect(info.name, 'Swiss Ephemeris');
    expect(info.version, isNotEmpty);
    expect(info.ephemerisFiles, contains('seas_18.se1'));
  });

  test('主要 10 天体が計算できる', () async {
    const planets = [
      EphemerisBody.sun,
      EphemerisBody.moon,
      EphemerisBody.mercury,
      EphemerisBody.venus,
      EphemerisBody.mars,
      EphemerisBody.jupiter,
      EphemerisBody.saturn,
      EphemerisBody.uranus,
      EphemerisBody.neptune,
      EphemerisBody.pluto,
    ];
    final positions = await gateway.positions(natalJd, planets);

    expect(positions.length, planets.length);
    for (final entry in positions.entries) {
      expect(
        entry.value.longitude,
        inInclusiveRange(0.0, 360.0),
        reason: '${entry.key.id} の黄経が範囲外',
      );
    }
  });

  test('太陽は 2 月上旬に水瓶座にある（天文学的事実による検証）', () async {
    final sun = await gateway.position(natalJd, EphemerisBody.sun);
    // 水瓶座は黄経 300°〜330°。
    expect(sun.longitude, inInclusiveRange(300.0, 330.0));
    // 太陽の見かけの黄経速度はおよそ 1°/日。
    expect(sun.longitudeSpeedPerDay, inInclusiveRange(0.95, 1.02));
    expect(sun.isRetrograde, isFalse);
  });

  test('月の黄経速度が現実的な範囲にある', () async {
    final moon = await gateway.position(natalJd, EphemerisBody.moon);
    // 月は 1 日あたり約 11.8°〜15.4° 進む。逆行しない。
    expect(moon.longitudeSpeedPerDay, inInclusiveRange(11.0, 15.5));
  });

  test('天体暦ファイルが実際に読めている（小惑星・キロンが計算できる）', () async {
    // 天体暦ファイルの読み込みに失敗すると Moshier 近似へフォールバックし、
    // 小惑星とキロンだけが計算不能になる。ここが通ることが実データ利用の証拠。
    const bodies = [
      EphemerisBody.chiron,
      EphemerisBody.ceres,
      EphemerisBody.pallas,
      EphemerisBody.juno,
      EphemerisBody.vesta,
    ];
    final positions = await gateway.positions(natalJd, bodies);
    for (final body in bodies) {
      expect(positions[body], isNotNull, reason: '${body.id} が計算できない');
      expect(positions[body]!.longitude, inInclusiveRange(0.0, 360.0));
    }
  });

  test('トゥルーノードとミーンノードは近いが一致しない', () async {
    final positions = await gateway.positions(natalJd, [
      EphemerisBody.trueNode,
      EphemerisBody.meanNode,
    ]);
    final trueNode = positions[EphemerisBody.trueNode]!.longitude;
    final meanNode = positions[EphemerisBody.meanNode]!.longitude;

    expect(separationDegrees(trueNode, meanNode), lessThan(2.0));
    expect(trueNode, isNot(closeTo(meanNode, 1e-9)));
    // 月の平均交点は常に逆行する（天文学的事実）。
    expect(positions[EphemerisBody.meanNode]!.isRetrograde, isTrue);
  });

  test('ミーン Lilith とオスキュレーティング Lilith は別の値になる', () async {
    final positions = await gateway.positions(natalJd, [
      EphemerisBody.meanLilith,
      EphemerisBody.osculatingLilith,
    ]);
    final mean = positions[EphemerisBody.meanLilith]!.longitude;
    final oscu = positions[EphemerisBody.osculatingLilith]!.longitude;
    // 両者は最大 30° 程度ずれる。同値なら切替が機能していない。
    expect(separationDegrees(mean, oscu), greaterThan(0.001));
  });

  test('ハウスとアングルの整合性', () async {
    final houses = await gateway.houses(
      natalJd,
      latitude: referenceLatitude,
      longitude: referenceLongitude,
      system: HouseSystem.placidus,
    );

    expect(houses.cusps.length, 12);
    // 第 1 ハウスのカスプは ASC に一致する。
    expect(
      separationDegrees(houses.cuspOf(1), houses.ascendant),
      lessThan(1e-6),
    );
    // 第 10 ハウスのカスプは MC に一致する。
    expect(
      separationDegrees(houses.cuspOf(10), houses.midheaven),
      lessThan(1e-6),
    );
    // 対向ハウスは 180° 離れる。
    for (var house = 1; house <= 6; house++) {
      expect(
        separationDegrees(houses.cuspOf(house), houses.cuspOf(house + 6)),
        closeTo(180.0, 1e-6),
        reason: '第 $house ハウスと第 ${house + 6} ハウスが対向していない',
      );
    }
    // Vertex は ASC とは別の点。
    expect(
      separationDegrees(houses.vertex, houses.ascendant),
      greaterThan(1.0),
    );
  });

  test('ハウスシステムを変えると結果が変わる', () async {
    final placidus = await gateway.houses(
      natalJd,
      latitude: referenceLatitude,
      longitude: referenceLongitude,
      system: HouseSystem.placidus,
    );
    final wholeSign = await gateway.houses(
      natalJd,
      latitude: referenceLatitude,
      longitude: referenceLongitude,
      system: HouseSystem.wholeSign,
    );

    // ASC は方式に依存しない。
    expect(placidus.ascendant, closeTo(wholeSign.ascendant, 1e-9));
    // ホールサインの第 1 ハウスカスプはサインの先頭（0°）になる。
    expect(wholeSign.cuspOf(1) % 30.0, closeTo(0.0, 1e-6));
    // 中間ハウスは方式で異なる。
    expect(
      separationDegrees(placidus.cuspOf(11), wholeSign.cuspOf(11)),
      greaterThan(0.001),
    );
  });

  test('外部ソース照合用の一覧を出力する', () async {
    // fixture は小数の黄経なので、astro.com 等の画面表記（`22°45'18" Scorpio`）と
    // 目視で突き合わせるのが難しい。サイン＋度分秒に整形した表を別に出す。
    // ここで出した値を test/external/*.json へ転記しておくと、
    // 以後は flutter test が毎回自動で再照合する。
    final positions = await gateway.positions(natalJd, EphemerisBody.values);
    final houses = await gateway.houses(
      natalJd,
      latitude: referenceLatitude,
      longitude: referenceLongitude,
      system: HouseSystem.placidus,
    );

    final lines = <String>[
      '# 基準チャート $referenceZoneId '
          '${referenceLatitude}N ${referenceLongitude}E',
      '# natal 1994-02-04T20:01:00 (local wall clock) / JD ${natalJd.value}',
      '# engine ${gateway.engineInfo.name} ${gateway.engineInfo.version}',
      '#',
      '# body / point        sign  d°mm\'ss"      decimal longitude   retro',
    ];

    for (final body in EphemerisBody.values) {
      final position = positions[body]!;
      lines.add(
        '${body.id.padRight(20)}'
        '${toSignPosition(position.longitude).toString().padRight(26)}'
        '${position.longitude.toStringAsFixed(6).padLeft(12)}   '
        '${position.isRetrograde ? 'R' : '-'}',
      );
    }

    // ASC / MC / Vertex はハウス方式に依存しないので照合に使える。
    // 中間カスプは方式依存なので、照合するなら方式を揃える必要がある。
    for (final entry in <(String, double)>[
      ('ascendant', houses.ascendant),
      ('midheaven', houses.midheaven),
      ('vertex', houses.vertex),
    ]) {
      lines.add(
        '${entry.$1.padRight(20)}'
        '${toSignPosition(entry.$2).toString().padRight(26)}'
        '${entry.$2.toStringAsFixed(6).padLeft(12)}   -',
      );
    }

    // ignore: avoid_print
    print(comparisonBeginMarker);
    // ignore: avoid_print
    print(lines.join('\n'));
    // ignore: avoid_print
    print(comparisonEndMarker);

    expect(lines.length, EphemerisBody.values.length + 8);
  });

  test('progressed date は出生の約 1 か月後に来る（換算則の確認）', () {
    // 出生後 1 日 = 人生 1 年。32.7 年の進行なので出生から 32〜33 日後。
    // 対象日時（2026 年）側ではないことを実機でも確かめる。
    final elapsedDays = progressedJd.value - natalJd.value;
    expect(elapsedDays, inInclusiveRange(32.0, 33.0));
    expect(progressedJd.value, lessThan(transitJd.value));
  });

  test('fixture を出力する', () async {
    const allBodies = EphemerisBody.values;
    final positionRows = <Map<String, dynamic>>[];
    final houseRows = <Map<String, dynamic>>[];

    // progressed は主要 10 天体しか進行させない（`D-14`）が、
    // 採取は全件にしておく。あとで対象を広げたときに
    // 「記録に無い」で止まらないため。
    for (final jd in [natalJd, transitJd, progressedJd]) {
      for (final body in allBodies) {
        final position = await gateway.position(jd, body);
        positionRows.add({
          'julianDay': jd.value,
          'body': body.id,
          'zodiac': Zodiac.tropical.id,
          'longitude': position.longitude,
          'latitude': position.latitude,
          'distanceAu': position.distanceAu,
          'longitudeSpeed': position.longitudeSpeedPerDay,
          'latitudeSpeed': position.latitudeSpeedPerDay,
          'distanceSpeed': position.distanceSpeedPerDay,
        });
      }
      // **progressed のハウスは採らない。** 自分自身のハウス分割を
      // 行わないと決めてある（`D-14`）。在室判定はネイタルのカスプ（`D-24`）。
      if (jd == progressedJd) continue;
      for (final system in [
        HouseSystem.placidus,
        HouseSystem.wholeSign,
        HouseSystem.equal,
      ]) {
        final houses = await gateway.houses(
          jd,
          latitude: referenceLatitude,
          longitude: referenceLongitude,
          system: system,
        );
        houseRows.add({
          'julianDay': jd.value,
          'latitude': referenceLatitude,
          'longitude': referenceLongitude,
          'system': system.id,
          'zodiac': Zodiac.tropical.id,
          'cusps': houses.cusps,
          'ascendant': houses.ascendant,
          'midheaven': houses.midheaven,
          'armc': houses.armc,
          'vertex': houses.vertex,
          'equatorialAscendant': houses.equatorialAscendant,
        });
      }
    }

    final fixture = <String, dynamic>{
      'engine': {
        'name': gateway.engineInfo.name,
        'version': gateway.engineInfo.version,
        'ephemerisFiles': gateway.engineInfo.ephemerisFiles,
      },
      'reference': {
        'zoneId': referenceZoneId,
        'latitude': referenceLatitude,
        'longitude': referenceLongitude,
        'natalLocal': '1994-02-04T20:01:00',
        'transitLocal': '2026-09-06T21:00:00',
        'natalJulianDay': natalJd.value,
        'transitJulianDay': transitJd.value,
        // progressed の対象日時は基準トランジットと同じ瞬間。
        'progressedTargetLocal': '2026-09-06T21:00:00',
        'progressedYearLength': progressedYearLength.id,
        'progressedJulianDay': progressedJd.value,
      },
      'positions': positionRows,
      'houses': houseRows,
    };

    // ignore: avoid_print
    print(fixtureBeginMarker);
    // ignore: avoid_print
    print(const JsonEncoder.withIndent('  ').convert(fixture));
    // ignore: avoid_print
    print(fixtureEndMarker);

    expect(positionRows.length, allBodies.length * 3);
    expect(houseRows.length, 6);
  });
}
