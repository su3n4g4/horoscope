/// progressed date の算出の検証。
///
/// **天体位置は出てこない。** ここで検証するのは
/// 「出生後 1 日 = 人生 1 年」という換算則そのもので、純粋な日時演算。
/// 期待値は年長の定義から導けるものだけを書く。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/secondary_progression_calculator.dart';
import 'package:horoscope/domain/settings/progression_year_length.dart';

/// 基準チャートの出生時刻（1994-02-04 20:01 JST）を UTC 化したもの。
DateTime _birthUtc() => TimeZoneService.resolve(
  zoneId: 'Asia/Tokyo',
  localWallClock: DateTime(1994, 2, 4, 20, 1),
).utc;

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  const calculator = SecondaryProgressionCalculator();

  group('換算則', () {
    test('出生時刻そのものでは progressed date も出生時刻', () {
      final birth = _birthUtc();
      expect(
        calculator.progressedDate(birthUtc: birth, targetUtc: birth),
        birth,
      );
    });

    test('1 年の長さぶん経つと出生時刻 + 1 日', () {
      // 「出生後 1 日 = 人生 1 年」の定義そのもの。
      final birth = _birthUtc();
      for (final yearLength in ProgressionYearLength.values) {
        final target = birth.add(
          Duration(
            microseconds: (yearLength.days * Duration.microsecondsPerDay)
                .round(),
          ),
        );

        final progressed = calculator.progressedDate(
          birthUtc: birth,
          targetUtc: target,
          yearLength: yearLength,
        );

        expect(
          progressed.difference(birth).inMicroseconds,
          closeTo(Duration.microsecondsPerDay, 1000),
          reason: '${yearLength.id} で 1 年 = 1 日になっていない',
        );
      }
    });

    test('n 年ぶん経つと出生時刻 + n 日', () {
      final birth = _birthUtc();
      const years = 32;
      final yearLength = ProgressionYearLength.siderealYear;
      final target = birth.add(
        Duration(
          microseconds: (yearLength.days * years * Duration.microsecondsPerDay)
              .round(),
        ),
      );

      final progressed = calculator.progressedDate(
        birthUtc: birth,
        targetUtc: target,
        yearLength: yearLength,
      );

      expect(
        progressed.difference(birth).inMicroseconds /
            Duration.microsecondsPerDay,
        closeTo(years, 1e-6),
      );
    });

    test('経過が線形', () {
      // 2 倍の期間なら進行も 2 倍。技法の定義が比例であることの確認。
      final birth = _birthUtc();
      final half = calculator.progressedDate(
        birthUtc: birth,
        targetUtc: birth.add(const Duration(days: 5000)),
      );
      final full = calculator.progressedDate(
        birthUtc: birth,
        targetUtc: birth.add(const Duration(days: 10000)),
      );

      expect(
        full.difference(birth).inMicroseconds,
        closeTo(half.difference(birth).inMicroseconds * 2, 1000),
      );
    });
  });

  group('年長の方式（D-13）', () {
    test('既定は恒星年', () {
      expect(
        ProgressionYearLength.defaultLength,
        ProgressionYearLength.siderealYear,
      );
    });

    test('方式を変えると progressed date が変わる', () {
      final birth = _birthUtc();
      final target = DateTime.utc(2026, 10, 16, 12);

      final dates = <ProgressionYearLength, DateTime>{
        for (final yearLength in ProgressionYearLength.values)
          yearLength: calculator.progressedDate(
            birthUtc: birth,
            targetUtc: target,
            yearLength: yearLength,
          ),
      };

      // 3 方式すべて異なる。同じなら設定が効いていない。
      expect(
        dates.values.toSet(),
        hasLength(ProgressionYearLength.values.length),
      );
    });

    test('1 年が短い方式ほど進行が速い', () {
      // 経過年数 = 経過日数 / 1 年の長さ。分母が小さいほど年数が大きい。
      final birth = _birthUtc();
      final target = DateTime.utc(2026, 10, 16, 12);

      DateTime progressedWith(ProgressionYearLength yearLength) =>
          calculator.progressedDate(
            birthUtc: birth,
            targetUtc: target,
            yearLength: yearLength,
          );

      // トロピカル年 < ユリウス年 < 恒星年（日数）。
      expect(
        ProgressionYearLength.tropicalYear.days,
        lessThan(ProgressionYearLength.julianYear.days),
      );
      expect(
        ProgressionYearLength.julianYear.days,
        lessThan(ProgressionYearLength.siderealYear.days),
      );

      expect(
        progressedWith(
          ProgressionYearLength.tropicalYear,
        ).isAfter(progressedWith(ProgressionYearLength.julianYear)),
        isTrue,
      );
      expect(
        progressedWith(
          ProgressionYearLength.julianYear,
        ).isAfter(progressedWith(ProgressionYearLength.siderealYear)),
        isTrue,
      );
    });

    test('方式による差は 32 年の進行で分の桁', () {
      // **`astrology-reference` skill の「数十年の進行で数時間程度」とは
      // 桁が合わない。** 式から導くと、経過日数 × (1/L1 - 1/L2) なので
      // 32 年（経過 11942 日）で 1〜2 分。skill の記述は過大と思われる。
      // 記述に合わせて式をいじらず、式から導ける値を固定する。
      final birth = _birthUtc();
      final target = DateTime.utc(2026, 10, 16, 12);

      DateTime progressedWith(ProgressionYearLength yearLength) =>
          calculator.progressedDate(
            birthUtc: birth,
            targetUtc: target,
            yearLength: yearLength,
          );

      final sidereal = progressedWith(ProgressionYearLength.siderealYear);
      final tropical = progressedWith(ProgressionYearLength.tropicalYear);
      final julian = progressedWith(ProgressionYearLength.julianYear);

      // 恒星年とトロピカル年の差が最大（年長の差が最大だから）。
      expect(
        tropical.difference(sidereal).inSeconds.abs(),
        inInclusiveRange(100, 120),
      );
      expect(
        julian.difference(sidereal).inSeconds.abs(),
        inInclusiveRange(40, 60),
      );
      // 1 時間には届かない。
      expect(tropical.difference(sidereal).inMinutes.abs(), lessThan(60));
    });

    test('内部 ID は英語で、ID から引ける', () {
      for (final yearLength in ProgressionYearLength.values) {
        expect(yearLength.id, matches(RegExp(r'^[a-zA-Z]+$')));
        expect(ProgressionYearLength.fromId(yearLength.id), yearLength);
      }
      expect(
        () => ProgressionYearLength.fromId('solarYear'),
        throwsArgumentError,
      );
    });
  });

  group('受け付けない入力', () {
    test('ローカル時刻の DateTime は拒否する', () {
      // 端末のタイムゾーンでずれた瞬間を黙って計算しない。
      expect(
        () => calculator.progressedDate(
          birthUtc: DateTime(1994, 2, 4, 20, 1),
          targetUtc: DateTime.utc(2026, 10, 16),
        ),
        throwsArgumentError,
      );
      expect(
        () => calculator.progressedDate(
          birthUtc: _birthUtc(),
          targetUtc: DateTime(2026, 10, 16),
        ),
        throwsArgumentError,
      );
    });

    test('出生前の日時は拒否する', () {
      // コンバース（逆行）プログレッションは別の技法。
      expect(
        () => calculator.progressedDate(
          birthUtc: _birthUtc(),
          targetUtc: _birthUtc().subtract(const Duration(days: 1)),
        ),
        throwsArgumentError,
      );
    });
  });

  group('エンジンへ渡す形', () {
    test('ユリウス日は progressed date のもの', () {
      final birth = _birthUtc();
      final target = DateTime.utc(2026, 10, 16, 12);

      final date = calculator.progressedDate(
        birthUtc: birth,
        targetUtc: target,
      );
      final julianDay = calculator.progressedJulianDay(
        birthUtc: birth,
        targetUtc: target,
      );

      expect(julianDay.value, closeTo(JulianDay.fromUtc(date).value, 1e-9));
      // 対象日時ではなく progressed date の瞬間を指している。
      expect(
        julianDay.value,
        isNot(closeTo(JulianDay.fromUtc(target).value, 1.0)),
      );
    });

    test('progressed date は出生時刻の近くに来る', () {
      // 32 年の進行なら出生から 32 日ほど。対象日時側ではない。
      final birth = _birthUtc();
      final date = calculator.progressedDate(
        birthUtc: birth,
        targetUtc: DateTime.utc(2026, 10, 16, 12),
      );

      expect(date.difference(birth).inDays, inInclusiveRange(30, 35));
    });
  });
}
