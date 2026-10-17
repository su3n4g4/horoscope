/// ユリウス日（Julian Day）。
///
/// Swiss Ephemeris に渡す時刻表現を、エンジン非依存な純 Dart で保持する。
/// これにより「時刻計算のテスト」を実機なしで回せる。
library;

/// UT（世界時）基準のユリウス日。
///
/// 天文計算エンジンへの入力は常にこの型を経由させ、
/// `DateTime` を直接渡さないことで「ローカル時刻を誤って渡す」事故を防ぐ。
class JulianDay implements Comparable<JulianDay> {
  const JulianDay(this.value);

  /// UTC の [DateTime] から生成する。
  ///
  /// [utc] は `isUtc == true` である必要がある。
  factory JulianDay.fromUtc(DateTime utc) {
    if (!utc.isUtc) {
      throw ArgumentError.value(utc, 'utc', 'UTC の DateTime である必要があります');
    }
    final jdn = _gregorianToJulianDayNumber(utc.year, utc.month, utc.day);
    final dayFraction =
        (utc.hour - 12) / 24.0 +
        utc.minute / 1440.0 +
        utc.second / 86400.0 +
        utc.millisecond / 86400000.0 +
        utc.microsecond / 86400000000.0;
    return JulianDay(jdn + dayFraction);
  }

  /// J2000.0 元期（2000-01-01 12:00 TT、UT 近似）。
  static const JulianDay j2000 = JulianDay(2451545.0);

  final double value;

  /// UTC の [DateTime] に戻す。マイクロ秒単位に丸められる。
  DateTime toUtc() {
    // 0.5 を足して「正午起点」を「真夜中起点」へ移す。
    final shifted = value + 0.5;
    final jdn = shifted.floor();
    final dayFraction = shifted - jdn;

    final ymd = _julianDayNumberToGregorian(jdn);
    final microsecondsOfDay = (dayFraction * 86400000000).round();
    return DateTime.utc(
      ymd.$1,
      ymd.$2,
      ymd.$3,
    ).add(Duration(microseconds: microsecondsOfDay));
  }

  /// 日単位で加算した新しいユリウス日。
  JulianDay addDays(double days) => JulianDay(value + days);

  /// [other] との差（日）。
  double differenceInDays(JulianDay other) => value - other.value;

  @override
  int compareTo(JulianDay other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) => other is JulianDay && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'JD $value';
}

/// グレゴリオ暦の年月日 → ユリウス通日（正午基準の整数部）。
///
/// MVP はグレゴリオ暦のみを扱う。1582-10-15 より前のユリウス暦日付は
/// 対象外（現代の出生日を扱う個人用途のため）。
int _gregorianToJulianDayNumber(int year, int month, int day) {
  final a = (14 - month) ~/ 12;
  final y = year + 4800 - a;
  final m = month + 12 * a - 3;
  return day +
      (153 * m + 2) ~/ 5 +
      365 * y +
      y ~/ 4 -
      y ~/ 100 +
      y ~/ 400 -
      32045;
}

/// ユリウス通日 → グレゴリオ暦の (年, 月, 日)。
(int, int, int) _julianDayNumberToGregorian(int jdn) {
  final a = jdn + 32044;
  final b = (4 * a + 3) ~/ 146097;
  final c = a - (146097 * b) ~/ 4;
  final d = (4 * c + 3) ~/ 1461;
  final e = c - (1461 * d) ~/ 4;
  final m = (5 * e + 2) ~/ 153;

  final day = e - (153 * m + 2) ~/ 5 + 1;
  final month = m + 3 - 12 * (m ~/ 10);
  final year = 100 * b + d - 4800 + m ~/ 10;
  return (year, month, day);
}
