/// ChartType の検証。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/presentation/l10n/astrology_labels.dart';

void main() {
  group('定義', () {
    test('3 種類ある', () {
      expect(ChartType.values, hasLength(3));
    });

    test('内部 ID は英語で、重複しない', () {
      final ids = ChartType.values.map((type) => type.id).toList();
      expect(ids, <String>['natal', 'transit', 'progressed']);
      expect(ids.toSet(), hasLength(3));
    });
  });

  group('対象日時の有無', () {
    test('ネイタルは対象日時を持たない', () {
      // 出生図そのものなので日付変更 UI を出さない。
      expect(ChartType.natal.hasTargetDateTime, isFalse);
    });

    test('トランジットとプログレスは対象日時を持つ', () {
      expect(ChartType.transit.hasTargetDateTime, isTrue);
      expect(ChartType.progressed.hasTargetDateTime, isTrue);
    });
  });

  group('fromId', () {
    test('内部 ID から引ける', () {
      for (final type in ChartType.values) {
        expect(ChartType.fromId(type.id), type);
      }
    });

    test('未知の ID は拒否される', () {
      expect(() => ChartType.fromId('solarReturn'), throwsArgumentError);
      expect(() => ChartType.fromId('ネイタル'), throwsArgumentError);
    });
  });

  group('表示名', () {
    test('全種別に日本語表示名がある', () {
      for (final type in ChartType.values) {
        expect(chartTypeLabelsJa[type], isNotNull);
        expect(labelOfChartType(type), isNot(type.id));
      }
    });

    test('内部 ID に日本語が混ざっていない', () {
      // JSON キー・保存データは英語で固定する。
      for (final type in ChartType.values) {
        expect(RegExp(r'^[a-zA-Z]+$').hasMatch(type.id), isTrue);
      }
    });
  });
}
