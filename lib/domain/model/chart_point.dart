/// チャート上の感受点。
///
/// sealed class なので、取りうる種類はこのライブラリ内で閉じている。
/// 新しい種類（ノード・Lilith・Part of Fortune・小惑星）は Phase 2 で足す。
///
/// サインとサイン内度数は [longitude] から**導出する**。別々のフィールドとして
/// 保持すると食い違いが起こりうるため持たない。
/// 表示用の度分秒への丸めは presentation 層の責務で、ここでは丸めない。
library;

import '../../core/angle.dart';
import '../ephemeris/ephemeris_body.dart';
import 'angle_kind.dart';
import 'chart_point_ref.dart';
import 'chart_type.dart';
import 'zodiac_sign.dart';

/// 在室ハウス番号の下限・上限。
const int _minHouse = 1;
const int _maxHouse = 12;

sealed class ChartPoint {
  ChartPoint({
    required double longitude,
    this.house,
  }) : longitude = normalizeDegrees(longitude) {
    final house = this.house;
    if (house != null && (house < _minHouse || house > _maxHouse)) {
      throw ArgumentError.value(house, 'house', '在室ハウスは 1〜12 です');
    }
  }

  /// 黄経（0.0 以上 360.0 未満）。構築時に正規化される。
  final double longitude;

  /// 在室ハウス番号（1〜12）。未判定・定義上持たない場合は null。
  final int? house;

  /// JSON・保存データ用の内部 ID（英語固定）。
  String get id;

  /// 黄経が属するサイン。丸める前の値で判定する。
  ZodiacSign get sign => ZodiacSign.of(longitude);

  /// サイン内度数（0.0 以上 30.0 未満）。丸めない。
  double get degreeInSign => ZodiacSign.degreeInSign(longitude);

  /// アスペクトから参照するための識別子を作る。
  ChartPointRef refIn(ChartType chartType) =>
      ChartPointRef(chartType: chartType, pointId: id);
}

/// 主要 10 天体の位置。
///
/// キロンと小惑星は別の型（Phase 2 の `AsteroidPosition`）で扱う。
/// 計算エンジンの識別子としては同じ [EphemerisBody] だが、
/// 占星術上の分類が違うため型を分ける。
final class PlanetPosition extends ChartPoint {
  PlanetPosition({
    required this.body,
    required super.longitude,
    required this.latitude,
    required this.distanceAu,
    required this.longitudeSpeedPerDay,
    super.house,
  }) {
    if (!majorPlanets.contains(body)) {
      throw ArgumentError.value(
        body,
        'body',
        'PlanetPosition が扱うのは主要 10 天体だけです',
      );
    }
  }

  /// 主要 10 天体。これ以外は別の型で扱う。
  static const Set<EphemerisBody> majorPlanets = {
    EphemerisBody.sun,
    EphemerisBody.moon,
    EphemerisBody.mercury,
    EphemerisBody.venus,
    EphemerisBody.mars,
    EphemerisBody.jupiter,
    EphemerisBody.saturn,
    EphemerisBody.uranus,
    EphemerisBody.neptune,
    EphemerisBody.pluto,
  };

  final EphemerisBody body;

  /// 黄緯（度）。
  final double latitude;

  /// 地心距離（天文単位）。
  final double distanceAu;

  /// 黄経の日変化量（度／日）。
  final double longitudeSpeedPerDay;

  /// 逆行しているか。
  ///
  /// 黄経速度が負であること、という**天文学的事実**による判定。
  /// 「逆行天体のオーブを狭める」といった占星術的慣習はここに含めない。
  bool get isRetrograde => longitudeSpeedPerDay < 0;

  @override
  String get id => body.id;

  @override
  String toString() => 'PlanetPosition(${body.id}, '
      '${sign.id} $degreeInSign°, house: $house, '
      'retrograde: $isRetrograde)';
}

/// アングル（ASC / MC / DSC / IC / Vertex / Anti-Vertex）の位置。
final class AnglePosition extends ChartPoint {
  /// [house] は定義上のハウスを持たない種別にだけ使われる。
  ///
  /// ASC と DSC は方式によらず第 1 / 第 7 ハウスなので、渡した値は無視して
  /// 定義値を採る（docs/decisions.md の D-02）。
  /// MC / IC / Vertex / Anti-Vertex は渡した値をそのまま使う。
  AnglePosition({
    required this.kind,
    required super.longitude,
    int? house,
  }) : super(house: kind.definitionalHouse ?? house);

  /// 対向のアングルを導出する。
  ///
  /// DSC は ASC の、IC は MC の、Anti-Vertex は Vertex の 180° 反対。
  /// **エンジンへ問い合わせない。** 幾何学的定義から一意に決まるため、
  /// 問い合わせても同じ値が返るだけで、往復の誤差が増える余地があるだけ。
  ///
  /// [house] は導出先が定義上のハウスを持たない場合にだけ使われる
  /// （IC と Anti-Vertex。DSC は方式によらず第 7 ハウス）。
  factory AnglePosition.oppositeOf(AnglePosition source, {int? house}) {
    return AnglePosition(
      kind: source.kind.opposite,
      longitude: source.longitude + halfCircleDegrees,
      house: house,
    );
  }

  final AngleKind kind;

  /// エンジンの戻り値ではなく 180° で導出した点か。
  bool get isDerived => kind.isDerived;

  @override
  String get id => kind.id;

  @override
  String toString() => 'AnglePosition(${kind.id}, '
      '${sign.id} $degreeInSign°, house: $house, derived: $isDerived)';
}
