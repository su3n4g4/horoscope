/// AspectFilter と重複解決ポリシーの検証。
///
/// どちらも「計算済みのものをどう見せるか」の設定で、
/// 計算結果そのものを減らさないことが要点。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/calculation/aspect_overlap_resolver.dart';
import 'package:horoscope/domain/model/aspect.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/domain/model/chart_point_ref.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/aspect_overlap_policy.dart';

const natalSun = ChartPointRef(chartType: ChartType.natal, pointId: 'sun');
const natalMoon = ChartPointRef(chartType: ChartType.natal, pointId: 'moon');
const natalNorthNode = ChartPointRef(
  chartType: ChartType.natal,
  pointId: 'northNode',
);
const natalPartOfFortune = ChartPointRef(
  chartType: ChartType.natal,
  pointId: 'partOfFortune',
);
const natalAscendant = ChartPointRef(
  chartType: ChartType.natal,
  pointId: 'ascendant',
);

Aspect buildAspect({
  ChartPointRef from = natalSun,
  ChartPointRef to = natalMoon,
  AspectType type = AspectType.trine,
  double? actualSeparation,
}) =>
    Aspect(
      from: from,
      to: to,
      type: type,
      actualSeparation: actualSeparation ?? type.exactAngle,
    );

void main() {
  group('感受点の分類', () {
    test('主要 10 天体が天体として扱われる', () {
      expect(isMajorPlanetPoint(natalSun), isTrue);
      expect(isMajorPlanetPoint(natalMoon), isTrue);
      expect(majorPlanetPointIds, hasLength(10));
    });

    test('アングル・ノード・PoF・Chiron・小惑星は天体ではない', () {
      // skill の「ネイタル内部」の記述に合わせた線引き。
      for (final pointId in <String>[
        'ascendant',
        'northNode',
        'lilith',
        'partOfFortune',
        'chiron',
        'ceres',
      ]) {
        expect(
          isMajorPlanetPoint(
            ChartPointRef(chartType: ChartType.natal, pointId: pointId),
          ),
          isFalse,
          reason: pointId,
        );
      }
    });

    test('天体が片方でも入れば感受点ペアではない', () {
      expect(
        isSensitivePointPair(buildAspect(from: natalSun, to: natalAscendant)),
        isFalse,
      );
      expect(
        isSensitivePointPair(buildAspect(from: natalSun, to: natalMoon)),
        isFalse,
      );
    });

    test('どちらも天体でなければ感受点ペア', () {
      expect(
        isSensitivePointPair(
          buildAspect(from: natalNorthNode, to: natalPartOfFortune),
        ),
        isTrue,
      );
    });
  });

  group('AspectFilter の既定（D-07）', () {
    test('感受点どうしは既定で表示しない', () {
      final filter = AspectFilter.defaults();
      final sensitive = buildAspect(
        from: natalNorthNode,
        to: natalPartOfFortune,
      );
      expect(filter.allows(sensitive), isFalse);
    });

    test('設定で有効化できる', () {
      final filter = AspectFilter.defaults().withSensitivePointPairs(true);
      expect(
        filter.allows(buildAspect(from: natalNorthNode, to: natalPartOfFortune)),
        isTrue,
      );
    });

    test('天体が絡むアスペクトは既定で表示する', () {
      final filter = AspectFilter.defaults();
      expect(filter.allows(buildAspect(from: natalSun, to: natalMoon)), isTrue);
      expect(
        filter.allows(buildAspect(from: natalSun, to: natalAscendant)),
        isTrue,
      );
    });

    test('既定では全カテゴリが有効', () {
      final filter = AspectFilter.defaults();
      for (final category in AspectCategory.values) {
        expect(filter.allowsCategory(category), isTrue, reason: category.id);
      }
    });
  });

  group('カテゴリと個別種別', () {
    test('カテゴリ単位で絞れる', () {
      final filter = AspectFilter.defaults()
          .withCategories(const <AspectCategory>[AspectCategory.major]);

      expect(filter.allowsType(AspectType.trine), isTrue);
      expect(filter.allowsType(AspectType.septile), isFalse);
      expect(filter.allowsType(AspectType.trinovile), isFalse);
    });

    test('カテゴリが有効でも個別に外せる', () {
      final filter =
          AspectFilter.defaults().withTypeEnabled(AspectType.quincunx, false);

      expect(filter.allowsCategory(AspectCategory.minor), isTrue);
      expect(filter.allowsType(AspectType.quincunx), isFalse);
      expect(filter.allowsType(AspectType.semiSquare), isTrue);
    });

    test('外した種別を戻せる', () {
      final filter = AspectFilter.defaults()
          .withTypeEnabled(AspectType.quincunx, false)
          .withTypeEnabled(AspectType.quincunx, true);
      expect(filter.allowsType(AspectType.quincunx), isTrue);
    });

    test('apply はもとのリストを変更しない', () {
      final aspects = <Aspect>[
        buildAspect(type: AspectType.trine),
        buildAspect(type: AspectType.septile),
      ];
      final filtered = AspectFilter.defaults()
          .withCategories(const <AspectCategory>[AspectCategory.major])
          .apply(aspects);

      expect(filtered, hasLength(1));
      expect(aspects, hasLength(2), reason: '計算結果が減っている');
    });
  });

  group('重複解決ポリシー（D-06）', () {
    /// 同一ペアに Trine と Trinovile が同時に成立した状態。
    List<Aspect> overlapping({double separation = 120.0}) => <Aspect>[
          buildAspect(
            type: AspectType.trinovile,
            actualSeparation: separation,
          ),
          buildAspect(type: AspectType.trine, actualSeparation: separation),
        ];

    test('既定は分類の優先度が高い側を主にする', () {
      const resolver = AspectOverlapResolver();
      final resolved = resolver.resolve(overlapping()).single;

      expect(resolved.primary.type, AspectType.trine);
      expect(resolved.hasOverlap, isTrue);
      expect(resolved.alternatives.single.type, AspectType.trinovile);
    });

    test('候補を破棄しない', () {
      const resolver = AspectOverlapResolver();
      final input = overlapping();
      final resolved = resolver.resolve(input);

      final total =
          resolved.fold<int>(0, (sum, item) => sum + item.all.length);
      expect(total, input.length, reason: 'アスペクトが失われている');
    });

    test('オーブ優先の方針も選べる', () {
      // Trinovile のほうがオーブが狭い状況を作る。
      final aspects = <Aspect>[
        buildAspect(type: AspectType.trine, actualSeparation: 121.0),
        buildAspect(type: AspectType.trinovile, actualSeparation: 121.0),
      ];
      // 同角度なのでオーブも同じ。分類優先で Trine が主になる。
      const byCategory = AspectOverlapResolver();
      expect(byCategory.resolve(aspects).single.primary.type, AspectType.trine);

      // オーブ優先でも同値なので分類で決まる。
      const byOrb = AspectOverlapResolver(
        policy: AspectOverlapPolicy.narrowestOrb,
      );
      expect(byOrb.resolve(aspects).single.primary.type, AspectType.trine);
    });

    test('オーブ優先では狭い側が主になる', () {
      // セミスクエア 45° とセクスタイル 60° が分離角 46° で同時成立した想定。
      final aspects = <Aspect>[
        buildAspect(type: AspectType.sextile, actualSeparation: 46.0),
        buildAspect(type: AspectType.semiSquare, actualSeparation: 46.0),
      ];

      const byOrb = AspectOverlapResolver(
        policy: AspectOverlapPolicy.narrowestOrb,
      );
      // セミスクエアのほうがオーブ 1.0 で狭い（セクスタイルは 14.0）。
      expect(
        byOrb.resolve(aspects).single.primary.type,
        AspectType.semiSquare,
      );

      // 分類優先ならメジャーのセクスタイルが主。
      const byCategory = AspectOverlapResolver();
      expect(
        byCategory.resolve(aspects).single.primary.type,
        AspectType.sextile,
      );
    });

    test('ペアごとにまとまる', () {
      final aspects = <Aspect>[
        buildAspect(from: natalSun, to: natalMoon, type: AspectType.trine),
        buildAspect(from: natalSun, to: natalMoon, type: AspectType.trinovile),
        buildAspect(
          from: natalSun,
          to: natalAscendant,
          type: AspectType.square,
        ),
      ];
      final resolved = const AspectOverlapResolver().resolve(aspects);

      expect(resolved, hasLength(2));
      final withOverlap = resolved.where((item) => item.hasOverlap).single;
      expect(withOverlap.to, natalMoon);
    });

    test('重複がなければ候補は空', () {
      final resolved = const AspectOverlapResolver()
          .resolve(<Aspect>[buildAspect(type: AspectType.square)]).single;
      expect(resolved.hasOverlap, isFalse);
      expect(resolved.alternatives, isEmpty);
      expect(resolved.all, hasLength(1));
    });

    test('空入力なら空', () {
      expect(const AspectOverlapResolver().resolve(<Aspect>[]), isEmpty);
    });
  });

  group('AspectOverlapPolicy', () {
    test('既定は分類優先', () {
      expect(
        AspectOverlapPolicy.defaultPolicy,
        AspectOverlapPolicy.categoryPriority,
      );
    });

    test('fromId で引け、未知の ID は拒否される', () {
      for (final policy in AspectOverlapPolicy.values) {
        expect(AspectOverlapPolicy.fromId(policy.id), policy);
      }
      expect(() => AspectOverlapPolicy.fromId('widest'), throwsArgumentError);
    });
  });
}
