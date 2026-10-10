/// 表示に関する設定をまとめたもの。
///
/// **計算設定（[CalculationSettings]）とは別物。**
/// こちらを変えてもチャートは計算し直さない。計算済みのものをどう見せるかだけを決める。
///
/// 保存の単位としてまとめてある。provider では感受点フィルタとアスペクト
/// フィルタを別々に持つが、保存と読み込みは 1 つの塊として扱う。
library;

import '../model/aspect_category.dart';
import 'aspect_filter.dart';
import 'point_display_filter.dart';

class DisplaySettings {
  const DisplaySettings({
    required this.pointFilter,
    required this.aspectFilter,
  });

  /// docs/decisions.md の D-09 / D-10 で確定した既定値。
  ///
  /// アスペクト線は**メジャーのみ**から始める（D-10）。7H・9H はオーブが狭い
  /// ぶん本数が多く、全部引くと円の中が埋まる。深い読みの練習では
  /// 「カテゴリを切り替えて見比べる」操作自体が目的なので、初期状態を
  /// 最小にして切替の効果が分かるようにする。
  ///
  /// `AspectFilter.defaults()` 側は全カテゴリ有効のまま。あちらは
  /// 「絞り込みをしていない素の状態」で、一覧や AI 出力の基準になる。
  factory DisplaySettings.defaults() => DisplaySettings(
        pointFilter: PointDisplayFilter.defaults(),
        aspectFilter: AspectFilter.defaults()
            .withCategories(const <AspectCategory>[AspectCategory.major]),
      );

  final PointDisplayFilter pointFilter;
  final AspectFilter aspectFilter;

  DisplaySettings copyWith({
    PointDisplayFilter? pointFilter,
    AspectFilter? aspectFilter,
  }) {
    return DisplaySettings(
      pointFilter: pointFilter ?? this.pointFilter,
      aspectFilter: aspectFilter ?? this.aspectFilter,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DisplaySettings &&
          other.pointFilter == pointFilter &&
          other.aspectFilter == aspectFilter;

  @override
  int get hashCode => Object.hash(pointFilter, aspectFilter);
}
