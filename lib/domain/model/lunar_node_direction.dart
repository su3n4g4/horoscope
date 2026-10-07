/// 月のノードの向き。
///
/// 黄道と白道の交点のうち、月が南から北へ抜ける側が North Node。
/// South Node は常にその 180° 反対にある。
///
/// Swiss Ephemeris は South Node を直接返さないため、North Node から導出する
/// （`astrology-reference` skill）。どちらの計算方式（True / Mean）を使ったかは
/// [LunarNodeType] が別に保持する。
///
/// [id] は JSON 出力・保存データで使う内部 ID。
library;

enum LunarNodeDirection {
  north('northNode'),
  south('southNode');

  const LunarNodeDirection(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// エンジンの戻り値ではなく 180° で導出した側か。
  bool get isDerived => this == south;

  /// 180° 反対の向き。
  LunarNodeDirection get opposite =>
      this == north ? LunarNodeDirection.south : LunarNodeDirection.north;

  static LunarNodeDirection fromId(String id) => values.firstWhere(
        (direction) => direction.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知のノードの向きです'),
      );
}
