import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/julian_day.dart';

void main() {
  group('JulianDay.fromUtc', () {
    test('J2000.0 元期', () {
      final jd = JulianDay.fromUtc(DateTime.utc(2000, 1, 1, 12));
      expect(jd.value, closeTo(2451545.0, 1e-9));
    });

    test('Unix 元期', () {
      final jd = JulianDay.fromUtc(DateTime.utc(1970, 1, 1));
      expect(jd.value, closeTo(2440587.5, 1e-9));
    });

    test('真夜中は .5 で終わる', () {
      final jd = JulianDay.fromUtc(DateTime.utc(2026, 9, 6));
      expect(jd.value - jd.value.floor(), closeTo(0.5, 1e-9));
    });

    test('分・秒が日の端数に反映される', () {
      final jd = JulianDay.fromUtc(DateTime.utc(2000, 1, 1, 18));
      expect(jd.value, closeTo(2451545.25, 1e-9));
    });

    test('うるう年の 2 月 29 日を扱える', () {
      final jd = JulianDay.fromUtc(DateTime.utc(2024, 2, 29, 12));
      final next = JulianDay.fromUtc(DateTime.utc(2024, 3, 1, 12));
      expect(next.value - jd.value, closeTo(1.0, 1e-9));
    });

    test('100 年うるう年規則（1900 年は平年）', () {
      final feb28 = JulianDay.fromUtc(DateTime.utc(1900, 2, 28, 12));
      final mar1 = JulianDay.fromUtc(DateTime.utc(1900, 3, 1, 12));
      expect(mar1.value - feb28.value, closeTo(1.0, 1e-9));
    });

    test('400 年うるう年規則（2000 年は閏年）', () {
      final feb28 = JulianDay.fromUtc(DateTime.utc(2000, 2, 28, 12));
      final mar1 = JulianDay.fromUtc(DateTime.utc(2000, 3, 1, 12));
      expect(mar1.value - feb28.value, closeTo(2.0, 1e-9));
    });

    test('UTC でない DateTime は拒否される', () {
      expect(
        () => JulianDay.fromUtc(DateTime(2000, 1, 1, 12)),
        throwsArgumentError,
      );
    });
  });

  group('JulianDay.toUtc', () {
    test('往復変換で元に戻る', () {
      final samples = <DateTime>[
        DateTime.utc(1994, 11, 15, 8, 42),
        DateTime.utc(2000, 1, 1, 12),
        DateTime.utc(2026, 9, 6, 21, 0),
        DateTime.utc(1900, 1, 1),
        DateTime.utc(2399, 12, 31, 23, 59, 59),
      ];
      for (final sample in samples) {
        final roundTrip = JulianDay.fromUtc(sample).toUtc();
        expect(
          roundTrip.difference(sample).inMilliseconds.abs(),
          lessThanOrEqualTo(1),
          reason: '$sample -> $roundTrip',
        );
      }
    });

    test('日付境界をまたいでも正しい日付になる', () {
      // JD の日は正午起点なので、真夜中前後で日付がずれやすい。
      final justBefore = DateTime.utc(2026, 9, 6, 23, 59, 59);
      final justAfter = DateTime.utc(2026, 9, 7, 0, 0, 1);
      expect(JulianDay.fromUtc(justBefore).toUtc().day, 6);
      expect(JulianDay.fromUtc(justAfter).toUtc().day, 7);
    });

    test('J2000.0 を DateTime に戻せる', () {
      expect(JulianDay.j2000.toUtc(), DateTime.utc(2000, 1, 1, 12));
    });
  });

  group('日数演算', () {
    test('addDays は端数日も扱える', () {
      expect(JulianDay.j2000.addDays(0.5).value, closeTo(2451545.5, 1e-9));
    });

    test('differenceInDays', () {
      final a = JulianDay.fromUtc(DateTime.utc(2000, 1, 2, 12));
      expect(a.differenceInDays(JulianDay.j2000), closeTo(1.0, 1e-9));
    });

    test('同じ値は等価とみなされる', () {
      expect(const JulianDay(2451545.0), JulianDay.j2000);
    });
  });
}
