/// アスペクトの種別と定義。
///
/// 角度・既定オーブ・harmonic number は `astrology-reference` skill の表から取る。
/// **記憶から書かない。**
///
/// 角度は skill が示す式をそのまま除算で書く。7 ハーモニックは循環小数なので、
/// 小数リテラルで近似すると精度が落ちる。5・9 ハーモニックも、割り切れるものを
/// 含めて式のまま保つことで「どこから来た数値か」がコード上で追える。
///
/// この制約は aspect_definition_test.dart が機械的に検査している
/// （ソースに近似リテラルが現れないこと）。
///
/// **同じ角度の種別が共存する。** `trine` と `trinovile` はどちらも 120°。
/// 幾何学的な角度（[exactAngle]）と占星術的な分類（[category]）を
/// 別の軸として持つため、これが矛盾にならない。
library;

import '../../core/angle.dart';
import 'aspect_category.dart';

enum AspectType {
  // --- メジャー（慣習。どれをメジャーとするかは流派による） ---
  conjunction('conjunction', 0.0, AspectCategory.major, 1, 8.0),
  sextile('sextile', fullCircleDegrees / 6, AspectCategory.major, 6, 5.0),
  square('square', fullCircleDegrees / 4, AspectCategory.major, 4, 7.0),
  trine('trine', fullCircleDegrees / 3, AspectCategory.major, 3, 7.0),
  opposition('opposition', fullCircleDegrees / 2, AspectCategory.major, 2, 8.0),

  // --- マイナー ---
  semiSextile(
    'semiSextile',
    fullCircleDegrees / 12,
    AspectCategory.minor,
    12,
    2.0,
  ),
  semiSquare('semiSquare', fullCircleDegrees / 8, AspectCategory.minor, 8, 2.0),
  sesquiquadrate(
    'sesquiquadrate',
    fullCircleDegrees * 3 / 8,
    AspectCategory.minor,
    8,
    2.0,
  ),
  quincunx(
    'quincunx',
    fullCircleDegrees * 5 / 12,
    AspectCategory.minor,
    12,
    3.0,
  ),

  // --- 5 ハーモニック（Kepler 由来） ---
  decile('decile', fullCircleDegrees / 10, AspectCategory.harmonic5, 10, 1.5),
  quintile('quintile', fullCircleDegrees / 5, AspectCategory.harmonic5, 5, 2.0),
  tredecile(
    'tredecile',
    fullCircleDegrees * 3 / 10,
    AspectCategory.harmonic5,
    10,
    1.5,
  ),
  biQuintile(
    'biQuintile',
    fullCircleDegrees * 2 / 5,
    AspectCategory.harmonic5,
    5,
    2.0,
  ),

  // --- 7 ハーモニック（循環小数。必ず式のまま） ---
  septile('septile', fullCircleDegrees / 7, AspectCategory.harmonic7, 7, 1.0),
  biseptile(
    'biseptile',
    fullCircleDegrees * 2 / 7,
    AspectCategory.harmonic7,
    7,
    1.0,
  ),
  triseptile(
    'triseptile',
    fullCircleDegrees * 3 / 7,
    AspectCategory.harmonic7,
    7,
    1.0,
  ),

  // --- 9 ハーモニック ---
  novile('novile', fullCircleDegrees / 9, AspectCategory.harmonic9, 9, 1.0),
  binovile(
    'binovile',
    fullCircleDegrees * 2 / 9,
    AspectCategory.harmonic9,
    9,
    1.0,
  ),
  trinovile(
    'trinovile',
    fullCircleDegrees * 3 / 9,
    AspectCategory.harmonic9,
    9,
    1.0,
  ),
  quadranovile(
    'quadranovile',
    fullCircleDegrees * 4 / 9,
    AspectCategory.harmonic9,
    9,
    1.0,
  );

  const AspectType(
    this.id,
    this.exactAngle,
    this.category,
    this.harmonic,
    this.defaultOrbDegrees,
  );

  /// JSON・保存データ用の内部 ID（英語固定）。
  final String id;

  /// 正確な角度（0.0 以上 180.0 以下）。
  ///
  /// 分離角は方向を持たない 0〜180 の値なので、理論角度もこの範囲に収まる。
  final double exactAngle;

  /// 占星術的な分類。
  final AspectCategory category;

  /// harmonic number。円を何分割した角度か。
  final int harmonic;

  /// ネイタル用の既定オーブ（度）。
  ///
  /// **実際の判定では必ず `OrbProfile` を経由する。** ここは初期値の出どころで
  /// あって、判定に直接使う値ではない。チャート種別ごとに差し替わる。
  final double defaultOrbDegrees;

  /// このカテゴリに属する種別。
  static List<AspectType> inCategory(AspectCategory category) =>
      values.where((type) => type.category == category).toList();

  static AspectType fromId(String id) => values.firstWhere(
    (type) => type.id == id,
    orElse: () => throw ArgumentError.value(id, 'id', '未知のアスペクト種別です'),
  );
}
