/// Swiss Ephemeris による [EphemerisGateway] の実装。
///
/// アプリ内で `package:sweph` を import してよい唯一の場所。
/// エンジン固有の型（HeavenlyBody / Hsys / SwephFlag）は
/// このファイルの外へ出さない。
library;

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' show join;
import 'package:path_provider/path_provider.dart';
import 'package:sweph/sweph.dart';

import '../../core/julian_day.dart';
import '../../domain/ephemeris/ephemeris_body.dart';
import '../../domain/ephemeris/ephemeris_gateway.dart';
import '../../domain/settings/house_system.dart';

/// rootBundle から天体暦ファイルを読ませるためのアダプタ。
class _RootBundleAssetLoader with AssetLoader {
  @override
  Future<Uint8List> load(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List();
  }
}

class SwephEphemerisGateway implements EphemerisGateway {
  SwephEphemerisGateway();

  /// sweph パッケージが同梱する天体暦ファイル（西暦 1800〜2400 年）。
  ///
  /// - `sepl_18.se1` 主要惑星
  /// - `semo_18.se1` 月（オスキュレーティング Lilith にも必要）
  /// - `seas_18.se1` 小惑星（キロン・セレス・パラス・ジュノー・ベスタ）
  ///
  /// 読み込みに失敗すると Swiss Ephemeris は Moshier 近似へ自動フォールバックし、
  /// 小惑星とキロンが計算不能になる。そのため初期化時に実測して検証する。
  static const List<String> _epheAssets = <String>[
    'packages/sweph/assets/ephe/sepl_18.se1',
    'packages/sweph/assets/ephe/semo_18.se1',
    'packages/sweph/assets/ephe/seas_18.se1',
    'packages/sweph/assets/ephe/seleapsec.txt',
  ];

  /// 高精度な天体暦ファイルを使う。速度も併せて要求する。
  static const SwephFlag _baseFlags = SwephFlag.SEFLG_SWIEPH;

  EphemerisEngineInfo? _engineInfo;

  @override
  EphemerisEngineInfo get engineInfo {
    final info = _engineInfo;
    if (info == null) {
      throw const EphemerisException('天文計算エンジンが未初期化です');
    }
    return info;
  }

  @override
  Future<void> initialize() async {
    if (_engineInfo != null) return;
    try {
      // sweph はアセットから読んだ天体暦ファイルを一度ファイルシステムへ
      // 書き出してから Swiss Ephemeris に読ませる。
      // 既定の書き出し先は相対パス 'ephe_files' で、Android では
      // プロセスのカレントディレクトリが読み取り専用の '/' になるため失敗する。
      // アプリ専用の書き込み可能なディレクトリを明示する。
      final supportDirectory = await getApplicationSupportDirectory();
      final epheFilesPath = join(supportDirectory.path, 'ephe_files');

      await Sweph.init(
        epheAssets: _epheAssets,
        assetLoader: _RootBundleAssetLoader(),
        epheFilesPath: epheFilesPath,
      );
      _engineInfo = EphemerisEngineInfo(
        name: 'Swiss Ephemeris',
        version: Sweph.swe_version(),
        ephemerisFiles: List<String>.unmodifiable(
          _epheAssets.map((path) => path.split('/').last),
        ),
      );
    } on Object catch (error) {
      throw EphemerisException('天文計算エンジンの初期化に失敗しました', cause: error);
    }
  }

  @override
  Future<EphemerisPosition> position(
    JulianDay julianDay,
    EphemerisBody body, {
    Zodiac zodiac = Zodiac.tropical,
  }) async {
    _ensureInitialized();
    return _calculate(julianDay, body, zodiac);
  }

  @override
  Future<Map<EphemerisBody, EphemerisPosition>> positions(
    JulianDay julianDay,
    List<EphemerisBody> bodies, {
    Zodiac zodiac = Zodiac.tropical,
  }) async {
    _ensureInitialized();
    final result = <EphemerisBody, EphemerisPosition>{};
    for (final body in bodies) {
      result[body] = _calculate(julianDay, body, zodiac);
    }
    return result;
  }

