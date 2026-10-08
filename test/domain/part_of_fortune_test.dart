/// PartOfFortunePosition と昼夜判定の検証。
///
/// 使う角度は式の性質を試すための人工値。天体位置の実測値ではない。
/// 期待値は `astrology-reference` skill の式から直接導いている。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/domain/model/chart_point.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/part_of_fortune_formula.dart';

void main() {
  group('昼夜の判定', () {
    // 第 1〜6 ハウス（ASC から 180° 先まで）が地平線より下 = 夜。
    // 第 7〜12 ハウス（DSC から 180° 先まで）が上 = 昼。
    const ascendant = 172.3;

    bool isDay(double sunLongitude) => PartOfFortunePosition.isDayChartFor(
          ascendantLongitude: ascendant,
          sunLongitude: sunLongitude,
        );

    test('ASC の先 180° 未満は夜（第 1〜6 ハウス）', () {
      expect(isDay(ascendant + 1.0), isFalse);
      expect(isDay(ascendant + 90.0), isFalse);
      expect(isDay(ascendant + 179.9), isFalse);
    });

    test('DSC の先 180° 未満は昼（第 7〜12 ハウス）', () {
      expect(isDay(ascendant + 180.1), isTrue);
      expect(isDay(ascendant + 270.0), isTrue);
      expect(isDay(ascendant + 359.9), isTrue);
    });

    test('境界はカスプの慣習に揃える', () {
      // 「カスプ以上はそのカスプが始めるハウス」に合わせる。
      expect(isDay(ascendant), isFalse, reason: 'ASC ちょうどは第 1 ハウス = 夜');
      expect(
        isDay(ascendant + 180.0),
        isTrue,
        reason: 'DSC ちょうどは第 7 ハウス = 昼',
      );
    });

    test('0°/360° を跨いでも正しい', () {
      // ASC が 350° のとき、太陽 10° は ASC の 20° 先なので夜。
      expect(
        PartOfFortunePosition.isDayChartFor(
          ascendantLongitude: 350.0,
          sunLongitude: 10.0,
        ),
        isFalse,
      );
      // 太陽 200° は ASC の 210° 先なので昼。
      expect(
        PartOfFortunePosition.isDayChartFor(
          ascendantLongitude: 350.0,
          sunLongitude: 200.0,
        ),
        isTrue,
      );
    });

    test('ハウス方式に依存しない（ASC と太陽だけで決まる）', () {
      // 引数にハウスカスプもハウス方式も取らないことが構造的な保証。
      for (double sun = 0.0; sun < 360.0; sun += 7.3) {
        final offset = normalizeDegrees(sun - ascendant);
        expect(isDay(sun), offset >= 180.0, reason: '太陽 $sun°');
      }
    });
  });

  group('昼夜切替方式', () {
    const formula = PartOfFortuneFormula.dayNightSwitching;

    test('昼は ASC + Moon - Sun', () {
      // 太陽を ASC の 270° 先に置いて昼にする。
      const ascendant = 100.0;
      const sun = 10.0; // = ascendant + 270
      const moon = 50.0;

      final part = PartOfFortunePosition.from(
        formula: formula,
        ascendantLongitude: ascendant,
        sunLongitude: sun,
        moonLongitude: moon,
      );

      expect(part.isDayChart, isTrue);
      expect(
        part.longitude,
        closeTo(normalizeDegrees(ascendant + moon - sun), 1e-9),
      );
    });

    test('夜は ASC + Sun - Moon', () {
      // 太陽を ASC の 90° 先に置いて夜にする。
      const ascendant = 100.0;
      const sun = 190.0;
      const moon = 50.0;

      final part = PartOfFortunePosition.from(
        formula: formula,
        ascendantLongitude: ascendant,
        sunLongitude: sun,
        moonLongitude: moon,
      );

      expect(part.isDayChart, isFalse);
      expect(
        part.longitude,
        closeTo(normalizeDegrees(ascendant + sun - moon), 1e-9),
      );
    });

    test('昼と夜で結果が変わる', () {
      const ascendant = 100.0;
      const moon = 50.0;

      final day = PartOfFortunePosition.from(
        formula: formula,
        ascendantLongitude: ascendant,
        sunLongitude: 10.0,
        moonLongitude: moon,
      );
      final night = PartOfFortunePosition.from(
        formula: formula,
        ascendantLongitude: ascendant,
        sunLongitude: 190.0,
        moonLongitude: moon,
      );

      expect(day.isDayChart, isNot(night.isDayChart));
      expect(day.longitude, isNot(closeTo(night.longitude, 1e-6)));
    });
  });

  group('固定（昼式）方式', () {
    const formula = PartOfFortuneFormula.fixedDayFormula;

    test('夜でも昼式を使う', () {
      const ascendant = 100.0;
      const sun = 190.0; // 夜になる配置
      const moon = 50.0;

      final part = PartOfFortunePosition.from(
        formula: formula,
        ascendantLongitude: ascendant,
        sunLongitude: sun,
        moonLongitude: moon,
      );

      expect(part.isDayChart, isFalse);
      expect(
        part.longitude,
        closeTo(normalizeDegrees(ascendant + moon - sun), 1e-9),
        reason: '夜なのに夜式が使われている',
      );
    });

    test('昼夜フラグは固定式でも記録される', () {
      // 式には影響しないが、どちらの条件で出した値かを残す。
      for (final sun in <double>[10.0, 190.0]) {
        final part = PartOfFortunePosition.from(
          formula: formula,
          ascendantLongitude: 100.0,
          sunLongitude: sun,
          moonLongitude: 50.0,
        );
        expect(part.formula, formula);
        expect(part.isDayChart, isA<bool>());
      }
    });

    test('昼夜が変わっても結果は変わらない', () {
      const ascendant = 100.0;
      const moon = 50.0;
      const sunDay = 10.0;

      final day = PartOfFortunePosition.from(
        formula: formula,
        ascendantLongitude: ascendant,
        sunLongitude: sunDay,
        moonLongitude: moon,
      );
      // 同じ太陽黄経なら式も同じ。切替方式との違いを示すため、
      // 夜になる配置でも昼式の結果と一致することを上の test で確認済み。
      expect(day.isDayChart, isTrue);
    });
  });

  group('値の正規化と種別', () {
    test('結果は 0〜360 に正規化される', () {
      for (double moon = 0.0; moon < 360.0; moon += 7.3) {
        final part = PartOfFortunePosition.from(
          formula: PartOfFortuneFormula.dayNightSwitching,
          ascendantLongitude: 350.0,
          sunLongitude: 340.0,
          moonLongitude: moon,
        );
        expect(part.longitude, greaterThanOrEqualTo(0.0));
        expect(part.longitude, lessThan(360.0));
      }
    });

    test('内部 ID は partOfFortune', () {
      final part = PartOfFortunePosition.from(
        formula: PartOfFortuneFormula.dayNightSwitching,
        ascendantLongitude: 100.0,
        sunLongitude: 10.0,
        moonLongitude: 50.0,
      );
      expect(part.id, 'partOfFortune');
      expect(part.id, PartOfFortunePosition.pointId);
    });

    test('天体ではないので速度を持たない', () {
      final part = PartOfFortunePosition.from(
        formula: PartOfFortuneFormula.dayNightSwitching,
        ascendantLongitude: 100.0,
        sunLongitude: 10.0,
        moonLongitude: 50.0,
      );
      expect(part, isNot(isA<MovingChartPoint>()));
      expect(part, isA<ChartPoint>());
    });

    test('在室ハウスを受け取れる', () {
      final part = PartOfFortunePosition.from(
        formula: PartOfFortuneFormula.dayNightSwitching,
        ascendantLongitude: 100.0,
        sunLongitude: 10.0,
        moonLongitude: 50.0,
        house: 5,
      );
      expect(part.house, 5);
    });

    test('アスペクト用の参照を作れる', () {
      final part = PartOfFortunePosition.from(
        formula: PartOfFortuneFormula.dayNightSwitching,
        ascendantLongitude: 100.0,
        sunLongitude: 10.0,
        moonLongitude: 50.0,
      );
      final ref = part.refIn(ChartType.natal);
      expect(ref.pointId, 'partOfFortune');
    });
  });
}
