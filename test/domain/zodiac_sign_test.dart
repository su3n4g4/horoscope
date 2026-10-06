/// ZodiacSign の検証。
///
/// サイン境界はトロピカル黄道を 12 等分した幾何学的定義なので、
/// 期待値を定義から直接書ける（天体位置の実測値ではない）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/domain/model/zodiac_sign.dart';

import '../support/sign_notation.dart';

void main() {
  group('定義', () {
    test('12 サインある', () {
      expect(ZodiacSign.values, hasLength(12));
    });

    test('内部 ID は英語で、重複しない', () {
      final ids = ZodiacSign.values.map((sign) => sign.id).toList();
      expect(ids.toSet(), hasLength(12));
      for (final id in ids) {
        expect(
          RegExp(r'^[a-z]+$').hasMatch(id),
          isTrue,
          reason: '$id は英小文字のみである必要があります',
        );
      }
    });

    test('1 サインは 30°', () {
      expect(ZodiacSign.degreesPerSign, 30.0);
    });

    test('開始黄経が 0° から 30° 刻みに並ぶ', () {
      for (final sign in ZodiacSign.values) {
        expect(sign.startLongitude, sign.index * 30.0);
        expect(sign.endLongitude, sign.startLongitude + 30.0);
      }
      expect(ZodiacSign.aries.startLongitude, 0.0);
      expect(ZodiacSign.pisces.endLongitude, 360.0);
    });
  });

  group('サイン判定', () {
    test('各サインの開始黄経はそのサインに属する', () {
      for (final sign in ZodiacSign.values) {
        expect(
          ZodiacSign.of(sign.startLongitude),
          sign,
          reason: '${sign.startLongitude}° は ${sign.id} のはず',
        );
      }
    });

    test('境界は次のサインに属する（開始を含み、終了を含まない）', () {
      expect(ZodiacSign.of(0.0), ZodiacSign.aries);
      expect(ZodiacSign.of(30.0), ZodiacSign.taurus);
      expect(ZodiacSign.of(180.0), ZodiacSign.libra);
      expect(ZodiacSign.of(330.0), ZodiacSign.pisces);
    });

    test('境界の直前は前のサインに留まる', () {
      for (final sign in ZodiacSign.values) {
        final justBefore = sign.endLongitude - 1e-9;
        expect(
          ZodiacSign.of(justBefore),
          sign,
          reason: '$justBefore° は ${sign.id} に留まるはず',
        );
      }
    });

    test('360° は aries へ折り返る', () {
      expect(ZodiacSign.of(360.0), ZodiacSign.aries);
      expect(ZodiacSign.degreeInSign(360.0), 0.0);
    });

    test('負の黄経も正規化される', () {
      // -1° は 359°（pisces の末尾）。
      expect(ZodiacSign.of(-1.0), ZodiacSign.pisces);
      expect(ZodiacSign.degreeInSign(-1.0), closeTo(29.0, 1e-9));
    });

    test('360° を超える黄経も正規化される', () {
      expect(ZodiacSign.of(360.0 + 45.0), ZodiacSign.taurus);
      expect(ZodiacSign.degreeInSign(720.0 + 45.0), closeTo(15.0, 1e-9));
    });

    test('有限でない値は拒否される', () {
      expect(() => ZodiacSign.of(double.nan), throwsArgumentError);
      expect(() => ZodiacSign.of(double.infinity), throwsArgumentError);
    });
  });

  group('サイン内度数', () {
    test('常に 0 以上 30 未満', () {
      // 全周を細かく走査する。0.37 は境界に揃わない刻み幅として選んだ。
      for (double longitude = 0.0; longitude < 360.0; longitude += 0.37) {
        final degree = ZodiacSign.degreeInSign(longitude);
        expect(degree, greaterThanOrEqualTo(0.0));
        expect(degree, lessThan(30.0), reason: '$longitude° で 30° 以上になった');
      }
    });

    test('開始黄経 + サイン内度数が元の黄経に戻る', () {
      for (double longitude = 0.0; longitude < 360.0; longitude += 0.37) {
        final sign = ZodiacSign.of(longitude);
        final rebuilt = sign.startLongitude + ZodiacSign.degreeInSign(longitude);
        expect(rebuilt, closeTo(normalizeDegrees(longitude), 1e-9));
      }
    });
  });

  group('丸めとの関係', () {
    // astrology-reference skill が警告しているケース。
    // Dms は秒を四捨五入して桁上げするので、丸めてからサインを決めると
    // 1 サインずれる。サイン判定は必ず丸める前の double で行う。
    test('度分秒へ丸めると桁上げするが、サイン判定はずれない', () {
      // 牡羊座の末尾。秒に直すと 29°59'59.64" で、丸めると 30°0'0" になる。
      const longitude = 29.9999;

      expect(Dms.fromDegrees(longitude).degrees, 30);
      expect(Dms.fromDegrees(longitude).minutes, 0);
      expect(Dms.fromDegrees(longitude).seconds, 0);

      // それでもサインは牡羊座のまま。
      expect(ZodiacSign.of(longitude), ZodiacSign.aries);
      expect(ZodiacSign.degreeInSign(longitude), closeTo(29.9999, 1e-9));
    });

    test('丸めた値でサインを決めると実際にずれることを示す', () {
      const longitude = 29.9999;
      final rounded = Dms.fromDegrees(longitude).degrees.toDouble();

      // 丸めた値を使うと牡牛座になってしまう。この経路を実装で使わない。
      expect(ZodiacSign.of(rounded), ZodiacSign.taurus);
      expect(ZodiacSign.of(longitude), isNot(ZodiacSign.of(rounded)));
    });
  });

  group('contains', () {
    test('自分の範囲だけ true', () {
      expect(ZodiacSign.aries.contains(0.0), isTrue);
      expect(ZodiacSign.aries.contains(29.999), isTrue);
      expect(ZodiacSign.aries.contains(30.0), isFalse);
      expect(ZodiacSign.taurus.contains(30.0), isTrue);
    });
  });

  group('独立実装との相互確認', () {
    // test/support/sign_notation.dart は外部ソースの転記値を黄経へ戻すための
    // 別実装で、整数の秒で計算している。ドメイン実装と共通化していないのは、
    // 共通化すると外部照合が「自分で自分を検証する」構造になるため。
    // 2 つが独立したまま一致することを確認しておく。
    test('サイン ID の並びが一致する', () {
      expect(
        ZodiacSign.values.map((sign) => sign.id).toList(),
        zodiacSignIds,
      );
    });

    test('全周でサイン判定が一致する', () {
      for (double longitude = 0.0; longitude < 360.0; longitude += 0.37) {
        expect(
          toSignPosition(longitude).signId,
          ZodiacSign.of(longitude).id,
          reason: '$longitude° でサイン判定が食い違った',
        );
      }
    });

    test('サイン境界の直前・直後でも一致する（秒への丸め幅の外側で）', () {
      // toSignPosition は表示用なので絶対黄経を秒へ丸めてからサインを決める。
      // そのため境界から 0.5 秒角（1/7200°）以内では両者が食い違うのが正しい。
      // ここではその外側だけを比較する。丸め領域の挙動は下の test で固定する。
      const outsideRounding = 1e-3; // 3.6 秒角。0.5 秒角より十分外側。
      for (final sign in ZodiacSign.values) {
        for (final longitude in <double>[
          sign.startLongitude,
          sign.startLongitude + outsideRounding,
          sign.endLongitude - outsideRounding,
        ]) {
          expect(
            toSignPosition(longitude).signId,
            ZodiacSign.of(longitude).id,
            reason: '$longitude° でサイン判定が食い違った',
          );
        }
      }
    });

    test('境界から 0.5 秒角以内では意図的に食い違う', () {
      // これは不一致ではなく役割の違い。両者を共通化してはいけない理由でもある。
      //
      //   ZodiacSign.of   … ドメイン判定。丸めないので牡羊座のまま
      //   toSignPosition  … 表示用。秒へ丸めた結果 30°0'0" になるため、
      //                     「牡羊座 30°00'00"」を避けて牡牛座 0°00'00" と表記する
      const longitude = 29.9999999;

      expect(ZodiacSign.of(longitude), ZodiacSign.aries);

      final displayed = toSignPosition(longitude);
      expect(displayed.signId, ZodiacSign.taurus.id);
      expect(displayed.degrees, 0);
      expect(displayed.minutes, 0);
      expect(displayed.seconds, 0);
    });
  });

  group('fromId', () {
    test('内部 ID から引ける', () {
      for (final sign in ZodiacSign.values) {
        expect(ZodiacSign.fromId(sign.id), sign);
      }
    });

    test('未知の ID は拒否される', () {
      expect(() => ZodiacSign.fromId('ophiuchus'), throwsArgumentError);
      expect(() => ZodiacSign.fromId('牡羊座'), throwsArgumentError);
    });
  });
}
