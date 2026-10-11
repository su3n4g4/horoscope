/// 出生地の候補になる地点 1 件。
///
/// **入力を楽にするためのものであって、計算の入力そのものではない。**
/// 選んだ結果は [BirthData] へ写し取られ、その後は [BirthData] だけが使われる。
/// 地点一覧を差し替えても、保存済みの出生情報は動かない。
///
/// 緯度・経度は同梱データの値をそのまま持つ（小数 4 桁 ≒ 11m）。
/// 出生時刻の分単位の誤差のほうがはるかに大きいので、この精度で足りる。
library;

/// 緯度の絶対値の上限。
const double maxLatitudeDegrees = 90.0;

/// 経度の絶対値の上限。
const double maxLongitudeDegrees = 180.0;

class Place {
  Place({
    required this.name,
    required this.admin1,
    required this.country,
    required this.latitude,
    required this.longitude,
    required this.timeZoneId,
    this.nameJa,
    this.reading,
  }) {
    if (name.isEmpty) {
      throw ArgumentError.value(name, 'name', '地名が空です');
    }
    if (timeZoneId.isEmpty) {
      throw ArgumentError.value(timeZoneId, 'timeZoneId', 'タイムゾーンが空です');
    }
    if (!latitude.isFinite || latitude.abs() > maxLatitudeDegrees) {
      throw ArgumentError.value(latitude, 'latitude', '緯度は -90〜90 です');
    }
    if (!longitude.isFinite || longitude.abs() > maxLongitudeDegrees) {
      throw ArgumentError.value(longitude, 'longitude', '経度は -180〜180 です');
    }
  }

  /// 英語表記の地名。同梱データの標準名。
  final String name;

  /// 日本語表記。同梱データに無ければ null。
  final String? nameJa;

  /// 読み仮名（ひらがな）。日本の地点だけが持つ。
  ///
  /// **変換前のかな入力で探せるようにするためのもの。**
  /// 「せんだい」と打った時点で当てたいので、漢字名だけでは足りない。
  /// 画面には出さない。
  final String? reading;

  /// 第 1 行政区画（都道府県・州）。無い国もあるので空文字がありうる。
  final String admin1;

  /// 国名（英語表記）。
  final String country;

  final double latitude;
  final double longitude;

  /// IANA タイムゾーン ID。例: `Asia/Tokyo`
  final String timeZoneId;

  /// 画面に出す主たる名前。日本語があればそちら。
  String get displayName => nameJa ?? name;

  /// 同名の地点を見分けるための補足。例: `Miyagi, Japan`
  String get qualifier =>
      admin1.isEmpty ? country : '$admin1, $country';

  /// [BirthData.placeName] に入れる文字列。
  ///
  /// 日本語名と英語名が別なら両方残す。保存データは後から読み返すので、
  /// どちらか一方だけだと照合しづらい。
  String get birthDataPlaceName {
    final japanese = nameJa;
    final head = japanese == null || japanese == name
        ? name
        : '$japanese ($name)';
    return '$head, $qualifier';
  }

  @override
  String toString() => '$displayName ($qualifier)';
}
