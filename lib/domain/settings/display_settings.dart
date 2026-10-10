/// 表示に関する設定をまとめたもの。
///
/// **計算設定（[CalculationSettings]）とは別物。**
/// こちらを変えてもチャートは計算し直さない。計算済みのものをどう見せるかだけを決める。
///
/// 保存の単位としてまとめてある。provider では感受点フィルタとアスペクト
/// フィルタを別々に持つが、保存と読み込みは 1 つの塊として扱う。
library;

import 'aspect_filter.dart';
import 'point_display_filter.dart';

class DisplaySettings {
  const DisplaySettings({
    required this.pointFilter,
    required this.aspectFilter,
  });

  /// docs/decisions.md の D-09 / D-10 で確定した既定値。
  factory DisplaySettings.defaults() => DisplaySettings(
        pointFilter: PointDisplayFilter.defaults(),
        aspectFilter: AspectFilter.defaults(),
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
