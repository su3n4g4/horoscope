/// 出生情報。
///
/// 出生時刻は**壁時計時刻**（その土地で時計が示していた時刻）として保持する。
/// UTC 化は [TimeZoneService.resolve] の責務で、このモデルは変換を行わない。
/// 端末のローカルタイムゾーンや固定オフセットは一切使わない。
///
/// MVP では 1 件しか扱わないが、[id] を持たせて複数件を並べられる構造にしてある
/// （docs/decisions.md の D-03）。永続化と複数件の UI は Phase 4。
library;

/// 緯度の絶対値の上限。
const double _maxLatitudeDegrees = 90.0;

/// 経度の絶対値の上限。180° は日付変更線上で有効な値なので含める。
const double _maxLongitudeDegrees = 180.0;

class BirthData {
  BirthData({
    required this.id,
    required this.name,
    required this.localWallClock,
    required this.timeZoneId,
    required this.placeName,
    required this.latitude,
    required this.longitude,
  }) {
    if (id.isEmpty) {
      throw ArgumentError.value(id, 'id', '空にできません');
    }
    if (localWallClock.isUtc) {
      throw ArgumentError.value(
        localWallClock,
        'localWallClock',
        '壁時計時刻として扱うため isUtc は false である必要があります',
      );
    }
    if (timeZoneId.isEmpty) {
      throw ArgumentError.value(timeZoneId, 'timeZoneId', '空にできません');
    }
    if (!latitude.isFinite ||
        latitude < -_maxLatitudeDegrees ||
        latitude > _maxLatitudeDegrees) {
      throw ArgumentError.value(latitude, 'latitude', '緯度は -90〜90 の範囲です');
    }
    if (!longitude.isFinite ||
        longitude < -_maxLongitudeDegrees ||
        longitude > _maxLongitudeDegrees) {
      throw ArgumentError.value(longitude, 'longitude', '経度は -180〜180 の範囲です');
    }
  }

  /// 複数件を区別するための識別子。保存データのキーになる。
  final String id;

  /// 表示用の名前。空文字を許す（MVP では自分の 1 件だけなので未入力がありうる）。
  final String name;

  /// 出生地の壁時計時刻。**UTC ではない。**
  ///
  /// `isUtc == true` の [DateTime] は誤用として拒否している。
  final DateTime localWallClock;

  /// 出生地の IANA タイムゾーン ID。例: `Asia/Tokyo`
  ///
  /// ここでは空でないことしか検査しない。tzdata に存在するかどうかは
  /// [TimeZoneService.resolve] が解決時に判定して例外を投げる。
  /// 入力時の候補提示と検証は presentation 層の責務（Phase 4）。
  final String timeZoneId;

  /// 表示用の地名。計算には使わない。
  final String placeName;

  /// 緯度（北が正、-90〜90）。
  final double latitude;

  /// 経度（東が正、-180〜180）。
  final double longitude;

  BirthData copyWith({
    String? id,
    String? name,
    DateTime? localWallClock,
    String? timeZoneId,
    String? placeName,
    double? latitude,
    double? longitude,
  }) {
    return BirthData(
      id: id ?? this.id,
      name: name ?? this.name,
      localWallClock: localWallClock ?? this.localWallClock,
      timeZoneId: timeZoneId ?? this.timeZoneId,
      placeName: placeName ?? this.placeName,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BirthData &&
          other.id == id &&
          other.name == name &&
          other.localWallClock == localWallClock &&
          other.timeZoneId == timeZoneId &&
          other.placeName == placeName &&
          other.latitude == latitude &&
          other.longitude == longitude;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        localWallClock,
        timeZoneId,
        placeName,
        latitude,
        longitude,
      );

  @override
  String toString() => 'BirthData(id: $id, name: $name, '
      'localWallClock: $localWallClock, timeZoneId: $timeZoneId, '
      'placeName: $placeName, latitude: $latitude, longitude: $longitude)';
}
