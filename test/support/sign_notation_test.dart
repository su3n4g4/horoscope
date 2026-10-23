/// サイン＋度分秒表記の変換テスト。
///
/// 期待値はすべて「トロピカル黄道を 30° ずつ 12 等分する」という幾何学的定義から
/// 手計算で導けるものだけを使う。実際の天体位置は一切登場しない。
library;

import 'package:flutter_test/flutter_test.dart';

import 'sign_notation.dart';

void main() {
  group('toSignPosition', () {
    test('サインの先頭', () {
      // aries は 0° 起点（サイン境界は astrology-reference skill の定義）。
      expect(toSignPosition(0.0).toString(), 'aries 0°00\'00"');
      // scorpio は 8 番目のサインなので 30 * 7 = 210° 起点。
      expect(toSignPosition(210.0).toString(), 'scorpio 0°00\'00"');
      // pisces は 12 番目なので 30 * 11 = 330° 起点。
      expect(toSignPosition(330.0).toString(), 'pisces 0°00\'00"');
    });

    test('サイン内度数を度分秒へ分解する', () {
      // 239.99° - 210°（scorpio 起点）= 29.99° = 29° + 0.99 * 60' = 29°59.4'
      // 0.4' = 24" なので 29°59'24"。
      expect(toSignPosition(239.99).toString(), 'scorpio 29°59\'24"');
    });

    test('分は 2 桁ゼロ詰め', () {
      // 210° + 1/60° = scorpio 0°01'00"
      expect(
        toSignPosition(210.0 + 1.0 / 60.0).toString(),
        'scorpio 0°01\'00"',
      );
    });

    test('丸めで桁上げしてもサインと度分秒が整合する', () {
      // 秒へ丸めると 240°（sagittarius の先頭）になる値。
      // サインを先に決めて度数だけ丸めると「scorpio 30°00'00"」という
      // 存在しない表記になる。丸めた絶対黄経からサインを決めるので起きない。
      final position = toSignPosition(239.9999999);
      expect(position.signId, 'sagittarius');
      expect(position.degrees, 0);
      expect(position.minutes, 0);
      expect(position.seconds, 0);
    });

    test('360° 近傍が aries へ折り返る', () {
      final position = toSignPosition(359.9999999);
      expect(position.signId, 'aries');
      expect(position.degrees, 0);
    });

    test('負の黄経も正規化される', () {
      // -1° は 359° と同じ。359° は pisces（330°〜360°）の 29°。
      expect(toSignPosition(-1.0).signId, 'pisces');
      expect(toSignPosition(-1.0).degrees, 29);
    });

    test('サイン内度数は 0〜29 に収まる', () {
      for (var degrees = 0; degrees < 360; degrees++) {
        final position = toSignPosition(degrees + 0.5);
        expect(
          position.degrees,
          inInclusiveRange(0, 29),
          reason: '$degrees° でサイン内度数が範囲外',
        );
      }
    });
  });

  group('longitudeFromSign', () {
    test('サイン起点からの度数を絶対黄経へ戻す', () {
      // scorpio 起点 210° + 22° + 45/60° + 18/3600° = 232.755°
      expect(
        longitudeFromSign(
          signId: 'scorpio',
          degrees: 22,
          minutes: 45,
          seconds: 18,
        ),
        closeTo(232.755, 1e-9),
      );
    });

    test('秒を省略すると 0 秒として扱う', () {
      expect(
        longitudeFromSign(signId: 'aries', degrees: 0, minutes: 30),
        closeTo(0.5, 1e-12),
      );
    });

    test('全サインの起点が 30° 刻みになる', () {
      for (var index = 0; index < zodiacSignIds.length; index++) {
        expect(
          longitudeFromSign(
            signId: zodiacSignIds[index],
            degrees: 0,
            minutes: 0,
          ),
          closeTo(index * 30.0, 1e-12),
          reason: '${zodiacSignIds[index]} の起点がずれている',
        );
      }
    });

    test('未知のサイン ID は拒否される', () {
      expect(
        () => longitudeFromSign(signId: 'ophiuchus', degrees: 0, minutes: 0),
        throwsArgumentError,
      );
    });

    test('範囲外の度分秒は拒否される', () {
      expect(
        () => longitudeFromSign(signId: 'aries', degrees: 30, minutes: 0),
        throwsArgumentError,
      );
      expect(
        () => longitudeFromSign(signId: 'aries', degrees: 0, minutes: 60),
        throwsArgumentError,
      );
      expect(
        () => longitudeFromSign(
          signId: 'aries',
          degrees: 0,
          minutes: 0,
          seconds: 60,
        ),
        throwsArgumentError,
      );
    });
  });

  group('往復変換', () {
    test('度分秒 → 黄経 → 度分秒で元に戻る', () {
      for (final signId in zodiacSignIds) {
        for (final degrees in [0, 7, 15, 29]) {
          for (final minutes in [0, 13, 59]) {
            for (final seconds in [0, 27, 59]) {
              final longitude = longitudeFromSign(
                signId: signId,
                degrees: degrees,
                minutes: minutes,
                seconds: seconds,
              );
              final position = toSignPosition(longitude);
              expect(
                position.toString(),
                '$signId $degrees°'
                "${minutes.toString().padLeft(2, '0')}'"
                '${seconds.toString().padLeft(2, '0')}"',
                reason: '$signId $degrees°$minutes\'$seconds" が往復しない',
              );
            }
          }
        }
      }
    });
  });
}
