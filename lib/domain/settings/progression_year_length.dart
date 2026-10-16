/// セカンダリー・プログレスの「1 年」の長さ。
///
/// 基本則は**出生後 1 日 = 人生 1 年**だが、その「1 年」を何日とするかに
/// 流派がある（docs/decisions.md の `D-13`）。既定は恒星年。
///
/// 値は `astrology-reference` skill の表から取っている。**記憶から書き直さない。**
/// 差は数十年の進行で数時間程度だが、Progressed Moon は 1 日に約 13° 動くため
/// **0.5° 程度の違い**になり、オーブ 1° 未満のハーモニックでは成立判定が変わる。
///
/// どの方式を使ったかは `HoroscopeChart` と AI 出力に含める。
library;

enum ProgressionYearLength {
  /// 恒星年。天文学的な公転周期に対応する。**既定**（`D-13`）。
  siderealYear('siderealYear', 365.256363),

  /// トロピカル年。春分点基準。
  tropicalYear('tropicalYear', 365.242190),

  /// ユリウス年。単純な 365.25 日。
  julianYear('julianYear', 365.25);

  const ProgressionYearLength(this.id, this.days);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// 1 年の長さ（日）。`astrology-reference` skill の値。
  final double days;

  /// 既定値（`D-13`）。
  static const ProgressionYearLength defaultLength =
      ProgressionYearLength.siderealYear;

  static ProgressionYearLength fromId(String id) => values.firstWhere(
    (length) => length.id == id,
    orElse: () => throw ArgumentError.value(id, 'id', '未知の年長の方式です'),
  );
}
