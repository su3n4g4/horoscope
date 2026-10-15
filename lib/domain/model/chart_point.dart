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
import '../settings/lilith_type.dart';
import '../settings/lunar_node_type.dart';
import '../settings/part_of_fortune_formula.dart';
import 'angle_kind.dart';
import 'asteroid_type.dart';
import 'chart_point_ref.dart';
import 'chart_type.dart';
import 'lunar_node_direction.dart';
import 'zodiac_sign.dart';

/// 在室ハウス番号の下限・上限。
const int _minHouse = 1;
const int _maxHouse = 12;

sealed class ChartPoint {
  ChartPoint({required double longitude, this.house})
    : longitude = normalizeDegrees(longitude) {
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

/// 黄経速度を持つ感受点。
///
/// 天体・小惑星・ノード・Lilith のように**実際に動くもの**がここに入る。
/// アングルや Part of Fortune は計算上の点で動きを持たないため含めない。
sealed class MovingChartPoint extends ChartPoint {
  MovingChartPoint({
    required super.longitude,
    required this.longitudeSpeedPerDay,
    super.house,
  });

  /// 黄経の日変化量（度／日）。
  final double longitudeSpeedPerDay;

  /// 逆行しているか。
  ///
  /// 黄経速度が負であること、という**天文学的事実**による判定。
  /// 「逆行天体のオーブを狭める」といった占星術的慣習はここに含めない。
  bool get isRetrograde => longitudeSpeedPerDay < 0;
}

/// エンジンが黄緯と地心距離まで返す天体の位置。
///
/// 主要 10 天体・小惑星・Chiron が属する。ノードと Lilith は軌道上の計算点で
/// 距離を持たないため、[MovingChartPoint] どまりでここには入らない。
sealed class BodyPosition extends MovingChartPoint {
  BodyPosition({
    required super.longitude,
    required this.latitude,
    required this.distanceAu,
    required super.longitudeSpeedPerDay,
    super.house,
  });

  /// 黄緯（度）。
  final double latitude;

  /// 地心距離（天文単位）。
  final double distanceAu;
}

/// 主要 10 天体の位置。
///
/// キロンと小惑星は別の型で扱う。計算エンジンの識別子としては同じ
/// [EphemerisBody] だが、占星術上の分類が違うため型を分ける。
final class PlanetPosition extends BodyPosition {
  PlanetPosition({
    required this.body,
    required super.longitude,
    required super.latitude,
    required super.distanceAu,
    required super.longitudeSpeedPerDay,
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

  @override
  String get id => body.id;

  @override
  String toString() =>
      'PlanetPosition(${body.id}, '
      '${sign.id} $degreeInSign°, house: $house, '
      'retrograde: $isRetrograde)';
}

/// 小惑星（セレス / パラス / ジュノー / ベスタ）の位置。
///
/// 表示 ON/OFF とアスペクト計算対象の ON/OFF を**別々に**設定できるようにする
/// 想定（`astrology-reference` skill）。その設定自体は Phase 4。
final class AsteroidPosition extends BodyPosition {
  AsteroidPosition({
    required this.asteroidType,
    required super.longitude,
    required super.latitude,
    required super.distanceAu,
    required super.longitudeSpeedPerDay,
    super.house,
  });

  final AsteroidType asteroidType;

  @override
  String get id => asteroidType.id;

  @override
  String toString() =>
      'AsteroidPosition(${asteroidType.id}, '
      '${sign.id} $degreeInSign°, house: $house, '
      'retrograde: $isRetrograde)';
}

/// キロンの位置。
///
/// ケンタウルス族で、4 大小惑星とは別扱いにする。[ai-export-spec] でも
/// 出力を分けており、表示 ON/OFF も小惑星とは独立した設定になる。
final class ChironPosition extends BodyPosition {
  ChironPosition({
    required super.longitude,
    required super.latitude,
    required super.distanceAu,
    required super.longitudeSpeedPerDay,
    super.house,
  });

  /// チャート上の感受点としての内部 ID。
  static const String pointId = 'chiron';

  /// 計算エンジンへの問い合わせ先。
  static const EphemerisBody body = EphemerisBody.chiron;

  @override
  String get id => pointId;

  @override
  String toString() =>
      'ChironPosition(${sign.id} $degreeInSign°, '
      'house: $house, retrograde: $isRetrograde)';
}

/// 月のノード（ノースノード / サウスノード）の位置。
///
/// チャート上の感受点としては「ノース」「サウス」の 2 つだが、
/// エンジンへの問い合わせ先は計算方式（True / Mean）で変わる。
/// **どちらの方式で出した値かを [nodeType] が保持する。**
final class LunarNodePosition extends MovingChartPoint {
  LunarNodePosition({
    required this.direction,
    required this.nodeType,
    required super.longitude,
    required super.longitudeSpeedPerDay,
    super.house,
  });

  /// サウスノードを導出する。
  ///
  /// エンジンはサウスノードを返さないので、ノースノードの 180° 反対として扱う。
  /// 速度はノード軸が一体で動くため同じ値を引き継ぐ。
  factory LunarNodePosition.southOf(LunarNodePosition north, {int? house}) {
    if (north.direction != LunarNodeDirection.north) {
      throw ArgumentError.value(
        north.direction,
        'north',
        'サウスノードはノースノードから導出します',
      );
    }
    return LunarNodePosition(
      direction: LunarNodeDirection.south,
      nodeType: north.nodeType,
      longitude: north.longitude + halfCircleDegrees,
      longitudeSpeedPerDay: north.longitudeSpeedPerDay,
      house: house,
    );
  }

  final LunarNodeDirection direction;

  /// 使用した計算方式。保存データと AI 出力に含める。
  final LunarNodeType nodeType;

  /// エンジンの戻り値ではなく 180° で導出した側か。
  bool get isDerived => direction.isDerived;

  @override
  String get id => direction.id;

  @override
  String toString() =>
      'LunarNodePosition(${direction.id}, ${nodeType.id}, '
      '${sign.id} $degreeInSign°, house: $house)';
}

/// Black Moon Lilith の位置。
///
/// チャート上の感受点は 1 つだが、方式によって**最大 30° 程度ずれる**。
/// **どの方式で出した値かを [type] が保持する。**これが無いと数値を解釈できない。
final class LilithPosition extends MovingChartPoint {
  LilithPosition({
    required this.type,
    required super.longitude,
    required super.longitudeSpeedPerDay,
    super.house,
  });

  /// チャート上の感受点としての内部 ID。方式によらず 1 つ。
  static const String pointId = 'lilith';

  /// 使用した計算方式。保存データと AI 出力に含める。
  final LilithType type;

  @override
  String get id => pointId;

  @override
  String toString() =>
      'LilithPosition(${type.id}, '
      '${sign.id} $degreeInSign°, house: $house)';
}

/// Part of Fortune（パート・オブ・フォーチュン）の位置。
///
/// アラビックパートの一種で、**完全に占星術的な構成物**。天体ではないので
/// 速度を持たず、[MovingChartPoint] には属さない。
///
/// 計算式に流派があるため、**使用した式と昼夜の判定結果を保持する。**
/// 昼夜の境界付近では流派によって結果が分かれるので、どちらで計算したかが
/// 分からないと受け取った側が解釈できない。
final class PartOfFortunePosition extends ChartPoint {
  PartOfFortunePosition({
    required this.formula,
    required this.isDayChart,
    required super.longitude,
    super.house,
  });

  /// ASC・太陽・月から算出する。
  ///
  /// 昼: `ASC + Moon - Sun` ／ 夜: `ASC + Sun - Moon`
  /// （[PartOfFortuneFormula.fixedDayFormula] では昼夜によらず昼式）
  ///
  /// 固定式でも昼夜の判定自体は行って [isDayChart] に残す。
  /// どちらの条件で出した値かを後から確認できるようにするため。
  factory PartOfFortunePosition.from({
    required PartOfFortuneFormula formula,
    required double ascendantLongitude,
    required double sunLongitude,
    required double moonLongitude,
    int? house,
  }) {
    final isDay = isDayChartFor(
      ascendantLongitude: ascendantLongitude,
      sunLongitude: sunLongitude,
    );
    final useDayFormula = isDay || !formula.dependsOnSect;

    final longitude = useDayFormula
        ? ascendantLongitude + moonLongitude - sunLongitude
        : ascendantLongitude + sunLongitude - moonLongitude;

    return PartOfFortunePosition(
      formula: formula,
      isDayChart: isDay,
      longitude: longitude,
      house: house,
    );
  }

  /// チャート上の感受点としての内部 ID。
  static const String pointId = 'partOfFortune';

  /// 太陽が地平線より上にあるか（= 昼のチャートか）。
  ///
  /// ハウス方式に依存しない判定（docs/decisions.md の D-05）。
  /// 根拠は**ハウスの定義そのもの**であって流派ではない。
  ///
  /// - 第 1 ハウスは ASC から始まり、黄道の進行方向へ第 6 ハウスまで続く。
  ///   この半球（ASC から 180° 先まで）が**地平線より下**
  /// - 第 7 ハウスは DSC から始まり、第 12 ハウスまでが**地平線より上**
  ///
  /// したがって ASC からの進行方向の距離が 180° 以上なら昼。
  ///
  /// 境界（太陽がちょうど ASC や DSC の上）は、既に採用している
  /// 「カスプ以上はそのカスプが始めるハウス」の慣習に揃える。
  /// 太陽が DSC ちょうど → 第 7 ハウス → 昼。ASC ちょうど → 第 1 ハウス → 夜。
  static bool isDayChartFor({
    required double ascendantLongitude,
    required double sunLongitude,
  }) {
    final offset = normalizeDegrees(sunLongitude - ascendantLongitude);
    return offset >= halfCircleDegrees;
  }

  /// 使用した計算式。
  final PartOfFortuneFormula formula;

  /// 判定に使った昼夜フラグ。固定式のときも記録する。
  final bool isDayChart;

  @override
  String get id => pointId;

  @override
  String toString() =>
      'PartOfFortunePosition(${formula.id}, '
      '${isDayChart ? '昼' : '夜'}, ${sign.id} $degreeInSign°, house: $house)';
}

/// アングル（ASC / MC / DSC / IC / Vertex / Anti-Vertex）の位置。
final class AnglePosition extends ChartPoint {
  /// [house] は定義上のハウスを持たない種別にだけ使われる。
  ///
  /// ASC と DSC は方式によらず第 1 / 第 7 ハウスなので、渡した値は無視して
  /// 定義値を採る（docs/decisions.md の D-02）。
  /// MC / IC / Vertex / Anti-Vertex は渡した値をそのまま使う。
  ///
  /// [definitionalHouse] を false にすると、ASC / DSC でも渡した [house] を
  /// そのまま使う。**他のチャートのハウスへ重ねて読む場合**に使う
  /// （ネイタルのハウスで読むトランジットの ASC など。`D-22`）。
  /// 「ASC は第 1 ハウスの起点」が成り立つのは自分のチャートの中だけで、
  /// 重ねた先のハウスはどこにでも来る。
  AnglePosition({
    required this.kind,
    required super.longitude,
    int? house,
    bool definitionalHouse = true,
  }) : super(
         house: definitionalHouse ? kind.definitionalHouse ?? house : house,
       );

  /// 対向のアングルを導出する。
  ///
  /// DSC は ASC の、IC は MC の、Anti-Vertex は Vertex の 180° 反対。
  /// **エンジンへ問い合わせない。** 幾何学的定義から一意に決まるため、
  /// 問い合わせても同じ値が返るだけで、往復の誤差が増える余地があるだけ。
  ///
  /// [house] は導出先が定義上のハウスを持たない場合にだけ使われる
  /// （IC と Anti-Vertex。DSC は方式によらず第 7 ハウス）。
  factory AnglePosition.oppositeOf(
    AnglePosition source, {
    int? house,
    bool definitionalHouse = true,
  }) {
    return AnglePosition(
      kind: source.kind.opposite,
      longitude: source.longitude + halfCircleDegrees,
      house: house,
      definitionalHouse: definitionalHouse,
    );
  }

  final AngleKind kind;

  /// エンジンの戻り値ではなく 180° で導出した点か。
  bool get isDerived => kind.isDerived;

  @override
  String get id => kind.id;

  @override
  String toString() =>
      'AnglePosition(${kind.id}, '
      '${sign.id} $degreeInSign°, house: $house, derived: $isDerived)';
}
