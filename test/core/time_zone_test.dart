import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/julian_day.dart';
import 'package:horoscope/core/time_zone.dart';

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  group('壁時計時刻 → UTC', () {
    test('日本標準時は UTC+9', () {
      final resolved = TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: DateTime(1994, 11, 15, 17, 42),
      );
      expect(resolved.utc, DateTime.utc(1994, 11, 15, 8, 42));
      expect(resolved.offset, const Duration(hours: 9));
      expect(resolved.abbreviation, 'JST');
      expect(resolved.isAmbiguous, isFalse);
    });

    test('端末のローカル TZ に依存しない', () {
      // 同じ壁時計時刻でもゾーンが違えば別の瞬間になる。
      final tokyo = TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: DateTime(2000, 6, 1, 12),
      );
      final newYork = TimeZoneService.resolve(
        zoneId: 'America/New_York',
        localWallClock: DateTime(2000, 6, 1, 12),
      );
      expect(newYork.utc.difference(tokyo.utc), const Duration(hours: 13));
    });

    test('歴史的サマータイム（日本 1950 年）を反映する', () {
      // 1948〜1951 年の日本には夏時刻があり、UTC+10 になる期間がある。
      // 端末 TZ や固定オフセットで処理すると 1 時間ずれる。
      final summer = TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: DateTime(1950, 7, 1, 12),
      );
      expect(summer.offset, const Duration(hours: 10));

      final winter = TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: DateTime(1950, 12, 1, 12),
      );
      expect(winter.offset, const Duration(hours: 9));
    });

    test('DST 開始で存在しない時刻は曖昧として報告される', () {
      // 米国東部の 2026-03-08 02:30 は存在しない（02:00 → 03:00）。
      final resolved = TimeZoneService.resolve(
        zoneId: 'America/New_York',
        localWallClock: DateTime(2026, 3, 8, 2, 30),
      );
      expect(resolved.isAmbiguous, isTrue);
    });

    test('通常の時刻は曖昧ではない', () {
      final resolved = TimeZoneService.resolve(
        zoneId: 'America/New_York',
        localWallClock: DateTime(2026, 3, 8, 12),
      );
      expect(resolved.isAmbiguous, isFalse);
    });

    test('UTC の DateTime を壁時計として渡すと拒否される', () {
      expect(
        () => TimeZoneService.resolve(
          zoneId: 'Asia/Tokyo',
          localWallClock: DateTime.utc(2000, 1, 1),
        ),
        throwsArgumentError,
      );
    });
  });

  group('UTC → ゾーン時刻', () {
    test('日付境界をまたぐ変換', () {
      // UTC 2026-09-06 21:00 は日本では翌日 06:00。
      final zoned = TimeZoneService.toZone(
        zoneId: 'Asia/Tokyo',
        utc: DateTime.utc(2026, 9, 6, 21),
      );
      expect(zoned.year, 2026);
      expect(zoned.month, 9);
      expect(zoned.day, 7);
      expect(zoned.hour, 6);
    });

    test('往復変換が一致する', () {
      final original = DateTime(1994, 11, 15, 17, 42);
      final resolved = TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: original,
      );
      final back = TimeZoneService.toZone(
        zoneId: 'Asia/Tokyo',
        utc: resolved.utc,
      );
      expect(back.hour, original.hour);
      expect(back.minute, original.minute);
      expect(back.day, original.day);
    });
  });

  group('ゾーン ID', () {
    test('主要ゾーンが tzdata に存在する', () {
      expect(TimeZoneService.isKnownZoneId('Asia/Tokyo'), isTrue);
      expect(TimeZoneService.isKnownZoneId('America/New_York'), isTrue);
      expect(TimeZoneService.isKnownZoneId('UTC'), isTrue);
    });

    test('存在しないゾーン ID は false', () {
      expect(TimeZoneService.isKnownZoneId('Asia/Nowhere'), isFalse);
    });

    test('一覧はソート済みで十分な件数がある', () {
      final ids = TimeZoneService.availableZoneIds;
      expect(ids.length, greaterThan(300));
      expect(ids, orderedEquals(List.of(ids)..sort()));
    });
  });

  group('出生情報 → ユリウス日の一連の流れ', () {
    test('壁時計時刻から JD までがつながる', () {
      final resolved = TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: DateTime(1994, 11, 15, 17, 42),
      );
      final jd = JulianDay.fromUtc(resolved.utc);
      // 1994-11-15 08:42 UTC
      expect(jd.value, closeTo(2449671.8625, 1e-6));
    });
  });
}
