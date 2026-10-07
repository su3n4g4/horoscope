/// ハウスカスプの組み立てと在室ハウスの判定。
///
/// 計算エンジンが返す生のカスプ配列を [HouseCusp] へ移し替え、
/// 任意の黄経がどのハウスに入るかを判定する。
///
/// **素朴な大小比較で判定しない。** 0°/360° をまたぐハウスが必ず存在するため、
/// `cusp[n] <= longitude && longitude < cusp[n+1]` は破綻する。
/// カスプからの「進行方向の距離」で判定する（`astrology-reference` skill）。
library;

import '../../core/angle.dart';
import '../ephemeris/ephemeris_gateway.dart';
import '../model/angle_kind.dart';
import '../model/house_cusp.dart';
import '../settings/house_system.dart';

class HouseCalculator {
  const HouseCalculator();

  /// エンジンの戻り値から 12 件の [HouseCusp] を組み立てる。
  ///
  /// [EphemerisHouses.cusps] は 0 始まりの長さ 12（第 1 ハウスが `cusps[0]`）。
  /// ハウス番号は 1 始まりなので添字 +1 で対応づける。
  List<HouseCusp> cuspsFrom(EphemerisHouses houses) {
    final cusps = houses.cusps;
    if (cusps.length != houseCount) {
      throw ArgumentError.value(
        cusps.length,
        'houses.cusps',
        'カスプは $houseCount 件である必要があります',
      );
    }
    return List<HouseCusp>.generate(
      houseCount,
      (index) => HouseCusp(house: index + 1, longitude: cusps[index]),
      growable: false,
    );
  }

  /// [longitude] が入るハウス番号（1〜12）。
  ///
  /// 判定は「カスプ以上、次のカスプ未満」。カスプちょうどにある点は
  /// **そのカスプが始めるハウス**に属する（`astrology-reference` skill の慣習）。
  ///
  /// 各ハウスについて、カスプから黄道の進行方向（反時計回り）へ測った距離が
  /// そのハウスの幅より小さいかどうかで判定するため、0°/360° の跨ぎが
  /// そのまま扱える。
  int houseOf(double longitude, List<HouseCusp> cusps) {
    _requireTwelve(cusps);
    final target = normalizeDegrees(longitude);

    for (var index = 0; index < houseCount; index++) {
      final start = cusps[index].longitude;
      final end = cusps[(index + 1) % houseCount].longitude;

      final span = normalizeDegrees(end - start);
      final offset = normalizeDegrees(target - start);

      // span が 0 になるのは縮退したカスプ（同一黄経）のときだけ。
      // そのハウスには誰も入らないので次へ送る。
      if (span == 0.0) continue;
      if (offset < span) return cusps[index].house;
    }

    // 12 個のハウスは円を覆い尽くすので、ここへは到達しない。
    // 到達した場合はカスプ自体が壊れている。
    throw StateError(
      '黄経 $longitude° に対応するハウスがありません。'
      'カスプが円を覆っていない可能性があります: '
      '${cusps.map((cusp) => cusp.longitude).toList()}',
    );
  }

  /// アングルの在室ハウス番号。持たない場合は null。
  ///
  /// docs/decisions.md の D-02 と D-18 に従う。
  ///
  /// - ASC / DSC — どのハウス方式でも第 1 / 第 7。在室判定を通さない。
  ///   浮動小数の丸めで「ASC が第 12 ハウス」という自己矛盾が出るのを避ける
  /// - MC / IC — **四分割方式でのみ**第 10 / 第 4。
  ///   Whole Sign や Equal House では一致しないので在室判定を通す
  /// - Vertex / Anti-Vertex — 定義上のハウスを持たないので在室判定を通す
  int houseOfAngle({
    required AngleKind kind,
    required double longitude,
    required List<HouseCusp> cusps,
    required HouseSystem system,
  }) {
    final definitional = kind.definitionalHouse;
    if (definitional != null) return definitional;

    if (system.isQuadrant) {
      if (kind == AngleKind.midheaven) return 10;
      if (kind == AngleKind.ic) return 4;
    }

    return houseOf(longitude, cusps);
  }

  void _requireTwelve(List<HouseCusp> cusps) {
    if (cusps.length != houseCount) {
      throw ArgumentError.value(
        cusps.length,
        'cusps',
        'カスプは $houseCount 件である必要があります',
      );
    }
  }
}
