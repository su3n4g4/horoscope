/// Part of Fortune の計算式。
///
/// アラビックパートの一種で、**完全に占星術的な構成物**。天体ではない。
/// 計算方式に流派があるので設定で切り替える（`astrology-reference` skill）。
///
/// 既定は [dayNightSwitching]（docs/decisions.md の D-05）。
library;

enum PartOfFortuneFormula {
  /// 昼夜で式を切り替える。
  ///
  /// 昼: `ASC + Moon - Sun` ／ 夜: `ASC + Sun - Moon`
  dayNightSwitching('dayNightSwitching'),

  /// 昼夜に関係なく昼式（`ASC + Moon - Sun`）を使う。
  fixedDayFormula('fixedDayFormula');

  const PartOfFortuneFormula(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// 昼夜の判定結果によって式が変わる方式か。
  ///
  /// [fixedDayFormula] では昼夜を判定しても結果に影響しないが、
  /// **判定自体は行って出力に含める**。どちらの方式で出した値かを
  /// 受け取った側が解釈できるようにするため。
  bool get dependsOnSect => this == dayNightSwitching;

  /// MVP の既定値（docs/decisions.md の D-05）。
  static const PartOfFortuneFormula defaultFormula =
      PartOfFortuneFormula.dayNightSwitching;

  static PartOfFortuneFormula fromId(String id) => values.firstWhere(
        (formula) => formula.id == id,
        orElse: () => throw ArgumentError.value(
          id,
          'id',
          '未知の Part of Fortune 方式です',
        ),
      );
}
