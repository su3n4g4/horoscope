/// 対象日時を前後させる単位。
///
/// トランジットとプログレスの日付移動で使う（docs/decisions.md の `D-12`。
/// 既定は 1 日）。
///
/// **移動は UTC 上で行う。** `hour` / `day` / `week` は固定長の時間
/// （1 日 = 24 時間）、`month` / `year` は暦の加算。壁時計時刻を基準に
/// 動かすわけではないので、DST のある地域では「1 日後」の現地時刻が
/// 1 時間ずれることがある。既定の基準地点（Asia/Tokyo）に DST は無い。
///
/// 暦の加算で行き先の月に同じ日が無い場合は**その月の末日へ丸める**
/// （1月31日 + 1か月 = 2月28日。3月3日へ送らない）。これは日付操作の
/// 取り決めで、占星術上の約束ではない。
library;

enum DateStep {
  hour('hour'),
  day('day'),
  week('week'),
  month('month'),
  year('year');

  const DateStep(this.id);

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// 既定の移動単位（`D-12`）。前後ボタンの体感が分かりやすい 1 日。
  static const DateStep defaultStep = DateStep.day;

  static DateStep fromId(String id) => values.firstWhere(
        (step) => step.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', '未知の移動単位です'),
      );

  /// [fromUtc] を [steps] 個ぶん進めた日時（UTC）。
  ///
  /// [steps] が負なら戻る。[fromUtc] は UTC でなければならない。
  DateTime advance(DateTime fromUtc, int steps) {
    if (!fromUtc.isUtc) {
      throw ArgumentError.value(
        fromUtc,
        'fromUtc',
        'UTC の DateTime である必要があります',
      );
    }

    return switch (this) {
      DateStep.hour => fromUtc.add(Duration(hours: steps)),
      DateStep.day => fromUtc.add(Duration(days: steps)),
      DateStep.week => fromUtc.add(Duration(days: 7 * steps)),
      DateStep.month => _addMonths(fromUtc, steps),
      DateStep.year => _addMonths(fromUtc, 12 * steps),
    };
  }
}

/// 暦の月を加算する。行き先の月に同じ日が無ければ末日へ丸める。
DateTime _addMonths(DateTime from, int months) {
  final zeroBased = from.month - 1 + months;
  final year = from.year + (zeroBased / 12).floor();
  // Dart の % は正の除数に対して非負を返すので、負の月数でも 0〜11 になる。
  final month = zeroBased % 12 + 1;
  final day = from.day <= _daysInMonth(year, month)
      ? from.day
      : _daysInMonth(year, month);

  return DateTime.utc(
    year,
    month,
    day,
    from.hour,
    from.minute,
    from.second,
    from.millisecond,
    from.microsecond,
  );
}

/// その月の日数。翌月 0 日 = 当月末日という DateTime の性質を使う。
int _daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;
