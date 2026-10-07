/// 計算方式の設定 enum（LunarNodeType / LilithType / PartOfFortuneFormula）の検証。
///
/// どれも流派が分かれる事項なので、ひとつを絶対的な正解として固定せず
/// 切り替えられること、既定値が docs/decisions.md と一致することを見る。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/settings/lilith_type.dart';
import 'package:horoscope/domain/settings/lunar_node_type.dart';
import 'package:horoscope/domain/settings/part_of_fortune_formula.dart';
import 'package:horoscope/presentation/l10n/astrology_labels.dart';

void main() {
  group('LunarNodeType', () {
    test('2 方式あり、内部 ID は英字のみ', () {
      expect(LunarNodeType.values, hasLength(2));
      for (final type in LunarNodeType.values) {
        expect(RegExp(r'^[a-zA-Z]+$').hasMatch(type.id), isTrue);
      }
    });

    test('既定はトゥルーノード', () {
      // 初回要件定義が明示している。
      expect(LunarNodeType.defaultType, LunarNodeType.trueNode);
    });

    test('方式ごとに別の天体へ対応づく', () {
      expect(LunarNodeType.trueNode.body, EphemerisBody.trueNode);
      expect(LunarNodeType.meanNode.body, EphemerisBody.meanNode);

      final bodies = LunarNodeType.values.map((type) => type.body).toSet();
      expect(bodies, hasLength(2), reason: '方式が同じ天体を指している');
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final type in LunarNodeType.values) {
        expect(LunarNodeType.fromId(type.id), type);
      }
      expect(() => LunarNodeType.fromId('northNode'), throwsArgumentError);
    });

    test('表示名が引ける', () {
      expect(labelOfLunarNodeType(LunarNodeType.trueNode), 'トゥルーノード');
      expect(labelOfLunarNodeType(LunarNodeType.meanNode), 'ミーンノード');
    });
  });

  group('LilithType', () {
    test('3 方式あり、内部 ID は英字のみ', () {
      expect(LilithType.values, hasLength(3));
      for (final type in LilithType.values) {
        expect(RegExp(r'^[a-zA-Z]+$').hasMatch(type.id), isTrue);
      }
    });

    test('既定はミーンリリス（D-04）', () {
      expect(LilithType.defaultType, LilithType.meanLilith);
    });

    test('MVP で選べるのは Mean と Osculating の 2 つ', () {
      // 補間遠地点は配線だけして UI には出さない。
      expect(LilithType.selectableInMvp, <LilithType>[
        LilithType.meanLilith,
        LilithType.osculatingLilith,
      ]);
      expect(
        LilithType.selectableInMvp,
        isNot(contains(LilithType.interpolatedLilith)),
      );
      expect(LilithType.values, contains(LilithType.interpolatedLilith));
    });

    test('方式ごとに別の天体へ対応づく', () {
      expect(LilithType.meanLilith.body, EphemerisBody.meanLilith);
      expect(LilithType.osculatingLilith.body, EphemerisBody.osculatingLilith);
      expect(
        LilithType.interpolatedLilith.body,
        EphemerisBody.interpolatedLilith,
      );

      final bodies = LilithType.values.map((type) => type.body).toSet();
      expect(bodies, hasLength(3), reason: '方式が同じ天体を指している');
    });

    test('ノードとは独立した設定', () {
      // 片方を変えてももう片方に影響しない構造であること。
      final nodeBodies = LunarNodeType.values.map((type) => type.body).toSet();
      final lilithBodies = LilithType.values.map((type) => type.body).toSet();
      expect(nodeBodies.intersection(lilithBodies), isEmpty);
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final type in LilithType.values) {
        expect(LilithType.fromId(type.id), type);
      }
      expect(() => LilithType.fromId('darkMoon'), throwsArgumentError);
    });

    test('表示名が引ける', () {
      expect(labelOfLilithType(LilithType.meanLilith), 'ミーンリリス');
      expect(labelOfLilithType(LilithType.osculatingLilith), 'トゥルーリリス');
    });
  });

  group('PartOfFortuneFormula', () {
    test('2 方式あり、内部 ID は英字のみ', () {
      expect(PartOfFortuneFormula.values, hasLength(2));
      for (final formula in PartOfFortuneFormula.values) {
        expect(RegExp(r'^[a-zA-Z]+$').hasMatch(formula.id), isTrue);
      }
    });

    test('既定は昼夜切替（D-05）', () {
      expect(
        PartOfFortuneFormula.defaultFormula,
        PartOfFortuneFormula.dayNightSwitching,
      );
    });

    test('昼夜に依存するのは切替方式だけ', () {
      expect(PartOfFortuneFormula.dayNightSwitching.dependsOnSect, isTrue);
      expect(PartOfFortuneFormula.fixedDayFormula.dependsOnSect, isFalse);
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final formula in PartOfFortuneFormula.values) {
        expect(PartOfFortuneFormula.fromId(formula.id), formula);
      }
      expect(
        () => PartOfFortuneFormula.fromId('fixedNightFormula'),
        throwsArgumentError,
      );
    });

    test('表示名が引ける', () {
      expect(
        labelOfPartOfFortuneFormula(PartOfFortuneFormula.dayNightSwitching),
        '昼夜切替',
      );
    });
  });

  group('内部 ID の規約', () {
    test('JSON キーに日本語が混ざらない', () {
      final allIds = <String>[
        ...LunarNodeType.values.map((type) => type.id),
        ...LilithType.values.map((type) => type.id),
        ...PartOfFortuneFormula.values.map((formula) => formula.id),
      ];
      for (final id in allIds) {
        expect(RegExp(r'^[a-zA-Z]+$').hasMatch(id), isTrue, reason: id);
      }
    });
  });
}
