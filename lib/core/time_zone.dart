/// タイムゾーン変換。
///
/// 端末のローカルタイムゾーンではなく、出生地の IANA タイムゾーンで
/// 壁時計時刻 → UTC を解決する。日本の 1948〜1951 年のサマータイムのような
/// 歴史的オフセットも tzdata に基づいて正しく扱われる。
library;

import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// 壁時計時刻の解決結果。
///
/// DST の切替時に「存在しない時刻」「2 回存在する時刻」が生じうるため、
/// 変換結果と一緒に曖昧さの有無を返す。
class ResolvedInstant {
  const ResolvedInstant({
    required this.utc,
    required this.zoneId,
    required this.offset,
    required this.abbreviation,
    required this.isAmbiguous,
  });

  /// 解決された UTC 時刻。
  final DateTime utc;

  /// 使用した IANA タイムゾーン ID。例: `Asia/Tokyo`
  final String zoneId;

  /// UTC からのオフセット。
  final Duration offset;

  /// タイムゾーン略称。例: `JST`
  final String abbreviation;

  /// 入力した壁時計時刻が DST 切替により一意に定まらない可能性がある場合 true。
  ///
  /// MVP では警告表示のみに用い、自動補正はしない。
  final bool isAmbiguous;
}

/// tzdata へのアクセスを 1 箇所に閉じ込めるサービス。
class TimeZoneService {
  TimeZoneService._();

  static bool _initialized = false;

  /// tzdata を読み込む。多重呼び出しは安全。
  ///
  /// テストからも同じ関数を呼べるよう、Flutter に依存しない実装にしている。
  static void ensureInitialized() {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    _initialized = true;
  }

  /// 利用可能な IANA タイムゾーン ID の一覧（ソート済み）。
  static List<String> get availableZoneIds {
    ensureInitialized();
    final ids = tz.timeZoneDatabase.locations.keys.toList()..sort();
    return ids;
  }

  /// [zoneId] が tzdata に存在するか。
  static bool isKnownZoneId(String zoneId) {
    ensureInitialized();
    return tz.timeZoneDatabase.locations.containsKey(zoneId);
  }

  /// 出生地の壁時計時刻を UTC へ変換する。
  ///
  /// [localWallClock] はタイムゾーン情報を持たない「見たままの時刻」として扱う。
  /// `isUtc` が true の DateTime を渡すのは誤用なので拒否する。
  static ResolvedInstant resolve({
    required String zoneId,
    required DateTime localWallClock,
  }) {
    ensureInitialized();
    if (localWallClock.isUtc) {
      throw ArgumentError.value(
        localWallClock,
        'localWallClock',
        '壁時計時刻として扱うため isUtc は false である必要があります',
      );
    }
    final location = tz.getLocation(zoneId);
    final zoned = tz.TZDateTime(
      location,
      localWallClock.year,
      localWallClock.month,
      localWallClock.day,
      localWallClock.hour,
      localWallClock.minute,
      localWallClock.second,
      localWallClock.millisecond,
      localWallClock.microsecond,
    );

    return ResolvedInstant(
      utc: zoned.toUtc(),
      zoneId: zoneId,
      offset: Duration(milliseconds: zoned.timeZoneOffset.inMilliseconds),
      abbreviation: zoned.timeZoneName,
      isAmbiguous: _isAmbiguous(location, zoned, localWallClock),
    );
  }

  /// UTC を [zoneId] のローカル時刻へ変換する。
  static tz.TZDateTime toZone({
    required String zoneId,
    required DateTime utc,
  }) {
    ensureInitialized();
    if (!utc.isUtc) {
      throw ArgumentError.value(utc, 'utc', 'UTC の DateTime である必要があります');
    }
    return tz.TZDateTime.from(utc, tz.getLocation(zoneId));
  }

  /// 往復変換で元の壁時計時刻に戻らない場合、DST 境界にかかっているとみなす。
  static bool _isAmbiguous(
    tz.Location location,
    tz.TZDateTime zoned,
    DateTime wallClock,
  ) {
    final roundTrip = tz.TZDateTime.from(zoned.toUtc(), location);
    return roundTrip.year != wallClock.year ||
        roundTrip.month != wallClock.month ||
        roundTrip.day != wallClock.day ||
        roundTrip.hour != wallClock.hour ||
        roundTrip.minute != wallClock.minute;
  }
}
