/// Aspect の検証。
///
/// 分類・harmonic・理論角度・オーブを導出で持つことと、
/// クロスチャートの所属がデータから失われないことが要点。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/model/aspect.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/domain/model/chart_point_ref.dart';
import 'package:horoscope/domain/model/chart_type.dart';

const natalSun = ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
const natalMoon = ChartPointRef(chartType: ChartType.natal, pointId: 'moon');
const transitSaturn = ChartPointRef(
  chartType: ChartType.transit,
  pointId: 'saturn',
);

Aspect buildAspect({
  ChartPointRef from = natalSun,
  ChartPointRef to = natalMoon,
  AspectType type = AspectType.trine,
  double actualSeparation = 121.0,
}) =>
    Aspect(
      from: from,
      to: to,
      type: type,
      actualSeparation: actualSeparation,
    );

void main() {
  group('構築の検証', () {
    test('同じ点どうしは拒否される', () {
      expect(
        () => buildAspect(from: natalSun, to: natalSun),
        throwsArgumentError,
      );
    });

    test('分離角は 0〜180 に収まる必要がある', () {
      expect(() => buildAspect(actualSeparation: -0.1), throwsArgumentError);
      expect(() => buildAspect(actualSeparation: 180.1), throwsArgumentError);
      expect(
        () => buildAspect(actualSeparation: double.nan),
        throwsArgumentError,
      );
      // 境界は許容する。
      expect(
        () => buildAspect(
          type: AspectType.conjunction,
          actualSeparation: 0.0,
        ),
        returnsNormally,
      );
      expect(
        () => buildAspect(
          type: AspectType.opposition,
          actualSeparation: 180.0,
        ),
        returnsNormally,
      );
    });
  });

  group('導出フィールド', () {
    test('分類・harmonic・理論角度が種別から導かれる', () {
      final aspect = buildAspect(type: AspectType.septile);
      expect(aspect.category, AspectType.septile.category);
      expect(aspect.harmonic, AspectType.septile.harmonic);
      expect(aspect.exactAngle, AspectType.septile.exactAngle);
    });

    test('オーブは理論角度からのずれ', () {
      final aspect = buildAspect(
        type: AspectType.trine,
        actualSeparation: 121.25,
      );
      expect(aspect.orb, closeTo(1.25, 1e-9));
    });

    test('オーブは常に 0 以上', () {
      // 理論角度より小さい側にずれても正の値。
      final under = buildAspect(
        type: AspectType.trine,
        actualSeparation: 118.5,
      );
      expect(under.orb, closeTo(1.5, 1e-9));
    });

    test('完全一致ならオーブ 0', () {
      for (final type in AspectType.values) {
        final exact = buildAspect(
          type: type,
          actualSeparation: type.exactAngle,
        );
        expect(exact.orb, closeTo(0.0, 1e-12), reason: type.id);
      }
    });

    test('導出値を別フィールドで持たない（食い違いが起きない）', () {
      for (final type in AspectType.values) {
        final aspect = buildAspect(type: type, actualSeparation: type.exactAngle);
        expect(aspect.category, type.category);
        expect(aspect.exactAngle, type.exactAngle);
      }
    });
  });

  group('クロスチャートの判別', () {
    test('同一チャート内なら false', () {
      expect(buildAspect(from: natalSun, to: natalMoon).isCrossChart, isFalse);
    });

    test('別チャートなら true', () {
      expect(
        buildAspect(from: natalSun, to: transitSaturn).isCrossChart,
        isTrue,
      );
    });

    test('所属がデータから失われない', () {
      // 色やセクション分けに頼らず、参照そのものが種別を持つ。
      final aspect = buildAspect(from: natalSun, to: transitSaturn);
      expect(aspect.from.chartType, ChartType.natal);
      expect(aspect.to.chartType, ChartType.transit);
    });

    test('同じ天体でもチャートが違えばアスペクトになりうる', () {
      // ネイタル太陽とトランジット太陽は別の点。
      const transitSun = ChartPointRef(
        chartType: ChartType.transit,
        pointId: 'sun',
      );
      expect(
        () => buildAspect(from: natalSun, to: transitSun),
        returnsNormally,
      );
    });
  });

  group('関連の絞り込み', () {
    test('関わる点を判定できる', () {
      final aspect = buildAspect(from: natalSun, to: natalMoon);
      expect(aspect.involves(natalSun), isTrue);
      expect(aspect.involves(natalMoon), isTrue);
      expect(aspect.involves(transitSaturn), isFalse);
    });

    test('相手側を引ける', () {
      final aspect = buildAspect(from: natalSun, to: natalMoon);
      expect(aspect.counterpartOf(natalSun), natalMoon);
      expect(aspect.counterpartOf(natalMoon), natalSun);
      expect(aspect.counterpartOf(transitSaturn), isNull);
    });
  });

  group('等価性', () {
    test('全フィールドが同じなら等しい', () {
      expect(buildAspect(), buildAspect());
      expect(buildAspect().hashCode, buildAspect().hashCode);
    });

    test('種別が違えば等しくない', () {
      // 同角度でも種別が違えば別のアスペクト（Trine と Trinovile）。
      final trine = buildAspect(
        type: AspectType.trine,
        actualSeparation: 120.0,
      );
      final trinovile = buildAspect(
        type: AspectType.trinovile,
        actualSeparation: 120.0,
      );
      expect(trine, isNot(trinovile));
      expect(trine.exactAngle, closeTo(trinovile.exactAngle, 1e-9));
      expect(trine.category, AspectCategory.major);
      expect(trinovile.category, AspectCategory.harmonic9);
    });

    test('向きが違えば別のインスタンス', () {
      // 同一チャート内では計算側がペアを 1 回だけ生成するので重複しない。
      final forward = buildAspect(from: natalSun, to: natalMoon);
      final backward = buildAspect(from: natalMoon, to: natalSun);
      expect(forward, isNot(backward));
    });
  });
}
