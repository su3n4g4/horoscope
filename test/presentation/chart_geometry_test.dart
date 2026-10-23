/// ホロスコープ円の座標計算の検証。
///
/// 描画そのものは目で見て判断するが、**向きと重なり回避は定義から決まる**ので
/// ここで固定する。
library;

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/presentation/chart/chart_geometry.dart';

/// 画面角度から見かけの方位を判定する。
///
/// Flutter のキャンバスは y が下向き。
String directionOf(double angle) {
  final point = pointOnCircle(Offset.zero, 100, angle);
  if (point.dx < -50) return '左';
  if (point.dx > 50) return '右';
  if (point.dy > 50) return '下';
  if (point.dy < -50) return '上';
  return '中間';
}

void main() {
  group('円の向き（西洋占星術の慣習）', () {
    const ascendant = 172.3;

    test('ASC が左に来る', () {
      expect(
        directionOf(
          screenAngleFor(longitude: ascendant, ascendantLongitude: ascendant),
        ),
        '左',
      );
    });

    test('ASC の 180° 先（DSC）が右に来る', () {
      expect(
        directionOf(
          screenAngleFor(
            longitude: ascendant + 180.0,
            ascendantLongitude: ascendant,
          ),
        ),
        '右',
      );
    });

    test('ASC の 90° 先（第 4 ハウス側）が下に来る', () {
      // 第 1〜6 ハウスは地平線より下。画面でも下側に描く。
      expect(
        directionOf(
          screenAngleFor(
            longitude: ascendant + 90.0,
            ascendantLongitude: ascendant,
          ),
        ),
        '下',
      );
    });

    test('ASC の 270° 先（MC 側）が上に来る', () {
      expect(
        directionOf(
          screenAngleFor(
            longitude: ascendant + 270.0,
            ascendantLongitude: ascendant,
          ),
        ),
        '上',
      );
    });

    test('黄経が増えると反時計回りに進む', () {
      // Flutter の角度は時計回りに増えるので、反時計回り = 角度が減る。
      var previous = screenAngleFor(
        longitude: ascendant,
        ascendantLongitude: ascendant,
      );
      for (var step = 1; step <= 11; step++) {
        final current = screenAngleFor(
          longitude: ascendant + step * 30.0,
          ascendantLongitude: ascendant,
        );
        expect(current, lessThan(previous), reason: '$step 番目で向きが反転した');
        previous = current;
      }
    });

    test('360° 跨ぎでも連続する', () {
      // 角度の値そのものは 0 をまたぐと一周ぶん跳ぶので、
      // 円周上の位置で確かめる。
      const radius = 100.0;
      final before = pointOnCircle(
        Offset.zero,
        radius,
        screenAngleFor(longitude: 359.0, ascendantLongitude: 0.0),
      );
      final after = pointOnCircle(
        Offset.zero,
        radius,
        screenAngleFor(longitude: 1.0, ascendantLongitude: 0.0),
      );

      // 2° ぶんの弦の長さ。
      final chord = 2 * radius * math.sin(1.0 * math.pi / 180.0);
      expect((before - after).distance, closeTo(chord, 1e-9));
    });
  });

  group('円周上の点', () {
    test('半径ぶん離れる', () {
      const center = Offset(100, 200);
      for (var degrees = 0; degrees < 360; degrees += 37) {
        final point = pointOnCircle(center, 50, degrees * math.pi / 180.0);
        expect((point - center).distance, closeTo(50, 1e-9));
      }
    });
  });

  group('層の半径', () {
    const layout = WheelLayout(200);

    test('外側から内側へ順に小さくなる', () {
      expect(layout.signOuter, greaterThan(layout.signInner));
      expect(layout.signInner, greaterThanOrEqualTo(layout.houseOuter));
      expect(layout.houseOuter, greaterThan(layout.planetGlyph));
      expect(layout.planetGlyph, greaterThan(layout.houseInner));
      expect(layout.houseInner, greaterThan(layout.aspectCircle));
    });

    test('サイン記号は環の中に収まる', () {
      expect(layout.signGlyph, lessThan(layout.signOuter));
      expect(layout.signGlyph, greaterThan(layout.signInner));
    });

    test('記号が小さいほど必要な角度差は小さい', () {
      expect(
        layout.minimumGlyphSeparationDegrees(10),
        lessThan(layout.minimumGlyphSeparationDegrees(20)),
      );
    });

    test('円が小さいほど必要な角度差は大きい', () {
      const small = WheelLayout(100);
      expect(
        small.minimumGlyphSeparationDegrees(20),
        greaterThan(layout.minimumGlyphSeparationDegrees(20)),
      );
    });
  });

  group('記号の重なり回避', () {
    test('離れている点は動かない', () {
      final input = <double>[0.0, 90.0, 180.0, 270.0];
      final spread = spreadLongitudes(input, minimumSeparationDegrees: 8.0);
      for (var index = 0; index < input.length; index++) {
        expect(spread[index], closeTo(input[index], 1e-9));
      }
    });

    test('近すぎる点が押し広げられる', () {
      final spread = spreadLongitudes(<double>[
        100.0,
        101.0,
        102.0,
      ], minimumSeparationDegrees: 8.0);
      final sorted = <double>[...spread]..sort();
      for (var index = 0; index + 1 < sorted.length; index++) {
        expect(
          sorted[index + 1] - sorted[index],
          greaterThanOrEqualTo(8.0 - 1e-6),
        );
      }
    });

    test('元の並び順が保たれる', () {
      // 入力と同じ添字で対応が取れること。
      final spread = spreadLongitudes(<double>[
        100.0,
        101.0,
        102.0,
      ], minimumSeparationDegrees: 8.0);
      expect(spread, hasLength(3));
      expect(spread[0], lessThan(spread[1]));
      expect(spread[1], lessThan(spread[2]));
    });

    test('重心は大きく動かない', () {
      // 押し広げても全体が片側へ流れない。
      final spread = spreadLongitudes(<double>[
        100.0,
        101.0,
        102.0,
      ], minimumSeparationDegrees: 8.0);
      final mean = spread.reduce((a, b) => a + b) / spread.length;
      expect(mean, closeTo(101.0, 1.0));
    });

    test('0°/360° を跨いでも広げられる', () {
      final spread = spreadLongitudes(<double>[
        358.0,
        359.0,
        0.5,
      ], minimumSeparationDegrees: 8.0);
      for (final value in spread) {
        expect(value, greaterThanOrEqualTo(0.0));
        expect(value, lessThan(360.0));
      }
    });

    test('入らない数なら均等割りにする', () {
      // 40 点に 10° ずつは取れない（400° 必要）。無限に押し合わないこと。
      final input = List<double>.generate(40, (index) => 100.0 + index * 0.1);
      final spread = spreadLongitudes(input, minimumSeparationDegrees: 10.0);

      expect(spread, hasLength(40));
      final sorted = <double>[...spread]..sort();
      for (var index = 0; index + 1 < sorted.length; index++) {
        expect(sorted[index + 1] - sorted[index], closeTo(9.0, 1e-6));
      }
    });

    test('1 点や 0 点でも落ちない', () {
      expect(
        spreadLongitudes(<double>[], minimumSeparationDegrees: 8.0),
        isEmpty,
      );
      expect(
        spreadLongitudes(<double>[42.0], minimumSeparationDegrees: 8.0),
        <double>[42.0],
      );
    });

    test('元の黄経は変えない（表示位置だけ動かす）', () {
      final input = <double>[100.0, 101.0];
      spreadLongitudes(input, minimumSeparationDegrees: 8.0);
      expect(input, <double>[100.0, 101.0]);
    });
  });
}
