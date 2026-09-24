/// 天文計算エンジンへのポート（抽象）。
///
/// アプリ内で Swiss Ephemeris に触れてよいのは、このインターフェースの
/// infrastructure 実装だけ。UI・domain・application からは
/// エンジン固有の型・定数・例外が一切見えないようにする。
/// この制約は test/architecture/layer_boundaries_test.dart で機械的に検証している。
library;

import '../../core/julian_day.dart';
import '../settings/house_system.dart';
import 'ephemeris_body.dart';

/// 黄道座標系。
///
/// トロピカルとサイデリアルは「天文計算上の座標系の違い」であり、
/// どちらが正しいかという占星術上の主張ではない。MVP の既定はトロピカル。
enum Zodiac {
  tropical('tropical'),
  sidereal('sidereal');

  const Zodiac(this.id);
  final String id;
}

/// 1 天体の計算結果（黄道座標）。
class EphemerisPosition {
  const EphemerisPosition({
    required this.body,
    required this.longitude,
    required this.latitude,
    required this.distanceAu,
    required this.longitudeSpeedPerDay,
    required this.latitudeSpeedPerDay,
    required this.distanceSpeedPerDay,
  });

  final EphemerisBody body;

  /// 黄経（0.0 〜 360.0 未満）。
  final double longitude;

  /// 黄緯（度）。
  final double latitude;

  /// 地心距離（天文単位）。
  final double distanceAu;

  /// 黄経の日変化量（度／日）。負なら逆行。
  final double longitudeSpeedPerDay;

  final double latitudeSpeedPerDay;
  final double distanceSpeedPerDay;

  /// 逆行しているか。
  ///
  /// 黄経速度の符号による天文学的な判定であり、
  /// ステーション付近の扱いなど占星術上の慣習は含まない。
  bool get isRetrograde => longitudeSpeedPerDay < 0;
}

/// ハウスカスプとアングルの計算結果。
class EphemerisHouses {
  const EphemerisHouses({
    required this.system,
    required this.cusps,
    required this.ascendant,
    required this.midheaven,
    required this.armc,
    required this.vertex,
    required this.equatorialAscendant,
  });

  final HouseSystem system;

  /// 第 1 〜 第 12 ハウスのカスプ黄経。長さ 12 の 0 始まりリスト。
  /// `cusps[0]` が第 1 ハウス。
  final List<double> cusps;

  final double ascendant;
  final double midheaven;

  /// 天球子午線の赤経。Vertex 等の再計算やハウス位置判定に使う。
  final double armc;

  final double vertex;
  final double equatorialAscendant;

  /// 指定ハウス（1〜12）のカスプ黄経。
  double cuspOf(int houseNumber) {
    if (houseNumber < 1 || houseNumber > 12) {
      throw RangeError.range(houseNumber, 1, 12, 'houseNumber');
    }
    return cusps[houseNumber - 1];
  }
}

/// エンジンの素性。AI 出力の metadata に載せる。
class EphemerisEngineInfo {
  const EphemerisEngineInfo({
    required this.name,
    required this.version,
    required this.ephemerisFiles,
  });

  /// 例: `Swiss Ephemeris`
  final String name;

  /// 例: `2.10.03`
  final String version;

  /// 実際に読み込めた天体暦ファイル名。
  /// これが空だと Moshier 解析近似へフォールバックしており、
  /// 小惑星・キロンが計算できない。
  final List<String> ephemerisFiles;
}

/// 天文計算エンジンが利用できないときに投げる例外。
class EphemerisException implements Exception {
  const EphemerisException(this.message, {this.cause});

  final String message;

  /// 元の例外。診断に不可欠なので必ず [toString] に含める。
  final Object? cause;

  @override
  String toString() => cause == null
      ? 'EphemerisException: $message'
      : 'EphemerisException: $message\n  原因: $cause';
}

/// 天体位置とハウスを計算するポート。
abstract interface class EphemerisGateway {
  /// エンジンを初期化する。他のメソッド呼び出し前に完了している必要がある。
  Future<void> initialize();

  /// 初期化済みなら素性を返す。未初期化なら [EphemerisException]。
  EphemerisEngineInfo get engineInfo;

  /// 1 天体の位置を計算する。
  Future<EphemerisPosition> position(
    JulianDay julianDay,
    EphemerisBody body, {
    Zodiac zodiac = Zodiac.tropical,
  });

  /// 複数天体の位置をまとめて計算する。
  ///
  /// 戻り値のキー順は [bodies] の順序を保つ。
  Future<Map<EphemerisBody, EphemerisPosition>> positions(
    JulianDay julianDay,
    List<EphemerisBody> bodies, {
    Zodiac zodiac = Zodiac.tropical,
  });

  /// ハウスカスプとアングルを計算する。
  ///
  /// [latitude] は北緯が正、[longitude] は東経が正。
  Future<EphemerisHouses> houses(
    JulianDay julianDay, {
    required double latitude,
    required double longitude,
    required HouseSystem system,
    Zodiac zodiac = Zodiac.tropical,
  });
}
