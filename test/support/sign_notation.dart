/// 黄経とサイン＋度分秒表記の相互変換。
///
/// 外部ソース（astro.com 等）は `22°45'18" Scorpio` の形で表示するため、
/// 小数の黄経をそのまま目視照合するのは現実的でない。
/// 照合のためだけに使う変換をここに閉じ込める。
///
/// 表示名は英語の内部 ID のみを扱う。日本語表示名は
/// lib/presentation/l10n/astrology_labels.dart が唯一の置き場所であり、
/// テスト支援コードに 2 つめの対応表を作らない。
/// 外部ソースの画面表記も英語なので、照合用途では英語 ID のほうが突き合わせやすい。
library;

import 'package:horoscope/core/angle.dart';

/// サインの内部 ID（黄経 0° から 30° ごと、春分点起点）。
///
/// トロピカル黄道を 30° ずつ 12 等分した**幾何学的定義**であり、
/// 流派による違いはない（astrology-reference skill より）。
const List<String> zodiacSignIds = <String>[
  'aries',
  'taurus',
  'gemini',
  'cancer',
  'leo',
  'virgo',
  'libra',
  'scorpio',
  'sagittarius',
  'capricorn',
  'aquarius',
  'pisces',
];

const int _arcsecondsPerDegree = 3600;
const int _degreesPerSign = 30;
const int _arcsecondsPerSign = _degreesPerSign * _arcsecondsPerDegree;
const int _arcsecondsPerCircle = 360 * _arcsecondsPerDegree;

/// サイン内度数の度分秒表記。
class SignPosition {
  const SignPosition({
    required this.signIndex,
    required this.degrees,
    required this.minutes,
    required this.seconds,
  });

  /// 0 = aries 〜 11 = pisces。
  final int signIndex;

  /// サイン内の度（0〜29）。
  final int degrees;
  final int minutes;
  final int seconds;

  String get signId => zodiacSignIds[signIndex];

  String get dms =>
      '$degrees°'
      "${minutes.toString().padLeft(2, '0')}'"
      '${seconds.toString().padLeft(2, '0')}"';

  @override
  String toString() => '$signId $dms';
}

/// 黄経をサイン＋度分秒へ分解する。
///
/// core の [Dms] を使わず整数秒で計算しているのは、サインと度分秒の整合を
/// 崩さないため。サイン内度数を丸めると 29°59'59.6" が 30°0'0" へ桁上げし、
/// 「scorpio 30°00'00"」という存在しない表記になる
/// （astrology-reference skill の「表示時の丸めに注意」）。
/// 先に絶対黄経を秒へ丸め、その丸めた値からサインを決めれば必ず整合する。
SignPosition toSignPosition(double longitude) {
  final totalArcseconds =
      (normalizeDegrees(longitude) * _arcsecondsPerDegree).round() %
      _arcsecondsPerCircle;
  final withinSign = totalArcseconds % _arcsecondsPerSign;
  return SignPosition(
    signIndex: totalArcseconds ~/ _arcsecondsPerSign,
    degrees: withinSign ~/ _arcsecondsPerDegree,
    minutes: (withinSign % _arcsecondsPerDegree) ~/ 60,
    seconds: withinSign % 60,
  );
}

/// サイン＋度分秒から絶対黄経へ戻す。外部ソースの転記値を数値化するのに使う。
///
/// [seconds] が null の場合は 0 として扱う。分までしか表示しないソースでは
/// 最大 30 秒の丸め幅が残るため、許容誤差側で吸収する。
double longitudeFromSign({
  required String signId,
  required int degrees,
  required int minutes,
  int? seconds,
}) {
  final signIndex = zodiacSignIds.indexOf(signId);
  if (signIndex < 0) {
    throw ArgumentError.value(signId, 'signId', '未知のサイン ID です');
  }
  if (degrees < 0 || degrees >= _degreesPerSign) {
    throw ArgumentError.value(degrees, 'degrees', 'サイン内度数は 0〜29 です');
  }
  if (minutes < 0 || minutes >= 60) {
    throw ArgumentError.value(minutes, 'minutes', '分は 0〜59 です');
  }
  if (seconds != null && (seconds < 0 || seconds >= 60)) {
    throw ArgumentError.value(seconds, 'seconds', '秒は 0〜59 です');
  }
  return normalizeDegrees(
    signIndex * _degreesPerSign +
        degrees +
        minutes / 60.0 +
        (seconds ?? 0) / 3600.0,
  );
}
