/// BirthData の検証。
///
/// 期待値は定義から導けるものだけを書く。唯一の実時刻である
/// 「20:01 JST = 11:01 UTC」は固定オフセット +9 時間であり、
/// 外部照合（test/external/astro_com_reference.json）でも確認済み。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/model/birth_data.dart';

/// 基準チャートと同じ出生情報。fixture・外部照合と揃えてある。
BirthData buildReference() => BirthData(
      id: 'self',
      name: 'りょうこ',
      localWallClock: DateTime(1994, 2, 4, 20, 1),
      timeZoneId: 'Asia/Tokyo',
      placeName: 'Sendai (Miyagi)',
      latitude: 38.25,
      longitude: 140.88333333333333,
    );

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  group('生成', () {
    test('基準チャートの出生情報を組み立てられる', () {
      final data = buildReference();
      expect(data.id, 'self');
      expect(data.timeZoneId, 'Asia/Tokyo');
      expect(data.localWallClock.isUtc, isFalse);
      expect(data.latitude, 38.25);
    });

    test('名前と地名は空でもよい', () {
      expect(
        () => buildReference().copyWith(name: '', placeName: ''),
        returnsNormally,
      );
    });
  });

  group('検証', () {
    test('UTC の DateTime は拒否される', () {
      expect(
        () => BirthData(
          id: 'self',
          name: '',
          localWallClock: DateTime.utc(1994, 2, 4, 11, 1),
          timeZoneId: 'Asia/Tokyo',
          placeName: '',
          latitude: 38.25,
          longitude: 140.88333333333333,
        ),
        throwsArgumentError,
      );
    });

    test('id は空にできない', () {
      expect(() => buildReference().copyWith(id: ''), throwsArgumentError);
    });

    test('timeZoneId は空にできない', () {
      expect(
        () => buildReference().copyWith(timeZoneId: ''),
        throwsArgumentError,
      );
    });

    test('緯度は -90〜90、境界は許容する', () {
      expect(() => buildReference().copyWith(latitude: 90.0), returnsNormally);
      expect(() => buildReference().copyWith(latitude: -90.0), returnsNormally);
      expect(
        () => buildReference().copyWith(latitude: 90.1),
        throwsArgumentError,
      );
      expect(
        () => buildReference().copyWith(latitude: -90.1),
        throwsArgumentError,
      );
      expect(
        () => buildReference().copyWith(latitude: double.nan),
        throwsArgumentError,
      );
    });

    test('経度は -180〜180、境界は許容する', () {
      // 180° は日付変更線上の有効な経度なので弾かない。
      expect(() => buildReference().copyWith(longitude: 180.0), returnsNormally);
      expect(
        () => buildReference().copyWith(longitude: -180.0),
        returnsNormally,
      );
      expect(
        () => buildReference().copyWith(longitude: 180.1),
        throwsArgumentError,
      );
      expect(
        () => buildReference().copyWith(longitude: double.infinity),
        throwsArgumentError,
      );
    });

    test('存在しないタイムゾーン ID は生成時には落ちない（解決時に落ちる）', () {
      // モデルは tzdata を知らない。形だけ検査し、実在の判定は解決時に行う。
      final data = buildReference().copyWith(timeZoneId: 'Asia/Atlantis');
      expect(data.timeZoneId, 'Asia/Atlantis');
      expect(
        () => TimeZoneService.resolve(
          zoneId: data.timeZoneId,
          localWallClock: data.localWallClock,
        ),
        throwsA(isA<Object>()),
      );
    });
  });

  group('壁時計時刻の解決', () {
    test('出生地のタイムゾーンで UTC 化できる', () {
      final data = buildReference();
      final resolved = TimeZoneService.resolve(
        zoneId: data.timeZoneId,
        localWallClock: data.localWallClock,
      );

      // JST は UTC+9。20:01 JST = 11:01 UTC。
      expect(resolved.utc, DateTime.utc(1994, 2, 4, 11, 1));
      expect(resolved.offset, const Duration(hours: 9));
      expect(resolved.isAmbiguous, isFalse);
    });

    test('端末のローカルタイムゾーンに依存しない', () {
      // 同じ壁時計時刻でも zoneId が違えば別の UTC になる。
      final data = buildReference();
      final tokyo = TimeZoneService.resolve(
        zoneId: 'Asia/Tokyo',
        localWallClock: data.localWallClock,
      );
      final utcZone = TimeZoneService.resolve(
        zoneId: 'UTC',
        localWallClock: data.localWallClock,
      );

      expect(tokyo.utc, isNot(utcZone.utc));
      expect(utcZone.utc.difference(tokyo.utc), const Duration(hours: 9));
    });
  });

  group('copyWith', () {
    test('指定したフィールドだけ変わる', () {
      final original = buildReference();
      final renamed = original.copyWith(name: '別の人');

      expect(renamed.name, '別の人');
      expect(renamed.id, original.id);
      expect(renamed.localWallClock, original.localWallClock);
      expect(renamed.latitude, original.latitude);
    });

    test('複数件を並べられる（D-03 の構造）', () {
      final me = buildReference();
      final other = me.copyWith(id: 'other', name: 'その他の人物');
      final list = <BirthData>[me, other];

      expect(list.map((data) => data.id).toSet(), {'self', 'other'});
    });
  });

  group('等価性', () {
    test('全フィールドが同じなら等しい', () {
      expect(buildReference(), buildReference());
      expect(buildReference().hashCode, buildReference().hashCode);
    });

    test('id が違えば等しくない', () {
      expect(buildReference(), isNot(buildReference().copyWith(id: 'other')));
    });

    test('壁時計時刻が 1 分違えば等しくない', () {
      final shifted = buildReference().copyWith(
        localWallClock: DateTime(1994, 2, 4, 20, 2),
      );
      expect(buildReference(), isNot(shifted));
    });
  });
}
