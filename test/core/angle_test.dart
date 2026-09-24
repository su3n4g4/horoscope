import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';

void main() {
  group('normalizeDegrees', () {
    test('範囲内の値はそのまま', () {
      expect(normalizeDegrees(0.0), 0.0);
      expect(normalizeDegrees(180.0), 180.0);
      expect(normalizeDegrees(359.999), closeTo(359.999, 1e-12));
    });

    test('360° はちょうど 0° になる', () {
      expect(normalizeDegrees(360.0), 0.0);
      expect(normalizeDegrees(720.0), 0.0);
    });

    test('負の角度が正へ折り返される', () {
      expect(normalizeDegrees(-1.0), closeTo(359.0, 1e-12));
      expect(normalizeDegrees(-360.0), 0.0);
      expect(normalizeDegrees(-370.0), closeTo(350.0, 1e-12));
    });

    test('極小の負値が 360.0 に丸まらない（0°/360° 境界）', () {
      // Dart の % は -1e-15 % 360.0 で 360.0 を返しうる。
      // これを 0.0 に落とせないと「牡羊座 0°」が「魚座 30°」になる。
      final result = normalizeDegrees(-1e-15);
      expect(result, lessThan(360.0));
      expect(result, 0.0);
    });

    test('有限でない値は拒否される', () {
      expect(() => normalizeDegrees(double.nan), throwsArgumentError);
      expect(() => normalizeDegrees(double.infinity), throwsArgumentError);
    });
  });

  group('separationDegrees', () {
    test('同一黄経は 0°', () {
      expect(separationDegrees(123.456, 123.456), 0.0);
    });

    test('常に 0〜180 の範囲に収まる', () {
      expect(separationDegrees(10.0, 350.0), closeTo(20.0, 1e-12));
      expect(separationDegrees(350.0, 10.0), closeTo(20.0, 1e-12));
      expect(separationDegrees(0.0, 270.0), closeTo(90.0, 1e-12));
    });

    test('0°/360° をまたぐコンジャンクション', () {
      // 牡羊座 2° と 魚座 29° は 3° 離れている（合の判定対象）。
      expect(separationDegrees(2.0, 359.0), closeTo(3.0, 1e-12));
    });

    test('オポジションは 180°', () {
      expect(separationDegrees(0.0, 180.0), closeTo(180.0, 1e-12));
      expect(separationDegrees(300.0, 120.0), closeTo(180.0, 1e-12));
    });

    test('引数の順序に依存しない', () {
      expect(
        separationDegrees(37.4, 201.9),
        closeTo(separationDegrees(201.9, 37.4), 1e-12),
      );
    });
  });

  group('signedDifferenceDegrees', () {
    test('順行方向が正', () {
      expect(signedDifferenceDegrees(10.0, 40.0), closeTo(30.0, 1e-12));
    });

    test('逆方向が負', () {
      expect(signedDifferenceDegrees(40.0, 10.0), closeTo(-30.0, 1e-12));
    });

    test('0°/360° をまたいでも符号が保たれる', () {
      expect(signedDifferenceDegrees(350.0, 10.0), closeTo(20.0, 1e-12));
      expect(signedDifferenceDegrees(10.0, 350.0), closeTo(-20.0, 1e-12));
    });

    test('ちょうど 180° は +180 とする', () {
      expect(signedDifferenceDegrees(0.0, 180.0), 180.0);
    });
  });

  group('Dms', () {
    test('度・分・秒へ分解する', () {
      final dms = Dms.fromDegrees(18.538333333333334);
      expect(dms.degrees, 18);
      expect(dms.minutes, 32);
      expect(dms.seconds, 18);
      expect(dms.toDegreeMinuteString(), "18°32'");
      expect(dms.toDegreeMinuteSecondString(), '18°32\'18"');
    });

    test('分は 2 桁ゼロ詰め', () {
      expect(Dms.fromDegrees(12.133333).toDegreeMinuteString(), "12°08'");
    });

    test('秒が繰り上がると分・度へ桁上げされる', () {
      // 29.9999999° は 30°0'0" になる。サイン境界の扱いは domain 層の責務。
      final dms = Dms.fromDegrees(29.9999999);
      expect(dms.degrees, 30);
      expect(dms.minutes, 0);
      expect(dms.seconds, 0);
    });

    test('元の値を保持している', () {
      expect(Dms.fromDegrees(18.5383).source, 18.5383);
    });

    test('負の値は拒否される', () {
      expect(() => Dms.fromDegrees(-0.1), throwsArgumentError);
    });
  });
}
