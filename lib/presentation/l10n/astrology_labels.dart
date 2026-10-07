/// 内部 ID → 日本語表示名の対応表。
///
/// ドメインの enum は英語 ID のみを持ち、表示名は必ずここを経由する。
/// 将来の多言語化は、このファイルと同じ形の別実装を差し替えるだけで済む。
library;

import '../../domain/ephemeris/ephemeris_body.dart';
import '../../domain/model/angle_kind.dart';
import '../../domain/model/chart_type.dart';

import '../../domain/model/zodiac_sign.dart';
import '../../domain/settings/house_system.dart';
import '../../domain/settings/lilith_type.dart';
import '../../domain/settings/lunar_node_type.dart';
import '../../domain/settings/part_of_fortune_formula.dart';

/// Part of Fortune の計算方式の日本語表示名。
const Map<PartOfFortuneFormula, String> partOfFortuneFormulaLabelsJa = {
  PartOfFortuneFormula.dayNightSwitching: '昼夜切替',
  PartOfFortuneFormula.fixedDayFormula: '固定（昼式）',
};

/// アングルの日本語表示名。
const Map<AngleKind, String> angleKindLabelsJa = {
  AngleKind.ascendant: 'ASC（アセンダント）',
  AngleKind.midheaven: 'MC（ミッドヘブン）',
  AngleKind.descendant: 'DSC（ディセンダント）',
  AngleKind.ic: 'IC',
  AngleKind.vertex: 'Vertex（バーテックス）',
  AngleKind.antiVertex: 'Anti-Vertex（アンチバーテックス）',
};

/// チャート種別の日本語表示名。
const Map<ChartType, String> chartTypeLabelsJa = {
  ChartType.natal: 'ネイタル',
  ChartType.transit: 'トランジット',
  ChartType.progressed: 'プログレス',
};

/// サインの日本語表示名。
const Map<ZodiacSign, String> zodiacSignLabelsJa = {
  ZodiacSign.aries: '牡羊座',
  ZodiacSign.taurus: '牡牛座',
  ZodiacSign.gemini: '双子座',
  ZodiacSign.cancer: '蟹座',
  ZodiacSign.leo: '獅子座',
  ZodiacSign.virgo: '乙女座',
  ZodiacSign.libra: '天秤座',
  ZodiacSign.scorpio: '蠍座',
  ZodiacSign.sagittarius: '射手座',
  ZodiacSign.capricorn: '山羊座',
  ZodiacSign.aquarius: '水瓶座',
  ZodiacSign.pisces: '魚座',
};

/// 天体・計算点の日本語表示名。
const Map<EphemerisBody, String> ephemerisBodyLabelsJa = {
  EphemerisBody.sun: '太陽',
  EphemerisBody.moon: '月',
  EphemerisBody.mercury: '水星',
  EphemerisBody.venus: '金星',
  EphemerisBody.mars: '火星',
  EphemerisBody.jupiter: '木星',
  EphemerisBody.saturn: '土星',
  EphemerisBody.uranus: '天王星',
  EphemerisBody.neptune: '海王星',
  EphemerisBody.pluto: '冥王星',
  EphemerisBody.meanNode: 'ミーンノード',
  EphemerisBody.trueNode: 'トゥルーノード',
  EphemerisBody.meanLilith: 'ミーンリリス',
  EphemerisBody.osculatingLilith: 'トゥルーリリス',
  EphemerisBody.interpolatedLilith: '補間リリス',
  EphemerisBody.chiron: 'キロン',
  EphemerisBody.ceres: 'セレス',
  EphemerisBody.pallas: 'パラス',
  EphemerisBody.juno: 'ジュノー',
  EphemerisBody.vesta: 'ベスタ',
};

/// ハウスシステムの日本語表示名。
const Map<HouseSystem, String> houseSystemLabelsJa = {
  HouseSystem.placidus: 'プラシーダス',
  HouseSystem.wholeSign: 'ホールサイン',
  HouseSystem.equal: 'イコール',
  HouseSystem.koch: 'コッホ',
  HouseSystem.campanus: 'カンパナス',
  HouseSystem.regiomontanus: 'レギオモンタヌス',
  HouseSystem.porphyry: 'ポルフィリー',
};

/// 表示名を引く。未登録なら内部 ID をそのまま返す（表示が消えるより良い）。
String labelOfBody(EphemerisBody body) =>
    ephemerisBodyLabelsJa[body] ?? body.id;

String labelOfHouseSystem(HouseSystem system) =>
    houseSystemLabelsJa[system] ?? system.id;

String labelOfZodiacSign(ZodiacSign sign) => zodiacSignLabelsJa[sign] ?? sign.id;

String labelOfChartType(ChartType type) => chartTypeLabelsJa[type] ?? type.id;

String labelOfAngleKind(AngleKind kind) => angleKindLabelsJa[kind] ?? kind.id;

/// ノードの計算方式の表示名。
///
/// 方式名と天体名が同じ文字列（「トゥルーノード」等）なので、
/// 対応表を 2 つ持たずに [ephemerisBodyLabelsJa] を引き直す。
String labelOfLunarNodeType(LunarNodeType type) => labelOfBody(type.body);

/// Lilith の計算方式の表示名。[labelOfLunarNodeType] と同じ理由で委譲する。
String labelOfLilithType(LilithType type) => labelOfBody(type.body);

String labelOfPartOfFortuneFormula(PartOfFortuneFormula formula) =>
    partOfFortuneFormulaLabelsJa[formula] ?? formula.id;
