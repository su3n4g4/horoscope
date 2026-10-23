/// AI 出力に含める範囲。
///
/// **チャートの表示フィルタとは別の状態**（docs/ai-export-spec.md の原則）。
/// 円に出していない感受点やアスペクトを出力に含められるし、逆もできる。
/// 型は表示フィルタと同じものを使い回すが、**保持する実体が別**なので
/// 片方を動かしてももう片方は変わらない。
///
/// 既定は**計算した全件**。「AI へ渡すデータの完全性」（CLAUDE.md の優先順位
/// 5 位）が、円の読みやすさ（既定を軽くする `D-09`・`D-10`）より優先される。
/// 絞りたい場合に外す方向で操作する。
library;

import '../model/aspect.dart';
import '../model/horoscope_chart.dart';
import '../settings/aspect_filter.dart';
import '../settings/point_display_filter.dart';

class AiExportScope {
  const AiExportScope({required this.points, required this.aspects});

  /// 全件を含める既定。
  factory AiExportScope.all() => AiExportScope(
    points: PointDisplayFilter.all(),
    // 感受点どうしのアスペクトも含める。表示の既定（`D-07`）とは逆。
    aspects: const AspectFilter(includeSensitivePointPairs: true),
  );

  /// 出力に含める感受点。
  final PointDisplayFilter points;

  /// 出力に含めるアスペクト。
  final AspectFilter aspects;

  /// [chart] のうち出力に入る感受点の内部 ID。
  Set<String> includedPointIds(HoroscopeChart chart) => <String>{
    for (final point in chart.points)
      if (points.allows(point)) point.id,
  };

  /// このアスペクトを出力に入れるか。
  ///
  /// 種別のフィルタを通すだけでなく、**両端が出力に入っている**ことも要る。
  /// 片端だけ入っていると「位置が出力に無い点とのアスペクト」が並び、
  /// 受け取った側が相手の度数を知れない（`D-23` と同じ理由）。
  ///
  /// [pointIds] はクロスチャートでは両チャートぶんを渡す。
  bool allowsAspect(Aspect aspect, Set<String> pointIds) =>
      aspects.allows(aspect) &&
      pointIds.contains(aspect.from.pointId) &&
      pointIds.contains(aspect.to.pointId);

  AiExportScope copyWith({PointDisplayFilter? points, AspectFilter? aspects}) =>
      AiExportScope(
        points: points ?? this.points,
        aspects: aspects ?? this.aspects,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiExportScope &&
          other.points == points &&
          other.aspects == aspects;

  @override
  int get hashCode => Object.hash(points, aspects);
}
