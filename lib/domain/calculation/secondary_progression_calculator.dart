/// セカンダリー・プログレスの progressed date を求める。
///
/// **占星術的な技法で、天文計算ではない。** 基本則は
/// 「出生後 1 日 = 人生 1 年」（`astrology-reference` skill）。
///
/// ```
/// 経過年数        = (対象日時 - 出生日時) / 1 年の長さ
/// progressed date = 出生日時 + 経過年数 日
/// ```
///
/// 1 年を何日とするかは [ProgressionYearLength]（`D-13`、既定は恒星年）。
///
/// **ここでは日時だけを求める。** 天体位置はこの日時に対して改めて
/// エンジンへ問い合わせる（`SecondaryProgressionChartCalculator` の仕事）。
/// 「1 年に約 13° 進む」といった近似で Progressed Moon を済ませない。
library;

import '../../core/julian_day.dart';
import '../settings/progression_year_length.dart';

class SecondaryProgressionCalculator {
  const SecondaryProgressionCalculator();

  /// [targetUtc] 時点の progressed date（UTC）。
  ///
  /// [birthUtc] は出生時刻を UTC 化したもの（`TimeZoneService.resolve`）。
  /// どちらも **UTC 固定**。端末のローカル時刻をこの層へ持ち込まない。
  ///
  /// [targetUtc] が出生前の場合は [ArgumentError]。出生前へ進行させる
  /// **コンバース（逆行）プログレッションは別の技法**で、扱う範囲を
  /// 決めていない。黙って値を返すと別技法の結果と見分けがつかない。
  DateTime progressedDate({
    required DateTime birthUtc,
    required DateTime targetUtc,
    ProgressionYearLength yearLength = ProgressionYearLength.defaultLength,
  }) {
    _requireUtc(birthUtc, 'birthUtc');
    _requireUtc(targetUtc, 'targetUtc');

    final elapsed = targetUtc.difference(birthUtc);
    if (elapsed.isNegative) {
      throw ArgumentError.value(
        targetUtc,
        'targetUtc',
        '出生時刻より前の日時は扱いません（コンバースは別の技法）',
      );
    }

    // 経過年数。日数へ直してから年長で割る。
    final elapsedDays = elapsed.inMicroseconds / Duration.microsecondsPerDay;
    final elapsedYears = elapsedDays / yearLength.days;

    // その年数を「日数」として出生時刻へ足す。これが基本則そのもの。
    // マイクロ秒へ落として足す（Duration が整数しか持てないため）。
    return birthUtc.add(
      Duration(
        microseconds: (elapsedYears * Duration.microsecondsPerDay).round(),
      ),
    );
  }

  /// [progressedDate] のユリウス日。
  ///
  /// 計算エンジンへ渡す時刻は必ず [JulianDay] を経由する（CLAUDE.md）。
  JulianDay progressedJulianDay({
    required DateTime birthUtc,
    required DateTime targetUtc,
    ProgressionYearLength yearLength = ProgressionYearLength.defaultLength,
  }) => JulianDay.fromUtc(
    progressedDate(
      birthUtc: birthUtc,
      targetUtc: targetUtc,
      yearLength: yearLength,
    ),
  );

  static void _requireUtc(DateTime value, String name) {
    if (!value.isUtc) {
      throw ArgumentError.value(value, name, 'UTC の DateTime である必要があります');
    }
  }
}
