/// ChartPointRef の検証。
///
/// この型の存在理由は「同じ天体でも所属チャートが違えば別物」を
/// データとして表現すること。等価性がその中心。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/chart_point_ref.dart';
import 'package:horoscope/domain/model/chart_type.dart';

void main() {
  group('生成', () {
    test('チャート種別と内部 ID を持つ', () {
      const ref = ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
      expect(ref.chartType, ChartType.natal);
      expect(ref.pointId, 'sun');
    });

    test('天体から組み立てると内部 ID が引き継がれる', () {
      final ref = ChartPointRef.body(ChartType.transit, EphemerisBody.saturn);
      expect(ref.chartType, ChartType.transit);
      expect(ref.pointId, EphemerisBody.saturn.id);
      expect(ref.pointId, 'saturn');
    });

    test('全天体から組み立てられる', () {
      for (final body in EphemerisBody.values) {
        final ref = ChartPointRef.body(ChartType.natal, body);
        expect(ref.pointId, body.id);
        expect(ref.pointId, isNotEmpty);
      }
    });

    test('空の内部 ID は assert で弾かれる', () {
      expect(
        () => ChartPointRef(chartType: ChartType.natal, pointId: ''),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('等価性', () {
    test('チャート種別と内部 ID が同じなら等しい', () {
      const a = ChartPointRef(chartType: ChartType.natal, pointId: 'moon');
      const b = ChartPointRef(chartType: ChartType.natal, pointId: 'moon');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('同じ天体でもチャート種別が違えば別物', () {
      // この型が存在する理由そのもの。
      const natalSun = ChartPointRef(
        chartType: ChartType.natal,
        pointId: 'sun',
      );
      const transitSun = ChartPointRef(
        chartType: ChartType.transit,
        pointId: 'sun',
      );
      expect(natalSun, isNot(transitSun));
    });

    test('同じチャートでも天体が違えば別物', () {
      const sun = ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
      const moon = ChartPointRef(chartType: ChartType.natal, pointId: 'moon');
      expect(sun, isNot(moon));
    });

    test('Set のキーとして区別され、重複は畳まれる', () {
      final candidates = <ChartPointRef>[
        const ChartPointRef(chartType: ChartType.natal, pointId: 'sun'),
        const ChartPointRef(chartType: ChartType.transit, pointId: 'sun'),
        const ChartPointRef(chartType: ChartType.progressed, pointId: 'sun'),
        // 別の作り方で同じ内容を作っても畳まれること。
        ChartPointRef.body(ChartType.natal, EphemerisBody.sun),
      ];
      expect(candidates.toSet(), hasLength(3));
    });

    test('ファクトリで作っても const と等価になる', () {
      expect(
        ChartPointRef.body(ChartType.natal, EphemerisBody.sun),
        const ChartPointRef(chartType: ChartType.natal, pointId: 'sun'),
      );
    });

    test('Map のキーとして引ける', () {
      const key = ChartPointRef(chartType: ChartType.natal, pointId: 'venus');
      final map = <ChartPointRef, double>{key: 1.0};
      expect(
        map[const ChartPointRef(chartType: ChartType.natal, pointId: 'venus')],
        1.0,
      );
    });
  });

  group('所属チャートの判定', () {
    test('同じチャートなら true', () {
      const a = ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
      const b = ChartPointRef(chartType: ChartType.natal, pointId: 'mars');
      expect(a.isSameChartAs(b), isTrue);
    });

    test('違うチャートなら false（クロスチャート）', () {
      const natal = ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
      const transit = ChartPointRef(
        chartType: ChartType.transit,
        pointId: 'saturn',
      );
      expect(natal.isSameChartAs(transit), isFalse);
    });
  });

  group('内部 ID の規約', () {
    test('toString にチャート種別が含まれる', () {
      // ログやテスト失敗時に所属が分かるようにしておく。
      const ref = ChartPointRef(chartType: ChartType.transit, pointId: 'pluto');
      expect(ref.toString(), 'transit:pluto');
    });

    test('天体の内部 ID に日本語が混ざっていない', () {
      // JSON キー・保存データは英語で固定する（CLAUDE.md）。
      final pattern = RegExp(r'^[a-zA-Z]+$');
      for (final body in EphemerisBody.values) {
        expect(
          pattern.hasMatch(body.id),
          isTrue,
          reason: '${body.id} は英字のみである必要があります',
        );
      }
    });
  });
}
