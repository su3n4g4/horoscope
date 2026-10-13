/// ホロスコープ円の座標計算。
///
/// **描画のための計算はここに置き、ドメインモデルには持ち込まない**
/// （CLAUDE.md）。`dart:ui` の [Offset] は使うが、占星術の判断は一切しない。
///
/// 画面上の向きは西洋占星術の慣習に合わせる。
///
/// - ASC を左（9 時の方向）に置く
/// - 黄経が増える向きを**反時計回り**にする
/// - その結果 MC がほぼ上、IC がほぼ下、DSC が右に来る
///
/// Flutter のキャンバスは y が下向きなので、角度は +x 軸から**時計回り**に
/// 増える。黄道を反時計回りに見せるには角度を減らす向きに写す。
library;

import 'dart:math' as math;
import 'dart:ui';

/// 円周上の位置を表す角度（ラジアン）。
///
/// [longitude] の黄経を、[ascendantLongitude] を左端とする画面角度へ写す。
double screenAngleFor({
  required double longitude,
  required double ascendantLongitude,
}) {
  final offset = _normalize(longitude - ascendantLongitude);
  return math.pi - offset * math.pi / 180.0;
}

/// 中心から [radius] 離れた、[angle] 方向の点。
Offset pointOnCircle(Offset center, double radius, double angle) {
  return Offset(
    center.dx + radius * math.cos(angle),
    center.dy + radius * math.sin(angle),
  );
}

/// 円の各層の半径。外側から内側へ。
///
/// 比率は素案。見た目を確かめてから調整する前提の値。
///
/// 二重円（[WheelLayout.biWheel]）では天体の環が 2 本になるので、内側の環を
/// 中心寄りへ下げ、ハウス環とアスペクト円もそのぶん縮める。
/// **外側の環が後から来たチャート**（トランジット）で、内側が土台
/// （ネイタル）。チャート上の内外がデータ上の `from` / `to` と一致する。
class WheelLayout {
  const WheelLayout(this.radius) : isBiWheel = false;

  /// 二重円の配分。
  const WheelLayout.biWheel(this.radius) : isBiWheel = true;

  /// 円全体の半径（px）。
  final double radius;

  /// 天体の環が 2 本あるか。
  final bool isBiWheel;

  /// サイン環の外縁。
  double get signOuter => radius;

  /// サイン環の内縁。
  double get signInner => radius * 0.86;

  /// サイン記号を置く半径。
  double get signGlyph => radius * 0.93;

  /// 天体記号を置く半径（二重円では内側の環）。
  double get planetGlyph => radius * (isBiWheel ? 0.64 : 0.74);

  /// 天体から黄経目盛りへ引く線の外側の端。
  double get planetTickOuter => radius * (isBiWheel ? 0.72 : 0.86);

  /// 天体から黄経目盛りへ引く線の内側の端。
  double get planetTickInner => radius * (isBiWheel ? 0.69 : 0.82);

  /// 二重円の外側の環に天体記号を置く半径。
  double get outerPlanetGlyph => radius * 0.79;

  /// 外側の環の目盛り（外端）。サイン環の内縁から内へ引く。
  double get outerPlanetTickOuter => radius * 0.86;

  /// 外側の環の目盛り（内端）。
  double get outerPlanetTickInner => radius * 0.83;

  /// 2 つの環を隔てる円。二重円のときだけ描く。
  double get ringSeparator => radius * 0.72;

  /// ハウス環の外縁（単円ではサイン環の内縁）。
  double get houseOuter => radius * (isBiWheel ? 0.72 : 0.86);

  /// ハウス環の内縁。アスペクト線はこの内側に描く。
  double get houseInner => radius * (isBiWheel ? 0.48 : 0.58);

  /// ハウス番号を置く半径。
  double get houseNumber => radius * (isBiWheel ? 0.52 : 0.62);

  /// アスペクト線を引く円の半径。
  double get aspectCircle => radius * (isBiWheel ? 0.46 : 0.56);

  /// 天体記号が重ならないために要する最小の角度差（度）。
  ///
  /// 記号の幅を円弧の長さに見立てて求める。半径が小さいほど
  /// 必要な角度差は大きくなるので、二重円の外側の環では
  /// [atRadius] にその環の半径を渡す。
  double minimumGlyphSeparationDegrees(double glyphWidth, {double? atRadius}) {
    final glyphCircle = atRadius ?? planetGlyph;
    if (glyphCircle <= 0) return 0.0;
    final radians = glyphWidth / glyphCircle;
    return radians * 180.0 / math.pi;
  }
}