  @override
  Future<EphemerisHouses> houses(
    JulianDay julianDay, {
    required double latitude,
    required double longitude,
    required HouseSystem system,
    Zodiac zodiac = Zodiac.tropical,
  }) async {
    _ensureInitialized();
    try {
      final data = Sweph.swe_houses_ex(
        julianDay.value,
        _flagsFor(zodiac),
        latitude,
        longitude,
        _hsysOf(system),
      );
      // swe_houses_ex の cusps は 1 始まり（cusps[0] は未使用）。
      final cusps = List<double>.generate(12, (i) => data.cusps[i + 1]);
      return EphemerisHouses(
        system: system,
        cusps: List<double>.unmodifiable(cusps),
        ascendant: data.ascmc[_ascmcAscendant],
        midheaven: data.ascmc[_ascmcMidheaven],
        armc: data.ascmc[_ascmcArmc],
        vertex: data.ascmc[_ascmcVertex],
        equatorialAscendant: data.ascmc[_ascmcEquatorialAscendant],
      );
    } on Object catch (error) {
      throw EphemerisException('ハウス計算に失敗しました', cause: error);
    }
  }

  EphemerisPosition _calculate(
    JulianDay julianDay,
    EphemerisBody body,
    Zodiac zodiac,
  ) {
    try {
      final coords = Sweph.swe_calc_ut(
        julianDay.value,
        _bodyOf(body),
        _flagsFor(zodiac) | SwephFlag.SEFLG_SPEED,
      );
      return EphemerisPosition(
        body: body,
        longitude: coords.longitude,
        latitude: coords.latitude,
        distanceAu: coords.distance,
        longitudeSpeedPerDay: coords.speedInLongitude,
        latitudeSpeedPerDay: coords.speedInLatitude,
        distanceSpeedPerDay: coords.speedInDistance,
      );
    } on Object catch (error) {
      throw EphemerisException('${body.id} の位置計算に失敗しました', cause: error);
    }
  }

  void _ensureInitialized() {
    if (_engineInfo == null) {
      throw const EphemerisException('天文計算エンジンが未初期化です');
    }
  }

  SwephFlag _flagsFor(Zodiac zodiac) => switch (zodiac) {
        Zodiac.tropical => _baseFlags,
        Zodiac.sidereal => _baseFlags | SwephFlag.SEFLG_SIDEREAL,
      };

  static HeavenlyBody _bodyOf(EphemerisBody body) => switch (body) {
        EphemerisBody.sun => HeavenlyBody.SE_SUN,
        EphemerisBody.moon => HeavenlyBody.SE_MOON,
        EphemerisBody.mercury => HeavenlyBody.SE_MERCURY,
        EphemerisBody.venus => HeavenlyBody.SE_VENUS,
        EphemerisBody.mars => HeavenlyBody.SE_MARS,
        EphemerisBody.jupiter => HeavenlyBody.SE_JUPITER,
        EphemerisBody.saturn => HeavenlyBody.SE_SATURN,
        EphemerisBody.uranus => HeavenlyBody.SE_URANUS,
        EphemerisBody.neptune => HeavenlyBody.SE_NEPTUNE,
        EphemerisBody.pluto => HeavenlyBody.SE_PLUTO,
        EphemerisBody.meanNode => HeavenlyBody.SE_MEAN_NODE,
        EphemerisBody.trueNode => HeavenlyBody.SE_TRUE_NODE,
        EphemerisBody.meanLilith => HeavenlyBody.SE_MEAN_APOG,
        EphemerisBody.osculatingLilith => HeavenlyBody.SE_OSCU_APOG,
        EphemerisBody.interpolatedLilith => HeavenlyBody.SE_INTP_APOG,
        EphemerisBody.chiron => HeavenlyBody.SE_CHIRON,
        EphemerisBody.ceres => HeavenlyBody.SE_CERES,
        EphemerisBody.pallas => HeavenlyBody.SE_PALLAS,
        EphemerisBody.juno => HeavenlyBody.SE_JUNO,
        EphemerisBody.vesta => HeavenlyBody.SE_VESTA,
      };

  static Hsys _hsysOf(HouseSystem system) => switch (system) {
        HouseSystem.placidus => Hsys.P,
        HouseSystem.wholeSign => Hsys.W,
        HouseSystem.equal => Hsys.A,
        HouseSystem.koch => Hsys.K,
        HouseSystem.campanus => Hsys.C,
        HouseSystem.regiomontanus => Hsys.R,
        HouseSystem.porphyry => Hsys.O,
      };

  // swe_houses_ex の ascmc 配列インデックス（Swiss Ephemeris の定義）。
  static const int _ascmcAscendant = 0;
  static const int _ascmcMidheaven = 1;
  static const int _ascmcArmc = 2;
  static const int _ascmcVertex = 3;
  static const int _ascmcEquatorialAscendant = 4;
}
