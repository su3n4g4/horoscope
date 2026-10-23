/// fixture（実機プローブの実測値）と外部ソースの転記値を突き合わせる。
///
/// これは「同じ条件で繰り返し確認できる仕組み」の中核。
/// 一度 astro.com 等と目視照合したら、その結果を test/external/*.json に
/// 転記しておくことで、以後は `flutter test` が毎回自動で再照合する。
///
/// なぜ必要か:
/// fixture は Swiss Ephemeris 自身の出力なので、fixture に対するテストは
/// 「前回と同じか」しか検証できない。初回採取時に呼び出し方を間違えていれば
/// その間違いごと固定される。外部ソースとの一致だけが、それを検出できる。
///
/// 検出できる取り違えの例:
///  - 視位置／幾何学的位置のフラグ
///  - 地心／地平座標
///  - トロピカル／サイデリアル
///  - UT と ET（ΔT）の混同
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';

import '../support/external_reference.dart';
import '../support/recorded_ephemeris_gateway.dart';
import '../support/sign_notation.dart';

const String _fixturePath = 'test/fixtures/reference_ephemeris.json';
const String _externalDirectory = 'test/external';

/// 許容誤差の上限（分）。
///
/// astro.com は分までしか表示しないため、表示丸めだけで最大 0.5' ずれる。
/// 1' あれば表示丸めと転記を吸収できる。
///
/// これを 2' より広げてはいけない理由: 1994 年の ΔT は約 60 秒で、
/// 月はその間に約 0.5' 進む。つまり UT と ET を取り違えた場合の誤差が
/// ちょうどこの桁に出る。許容誤差を広げると、検出したい系統誤差そのものを
/// 隠してしまう（月が最も敏感な指標になる）。
/// 広げる必要が生じたら、理由を説明して承認を得ること。
const double _maxAllowedToleranceArcminutes = 2.0;

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  final fixtureJson =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  final fixtureReference = fixtureJson['reference'] as Map<String, dynamic>;
  final fixtureEngineVersion =
      (fixtureJson['engine'] as Map<String, dynamic>)['version'] as String;

  // 手で編集するファイルなので、読み込み失敗はテスト失敗として報告する。
  // main() の中で例外を投げるとテスト収集自体が壊れ、原因が分かりにくくなる。
  List<ExternalReference> references = const <ExternalReference>[];
  Object? loadError;
  try {
    references = ExternalReference.loadAll(_externalDirectory);
  } on Object catch (error) {
    loadError = error;
  }

  test('外部照合ファイルが読める', () {
    expect(
      loadError,
      isNull,
      reason: '$_externalDirectory の JSON を読めませんでした: $loadError',
    );
  });

  test('外部照合ファイルが 1 件以上ある', () {
    expect(
      references,
      isNotEmpty,
      reason:
          '$_externalDirectory に外部ソースの転記ファイルがありません。'
          'docs/external-verification.md を参照してください。',
    );
  });

  test('照合状況を報告する', () {
    final lines = <String>[];
    for (final reference in references) {
      final verified = reference.bodies.map((o) => o.body).toSet();
      final pending = EphemerisBody.values
          .where((body) => !verified.contains(body))
          .map((body) => body.id)
          .toList();
      lines.add(
        '[外部照合] ${reference.sourceName} (${reference.sourceKind.id}): '
        '天体 ${verified.length}/${EphemerisBody.values.length}・'
        'アングル ${reference.angles.length}/${ExternalAngle.values.length} 件転記済み'
        '${pending.isEmpty ? '' : ' / 未照合: ${pending.join(', ')}'}',
      );
    }
    final hasIndependent = references.any(
      (reference) =>
          reference.sourceKind == ExternalSourceKind.independent &&
          reference.hasObservations,
    );
    if (!hasIndependent) {
      lines.add(
        '[外部照合] 独立系統（JPL Horizons 等）の照合記録がありません。'
        'astro.com は Swiss Ephemeris 自体を使うため、'
        '天体暦そのものの検証にはならない点に注意。',
      );
    }
    // ignore: avoid_print
    print(lines.join('\n'));
  });

  if (loadError != null) return;

  for (final reference in references) {
    group(reference.sourceName, () {
      late RecordedEphemerisGateway gateway;
      late JulianDay natalJd;

      setUp(() {
        gateway = RecordedEphemerisGateway.fromFile(_fixturePath);
        natalJd = JulianDay.fromUtc(
          TimeZoneService.resolve(
            zoneId: reference.conditions.zoneId,
            localWallClock: reference.conditions.natalLocalWallClock,
          ).utc,
        );
      });

      test('許容誤差が上限以内である', () {
        expect(
          reference.toleranceArcminutes,
          greaterThan(0.0),
          reason: '${reference.filePath}: 許容誤差は正の値である必要があります',
        );
        expect(
          reference.toleranceArcminutes,
          lessThanOrEqualTo(_maxAllowedToleranceArcminutes),
          reason:
              '${reference.filePath}: 許容誤差 '
              "${reference.toleranceArcminutes}' は上限 "
              "$_maxAllowedToleranceArcminutes' を超えています。"
              'これ以上広げると検出したい系統誤差を隠します。',
        );
      });

      test('照合条件が fixture の基準チャートと一致する', () {
        expect(
          reference.conditions.zoneId,
          fixtureReference['zoneId'],
          reason: '照合したタイムゾーンが fixture と違います',
        );
        expect(
          reference.conditions.latitude,
          closeTo((fixtureReference['latitude'] as num).toDouble(), 1e-9),
          reason: '照合した緯度が fixture と違います',
        );
        expect(
          reference.conditions.longitude,
          closeTo((fixtureReference['longitude'] as num).toDouble(), 1e-9),
          reason: '照合した経度が fixture と違います',
        );
        expect(
          natalJd.value,
          closeTo((fixtureReference['natalJulianDay'] as num).toDouble(), 1e-9),
          reason:
              '照合した日時が fixture の基準チャートと一致しません。'
              '基準チャートを変えたなら、外部ソースとの照合もやり直してください。',
        );
      });

      test('照合時のエンジン版数が fixture と一致する', () {
        if (!reference.hasObservations) {
          // まだ何も転記されていないファイルには、照合したエンジン版数が存在しない。
          expect(reference.verifiedAgainstEngineVersion, isNull);
          return;
        }
        expect(
          reference.verifiedAgainstEngineVersion,
          fixtureEngineVersion,
          reason:
              '照合時のエンジン版数 '
              '(${reference.verifiedAgainstEngineVersion}) と '
              'fixture のエンジン版数 ($fixtureEngineVersion) が違います。'
              'エンジンが変わったので外部ソースとの照合をやり直してください。',
        );
      });

      for (final observation in reference.bodies) {
        test('${observation.body.id} が外部ソースと一致する', () async {
          final recorded = await gateway.position(natalJd, observation.body);
          final allowed =
              reference.toleranceArcminutes +
              observation.roundingSlackArcminutes;
          final differenceArcminutes =
              separationDegrees(recorded.longitude, observation.longitude) *
              60.0;

          expect(
            differenceArcminutes,
            lessThanOrEqualTo(allowed),
            reason:
                '${observation.body.id}: '
                'fixture=${toSignPosition(recorded.longitude)} '
                '(${recorded.longitude}°) / '
                '外部=$observation '
                "(${observation.longitude}°) / "
                "差=${differenceArcminutes.toStringAsFixed(2)}' "
                "(許容 ${allowed.toStringAsFixed(2)}')",
          );

          final retrograde = observation.retrograde;
          if (retrograde != null) {
            expect(
              recorded.isRetrograde,
              retrograde,
              reason: '${observation.body.id} の逆行状態が外部ソースと違います',
            );
          }
        });
      }

      for (final observation in reference.angles) {
        test('${observation.angle.id} が外部ソースと一致する', () async {
          final houses = await gateway.houses(
            natalJd,
            latitude: reference.conditions.latitude,
            longitude: reference.conditions.longitude,
            system: reference.conditions.houseSystem,
          );
          final recorded = switch (observation.angle) {
            ExternalAngle.ascendant => houses.ascendant,
            ExternalAngle.midheaven => houses.midheaven,
            ExternalAngle.vertex => houses.vertex,
          };
          final allowed =
              reference.toleranceArcminutes +
              observation.roundingSlackArcminutes;
          final differenceArcminutes =
              separationDegrees(recorded, observation.longitude) * 60.0;

          expect(
            differenceArcminutes,
            lessThanOrEqualTo(allowed),
            reason:
                '${observation.angle.id}: '
                'fixture=${toSignPosition(recorded)} ($recorded°) / '
                '外部=$observation (${observation.longitude}°) / '
                "差=${differenceArcminutes.toStringAsFixed(2)}' "
                "(許容 ${allowed.toStringAsFixed(2)}')",
          );
        });
      }
    });
  }
}
