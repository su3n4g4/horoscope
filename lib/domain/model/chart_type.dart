/// チャート種別。
///
/// ネイタル／トランジット／プログレスは別機能ではなく、
/// 同一のホロスコープ閲覧機能におけるチャート種別の切替として扱う。
///
/// クロスチャートアスペクトでは `from` と `to` がどちらのチャートに属するかを
/// 必ず保持する。色だけで区別せず、この型をデータとして持ち回る。
///
/// [id] は JSON 出力・保存データで使う内部 ID。日本語表示名は presentation 層
/// （lib/presentation/l10n/astrology_labels.dart）にのみ置く。
library;

enum ChartType {
  /// 出生図。
  natal('natal'),

  /// 指定日時の実際の天体配置。
  transit('transit'),

  /// セカンダリー・プログレス（出生後 1 日 = 人生 1 年）。
  progressed('progressed');

  const ChartType(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// 対象日時を利用者が操作するチャートか。
  ///
  /// ネイタルは出生図そのものなので日付変更 UI を持たない。
  bool get hasTargetDateTime => this != ChartType.natal;

  static ChartType fromId(String id) => values.firstWhere(
        (type) => type.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知のチャート種別です'),
      );
}
