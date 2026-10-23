/// OrbProfile / OrbProfiles の検証。
///
/// 初期値の根拠は docs/decisions.md の D-08。
/// 「倍率で導く」のではなく「プロファイルごとに独立した値を持つ」構造が要点。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/orb_profile.dart';

void main() {
  group('構造', () {
    test('全アスペクト種別のオーブを持つ', () {
      final profile = OrbProfile.natalDefaults();
      for (final type in AspectType.values) {
        expect(profile.orbFor(type), greaterThan(0.0), reason: type.id);
      }
      expect(profile.orbs, hasLength(AspectType.values.length));
    });

    test('種別が欠けていると拒否される', () {
      final incomplete = <AspectType, double>{AspectType.conjunction: 8.0};
      expect(() => OrbProfile(incomplete), throwsArgumentError);
    });

    test('0 以下や非有限のオーブは拒否される', () {
      final base = OrbProfile.natalDefaults().orbs;
      for (final invalid in <double>[0.0, -1.0, double.nan]) {
        expect(
          () => OrbProfile(<AspectType, double>{
            ...base,
            AspectType.trine: invalid,
          }),
          throwsArgumentError,
          reason: '$invalid',
        );
      }
    });

    test('読み出しビューは書き換えられない', () {
      final profile = OrbProfile.natalDefaults();
      expect(
        () => profile.orbs[AspectType.trine] = 99.0,
        throwsUnsupportedError,
      );
    });
  });

  group('初期値（D-08）', () {
    test('ネイタルは skill の既定オーブ', () {
      final natal = OrbProfile.natalDefaults();
      for (final type in AspectType.values) {
        expect(natal.orbFor(type), type.defaultOrbDegrees, reason: type.id);
      }
    });

    test('トランジットはネイタルと等倍', () {
      final natal = OrbProfile.natalDefaults();
      final transit = OrbProfile.transitDefaults();
      for (final type in AspectType.values) {
        expect(transit.orbFor(type), natal.orbFor(type), reason: type.id);
      }
      expect(transit, natal);
    });

    test('プログレスは 1.0° を上限にする', () {
      final progressed = OrbProfile.progressionDefaults();
      for (final type in AspectType.values) {
        expect(
          progressed.orbFor(type),
          lessThanOrEqualTo(progressionOrbCapDegrees),
          reason: type.id,
        );
      }
    });

    test('プログレスはネイタルより広くならない', () {
      // 初回要件定義の制約。
      final natal = OrbProfile.natalDefaults();
      final progressed = OrbProfile.progressionDefaults();
      for (final type in AspectType.values) {
        expect(
          progressed.orbFor(type),
          lessThanOrEqualTo(natal.orbFor(type)),
          reason: type.id,
        );
      }
    });

    test('もともと 1.0° 以下の種別は据え置かれる', () {
      // 7H / 9H は skill の既定が 1.0° なので頭打ちの影響を受けない。
      final natal = OrbProfile.natalDefaults();
      final progressed = OrbProfile.progressionDefaults();
      expect(
        progressed.orbFor(AspectType.septile),
        natal.orbFor(AspectType.septile),
      );
      expect(
        progressed.orbFor(AspectType.novile),
        natal.orbFor(AspectType.novile),
      );
    });

    test('メジャーはプログレスで実際に狭まる', () {
      final natal = OrbProfile.natalDefaults();
      final progressed = OrbProfile.progressionDefaults();
      for (final type in AspectType.inCategory(AspectCategory.major)) {
        expect(
          progressed.orbFor(type),
          lessThan(natal.orbFor(type)),
          reason: type.id,
        );
      }
    });
  });

  group('差し替え', () {
    test('1 種別だけ変えられる', () {
      final base = OrbProfile.natalDefaults();
      final changed = base.withOrb(AspectType.trine, 5.0);

      expect(changed.orbFor(AspectType.trine), 5.0);
      expect(changed.orbFor(AspectType.square), base.orbFor(AspectType.square));
      // もとのプロファイルは変わらない。
      expect(base.orbFor(AspectType.trine), 7.0);
    });

    test('カテゴリ単位で変えられる', () {
      final changed = OrbProfile.natalDefaults().withCategoryOrb(
        AspectType.septile,
        0.5,
      );

      for (final type in AspectType.inCategory(AspectCategory.harmonic7)) {
        expect(changed.orbFor(type), 0.5, reason: type.id);
      }
      // 他のカテゴリは変わらない。
      expect(changed.orbFor(AspectType.trine), 7.0);
    });

    test('不正な値への差し替えは拒否される', () {
      expect(
        () => OrbProfile.natalDefaults().withOrb(AspectType.trine, -1.0),
        throwsArgumentError,
      );
    });
  });

  group('OrbProfiles', () {
    test('チャート種別からプロファイルを引ける', () {
      final profiles = OrbProfiles.defaults();
      for (final chartType in ChartType.values) {
        expect(profiles.forChart(chartType), isA<OrbProfile>());
      }
      expect(profiles.forChart(ChartType.natal), profiles.natal);
      expect(profiles.forChart(ChartType.progressed), profiles.progressed);
    });

    test('3 プロファイルが独立している', () {
      // D-08 の構造 (b)。片方を変えても他に波及しない。
      final profiles = OrbProfiles.defaults();
      final changed = profiles.withProfile(
        ChartType.progressed,
        profiles.progressed.withOrb(AspectType.trine, 0.3),
      );

      expect(changed.progressed.orbFor(AspectType.trine), 0.3);
      expect(
        changed.natal.orbFor(AspectType.trine),
        profiles.natal.orbFor(AspectType.trine),
      );
      expect(
        changed.transit.orbFor(AspectType.trine),
        profiles.transit.orbFor(AspectType.trine),
      );
    });

    test('プログレスのプロファイルはネイタルと別物', () {
      final profiles = OrbProfiles.defaults();
      expect(profiles.progressed, isNot(profiles.natal));
      expect(profiles.transit, profiles.natal);
    });
  });
}
