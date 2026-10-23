/// AspectType / AspectCategory の定義の検証。
///
/// 角度・オーブ・harmonic number は `astrology-reference` skill の表が出どころ。
/// ここでは「skill の式から導ける関係」と「構造上の制約」を検査する。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/angle.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/presentation/l10n/astrology_labels.dart';

void main() {
  group('AspectCategory', () {
    test('5 分類あり、内部 ID は英数字のみ', () {
      expect(AspectCategory.values, hasLength(5));
      for (final category in AspectCategory.values) {
        expect(RegExp(r'^[a-zA-Z0-9]+$').hasMatch(category.id), isTrue);
      }
    });

    test('優先度はメジャーが最上位で、重複しない', () {
      expect(AspectCategory.major.priority, 0);
      final priorities = AspectCategory.values
          .map((category) => category.priority)
          .toList();
      expect(priorities.toSet(), hasLength(5));
      expect(priorities, List<int>.generate(5, (index) => index));
    });

    test('優先順はメジャー > マイナー > ハーモニック', () {
      expect(
        AspectCategory.major.priority,
        lessThan(AspectCategory.minor.priority),
      );
      expect(
        AspectCategory.minor.priority,
        lessThan(AspectCategory.harmonic5.priority),
      );
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final category in AspectCategory.values) {
        expect(AspectCategory.fromId(category.id), category);
      }
      expect(() => AspectCategory.fromId('harmonic11'), throwsArgumentError);
    });
  });

  group('AspectType の構成', () {
    test('20 種あり、内部 ID が重複しない', () {
      // メジャー 5 + マイナー 4 + 5H 4 + 7H 3 + 9H 4 = 20
      expect(AspectType.values, hasLength(20));
      final ids = AspectType.values.map((type) => type.id).toList();
      expect(ids.toSet(), hasLength(20));
    });

    test('カテゴリごとの件数が skill の表と一致する', () {
      expect(AspectType.inCategory(AspectCategory.major), hasLength(5));
      expect(AspectType.inCategory(AspectCategory.minor), hasLength(4));
      expect(AspectType.inCategory(AspectCategory.harmonic5), hasLength(4));
      expect(AspectType.inCategory(AspectCategory.harmonic7), hasLength(3));
      expect(AspectType.inCategory(AspectCategory.harmonic9), hasLength(4));
    });

    test('内部 ID に日本語が混ざらない', () {
      for (final type in AspectType.values) {
        expect(
          RegExp(r'^[a-zA-Z]+$').hasMatch(type.id),
          isTrue,
          reason: type.id,
        );
      }
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final type in AspectType.values) {
        expect(AspectType.fromId(type.id), type);
      }
      expect(() => AspectType.fromId('undecile'), throwsArgumentError);
    });
  });

  group('角度', () {
    test('すべて 0〜180 に収まる', () {
      // 分離角は方向を持たない 0〜180 なので、理論角度もこの範囲。
      for (final type in AspectType.values) {
        expect(type.exactAngle, greaterThanOrEqualTo(0.0));
        expect(type.exactAngle, lessThanOrEqualTo(180.0));
      }
    });

    test('harmonic number から角度が導ける', () {
      // 円を harmonic 等分した角度の整数倍になっているはず。
      for (final type in AspectType.values) {
        final unit = fullCircleDegrees / type.harmonic;
        final multiple = type.exactAngle / unit;
        expect(
          multiple,
          closeTo(multiple.roundToDouble(), 1e-9),
          reason: '${type.id} の角度が 360/${type.harmonic} の整数倍でない',
        );
      }
    });

    test('メジャーの角度が skill の表と一致する', () {
      expect(AspectType.conjunction.exactAngle, 0.0);
      expect(AspectType.sextile.exactAngle, 60.0);
      expect(AspectType.square.exactAngle, 90.0);
      expect(AspectType.trine.exactAngle, 120.0);
      expect(AspectType.opposition.exactAngle, 180.0);
    });

    test('7 ハーモニックは循環小数のまま保たれる', () {
      // 整数近似していれば、7 倍しても 360 に戻らない。
      expect(AspectType.septile.exactAngle * 7, closeTo(360.0, 1e-9));
      expect(AspectType.biseptile.exactAngle * 7, closeTo(720.0, 1e-9));
      expect(AspectType.triseptile.exactAngle * 7, closeTo(1080.0, 1e-9));

      // 51.428571 のようなリテラルでは、この精度を満たせない。
      expect(AspectType.septile.exactAngle, isNot(51.428571));
    });

    test('Trine と Trinovile は同角度だが別種別', () {
      // 幾何学的な角度と占星術的な分類が別の軸であることの確認。
      expect(
        AspectType.trinovile.exactAngle,
        closeTo(AspectType.trine.exactAngle, 1e-9),
      );
      expect(AspectType.trinovile, isNot(AspectType.trine));
      expect(AspectType.trinovile.category, isNot(AspectType.trine.category));
      expect(AspectType.trinovile.harmonic, isNot(AspectType.trine.harmonic));
    });

    test('同角度の組は Trine / Trinovile だけ（現時点）', () {
      // 将来 11 ハーモニックなどを足すと増える。増えたらここが落ちて気づける。
      final duplicates = <String>[];
      for (final a in AspectType.values) {
        for (final b in AspectType.values) {
          if (a.index >= b.index) continue;
          if ((a.exactAngle - b.exactAngle).abs() < 1e-9) {
            duplicates.add('${a.id}/${b.id}');
          }
        }
      }
      expect(duplicates, <String>['trine/trinovile']);
    });
  });

  group('既定オーブ', () {
    test('すべて正の値', () {
      for (final type in AspectType.values) {
        expect(type.defaultOrbDegrees, greaterThan(0.0), reason: type.id);
      }
    });

    test('メジャーが最も広く、ハーモニックが最も狭い', () {
      final majorMin = AspectType.inCategory(
        AspectCategory.major,
      ).map((type) => type.defaultOrbDegrees).reduce((a, b) => a < b ? a : b);
      final harmonicMax =
          <AspectCategory>[
                AspectCategory.harmonic5,
                AspectCategory.harmonic7,
                AspectCategory.harmonic9,
              ]
              .expand(AspectType.inCategory)
              .map((type) => type.defaultOrbDegrees)
              .reduce((a, b) => a > b ? a : b);

      expect(harmonicMax, lessThanOrEqualTo(majorMin));
    });

    test('メジャーの既定オーブが skill の表と一致する', () {
      expect(AspectType.conjunction.defaultOrbDegrees, 8.0);
      expect(AspectType.opposition.defaultOrbDegrees, 8.0);
      expect(AspectType.trine.defaultOrbDegrees, 7.0);
      expect(AspectType.square.defaultOrbDegrees, 7.0);
      expect(AspectType.sextile.defaultOrbDegrees, 5.0);
    });
  });

  group('表示名', () {
    test('全種別に日本語名と英語名がある', () {
      for (final type in AspectType.values) {
        expect(aspectTypeLabelsJa[type], isNotNull, reason: type.id);
        expect(aspectTypeLabelsEn[type], isNotNull, reason: type.id);
        expect(labelOfAspectType(type), isNot(type.id));
      }
    });

    test('全分類に日本語名がある', () {
      for (final category in AspectCategory.values) {
        expect(labelOfAspectCategory(category), isNot(category.id));
      }
    });
  });

  group('実装上の制約', () {
    test('7 ハーモニックの角度がリテラルで書かれていない', () {
      // CLAUDE.md と skill が明示している制約。機械的に確認する。
      final source = File(
        'lib/domain/model/aspect_type.dart',
      ).readAsStringSync();
      for (final literal in <String>['51.428', '102.857', '154.285']) {
        expect(
          source.contains(literal),
          isFalse,
          reason: '$literal がリテラルとして書かれている',
        );
      }
      expect(source.contains('fullCircleDegrees / 7'), isTrue);
    });
  });
}