/// 重ならないように広げた黄経の並び。
///
/// 近すぎる記号どうしを押し広げる。**元の黄経は変えない。** 返すのは
/// 「記号をどこに描くか」であって、天体の位置そのものではない。
///
/// [longitudes] は任意の順序でよい。戻り値は入力と同じ順序で、
/// 各要素が対応する表示用の黄経。
///
/// **黄経の順序を入れ替えない。** 押し合いで記号が追い越すと、
/// どの目盛りがどの記号に対応するのか読めなくなる。
/// 円周上で最も空いている場所を切れ目にして一列に並べ直し、
/// 前から順に最小間隔を満たすよう後ろへ送ることで順序を保つ。
List<double> spreadLongitudes(
  List<double> longitudes, {
  required double minimumSeparationDegrees,
}) {
  if (longitudes.length < 2) {
    return longitudes.map(_normalize).toList(growable: false);
  }

  final count = longitudes.length;
  final normalized = longitudes.map(_normalize).toList(growable: false);
  final capacity = 360.0 / count;

  // 全部を最小間隔で並べられないなら均等割りにする。
  if (minimumSeparationDegrees >= capacity) {
    return _evenlyDistributed(normalized, capacity);
  }

  final order = _indicesSortedByLongitude(normalized);

  // 円周上で最も広く空いている隙間を探し、その直後を列の先頭にする。
  // 一番余裕のあるところを切れ目にすると、押し出しが一周して
  // 先頭にぶつかる可能性が最も低くなる。
  var cutRank = 0;
  var widestGap = -1.0;
  for (var rank = 0; rank < count; rank++) {
    final current = normalized[order[rank]];
    final next = normalized[order[(rank + 1) % count]];
    final gap = _normalize(next - current);
    if (gap > widestGap) {
      widestGap = gap;
      cutRank = (rank + 1) % count;
    }
  }

  // 切れ目から一列に展開する（0〜360 の折り返しをほどく）。
  final sorted = <int>[
    for (var step = 0; step < count; step++) order[(cutRank + step) % count],
  ];
  final base = normalized[sorted.first];
  final original = <double>[
    for (final index in sorted) base + _normalize(normalized[index] - base),
  ];

  // 前から順に最小間隔を満たすまで後ろへ送る。順序は入れ替わらない。
  final placed = <double>[...original];
  for (var step = 1; step < count; step++) {
    final minimum = placed[step - 1] + minimumSeparationDegrees;
    if (placed[step] < minimum) placed[step] = minimum;
  }

  // 一周を超えてしまったら均等割りへ落とす。
  if (placed.last - placed.first > 360.0 - minimumSeparationDegrees) {
    return _evenlyDistributed(normalized, capacity);
  }

  // 全体が後ろへ流れないよう、移動量の平均ぶん戻す。
  var totalShift = 0.0;
  for (var step = 0; step < count; step++) {
    totalShift += placed[step] - original[step];
  }
  final recenter = totalShift / count;

  final result = List<double>.filled(count, 0.0);
  for (var step = 0; step < count; step++) {
    result[sorted[step]] = _normalize(placed[step] - recenter);
  }
  return List<double>.unmodifiable(result);
}

/// 円周に等間隔で並べる。最小間隔を満たせない数のときの逃げ道。
List<double> _evenlyDistributed(List<double> normalized, double capacity) {
  final order = _indicesSortedByLongitude(normalized);
  final anchor = normalized[order.first];
  final result = List<double>.filled(normalized.length, 0.0);
  for (var rank = 0; rank < order.length; rank++) {
    result[order[rank]] = _normalize(anchor + rank * capacity);
  }
  return List<double>.unmodifiable(result);
}

/// 角度（度）を 0 以上 360 未満へ正規化する。
///
/// core の `normalizeDegrees` と同じ働きだが、presentation 層が
/// domain の都合に引きずられないようここに持つ。
double _normalize(double degrees) {
  if (!degrees.isFinite) return 0.0;
  final result = degrees % 360.0;
  if (result >= 360.0 || result < 0.0) return 0.0;
  return result;
}

List<int> _indicesSortedByLongitude(List<double> longitudes) {
  final indices = List<int>.generate(longitudes.length, (index) => index);
  indices.sort((a, b) => longitudes[a].compareTo(longitudes[b]));
  return indices;
}
