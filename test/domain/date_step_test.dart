/// 日付移動の単位の検証。
///
/// 移動は UTC 上で行う。固定長（1 日 = 24 時間）と暦の加算を分けており、
/// 暦の加算では行き先の月に同じ日が無ければ末日へ丸める。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/settings/date_step.dart';

void main() {
  group('既定値（D-12）', () {
    test('既定の移動単位は 1 日', () {
      expect(DateStep.defaultStep, DateStep.day);
    });

    test('内部 ID は英語で固定されている', () {
      expect(
        DateStep.values.map((step) => step.id).toList(),
        <String>['hour', 'day', 'week', 'month', 'year'],
      );
      expect(DateStep.fromId('week'), DateStep.week);
      expect(() => DateStep.fromId('decade'), throwsArgumentError);
    });
  });

  group('固定長の移動', () {
    final from = DateTime.utc(2026, 9, 6, 12);

    test('1 時間', () {
      expect(DateStep.hour.advance(from, 1), DateTime.utc(2026, 9, 6, 13));
      expect(DateStep.hour.advance(from, -1), DateTime.utc(2026, 9, 6, 11));
    });

    test('1 日は 24 時間', () {
      expect(DateStep.day.advance(from, 1), DateTime.utc(2026, 9, 7, 12));
      expect(
        DateStep.day.advance(from, 1).difference(from),
        const Duration(hours: 24),
      );
    });

    test('1 週間は 7 日', () {
      expect(DateStep.week.advance(from, 1), DateTime.utc(2026, 9, 13, 12));
      expect(DateStep.week.advance(from, -2), DateTime.utc(2026, 8, 23, 12));
    });

    test('月をまたぐ', () {
      final endOfMonth = DateTime.utc(2026, 8, 31, 23);
      expect(
        DateStep.hour.advance(endOfMonth, 1),
        DateTime.utc(2026, 9, 1),
      );
    });
  });

  group('暦の加算', () {
    test('1 か月進めると同じ日になる', () {
      expect(
        DateStep.month.advance(DateTime.utc(2026, 9, 6, 12), 1),
        DateTime.utc(2026, 10, 6, 12),
      );
    });

    test('年をまたぐ', () {
      expect(
        DateStep.month.advance(DateTime.utc(2026, 12, 15), 1),
        DateTime.utc(2027, 1, 15),
      );
      expect(
        DateStep.month.advance(DateTime.utc(2026, 1, 15), -1),
        DateTime.utc(2025, 12, 15),
      );
    });

    test('行き先の月に同じ日が無ければ末日へ丸める', () {
      // 3 月 3 日へ送らない。
      expect(
        DateStep.month.advance(DateTime.utc(2026, 1, 31), 1),
        DateTime.utc(2026, 2, 28),
      );
      expect(
        DateStep.month.advance(DateTime.utc(2026, 3, 31), -1),
        DateTime.utc(2026, 2, 28),
      );
    });

    test('閏年の 2 月 29 日は平年で 28 日へ丸める', () {
      expect(
        DateStep.year.advance(DateTime.utc(2028, 2, 29, 9), 1),
        DateTime.utc(2029, 2, 28, 9),
      );
      // 閏年から閏年なら 29 日のまま。
      expect(
        DateStep.year.advance(DateTime.utc(2028, 2, 29, 9), 4),
        DateTime.utc(2032, 2, 29, 9),
      );
    });

    test('1 年は 12 か月ぶんの暦の加算', () {
      expect(
        DateStep.year.advance(DateTime.utc(2026, 9, 6, 12), 1),
        DateTime.utc(2027, 9, 6, 12),
      );
      expect(
        DateStep.year.advance(DateTime.utc(2026, 9, 6, 12), -3),
        DateTime.utc(2023, 9, 6, 12),
      );
    });

    test('時刻の端数が保たれる', () {
      final from = DateTime.utc(2026, 9, 6, 12, 34, 56, 789, 123);
      final moved = DateStep.month.advance(from, 2);
      expect(moved, DateTime.utc(2026, 11, 6, 12, 34, 56, 789, 123));
    });
  });

  group('UTC 以外は受け付けない', () {
    test('ローカル時刻の DateTime は例外', () {
      for (final step in DateStep.values) {
        expect(
          () => step.advance(DateTime(2026, 9, 6, 12), 1),
          throwsArgumentError,
          reason: step.id,
        );
      }
    });

    test('移動した結果も UTC', () {
      for (final step in DateStep.values) {
        expect(
          step.advance(DateTime.utc(2026, 9, 6, 12), 1).isUtc,
          isTrue,
          reason: step.id,
        );
      }
    });
  });

  group('0 歩は動かない', () {
    test('どの単位でも同じ日時を返す', () {
      final from = DateTime.utc(2026, 9, 6, 12);
      for (final step in DateStep.values) {
        expect(step.advance(from, 0), from, reason: step.id);
      }
    });
  });
}
