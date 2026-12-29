/// 内部 ID → 日本語表示名の対応表。
///
/// ドメインの enum は英語 ID のみを持ち、表示名は必ずここを経由する。
/// 将来の多言語化は、このファイルと同じ形の別実装を差し替えるだけで済む。
library;

import '../../domain/ephemeris/ephemeris_body.dart';
import '../../domain/model/angle_kind.dart';
import '../../domain/model/aspect_category.dart';
import '../../domain/model/aspect_type.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/lunar_node_direction.dart';
import '../../domain/model/rulership.dart';
import '../../domain/model/sign_classification.dart';
import '../../domain/model/zodiac_sign.dart';
import '../../domain/settings/date_step.dart';
import '../../domain/settings/house_system.dart';
import '../../domain/settings/lilith_type.dart';
import '../../domain/settings/lunar_node_type.dart';
import '../../domain/settings/part_of_fortune_formula.dart';
import '../../domain/settings/point_display_filter.dart';
import '../../domain/settings/progression_year_length.dart';

/// アスペクト種別の日本語表示名。
const Map<AspectType, String> aspectTypeLabelsJa = {
  AspectType.conjunction: 'コンジャンクション',
  AspectType.sextile: 'セクスタイル',
  AspectType.square: 'スクエア',
  AspectType.trine: 'トライン',
  AspectType.opposition: 'オポジション',
  AspectType.semiSextile: 'セミセクスタイル',
  AspectType.semiSquare: 'セミスクエア',
  AspectType.sesquiquadrate: 'セスキコードレート',
  AspectType.quincunx: 'クインカンクス',
  AspectType.decile: 'デシル',
  AspectType.quintile: 'クインタイル',
  AspectType.tredecile: 'トレデシル',
  AspectType.biQuintile: 'バイクインタイル',
  AspectType.septile: 'セプタイル',
  AspectType.biseptile: 'バイセプタイル',
  AspectType.triseptile: 'トリセプタイル',
  AspectType.novile: 'ノヴァイル',
  AspectType.binovile: 'バイノヴァイル',
  AspectType.trinovile: 'トリノヴァイル',
  AspectType.quadranovile: 'クアドラノヴァイル',
};

/// アスペクト種別の英語表示名。
///
/// 日本語と併記して詳細表示に出す想定。内部 ID とは別物で、
/// 内部 ID は JSON と保存データ専用。
const Map<AspectType, String> aspectTypeLabelsEn = {
  AspectType.conjunction: 'Conjunction',
  AspectType.sextile: 'Sextile',
  AspectType.square: 'Square',
  AspectType.trine: 'Trine',
  AspectType.opposition: 'Opposition',
  AspectType.semiSextile: 'Semi-sextile',
  AspectType.semiSquare: 'Semi-square',
  AspectType.sesquiquadrate: 'Sesquiquadrate',
  AspectType.quincunx: 'Quincunx',
  AspectType.decile: 'Decile',
  AspectType.quintile: 'Quintile',
  AspectType.tredecile: 'Tredecile',
  AspectType.biQuintile: 'Bi-quintile',
  AspectType.septile: 'Septile',
  AspectType.biseptile: 'Biseptile',
  AspectType.triseptile: 'Triseptile',
  AspectType.novile: 'Novile',
  AspectType.binovile: 'Binovile',
  AspectType.trinovile: 'Trinovile',
  AspectType.quadranovile: 'Quadranovile',
};

/// アスペクト分類の日本語表示名。
const Map<AspectCategory, String> aspectCategoryLabelsJa = {
  AspectCategory.major: 'メジャー',
  AspectCategory.minor: 'マイナー',
  AspectCategory.harmonic5: '5ハーモニック',
  AspectCategory.harmonic7: '7ハーモニック',
  AspectCategory.harmonic9: '9ハーモニック',
};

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

/// 表示グループの日本語表示名。
///
/// 円の表示フィルタと AI 出力範囲の両方から使う。
const Map<ChartPointGroup, String> chartPointGroupLabelsJa =
    <ChartPointGroup, String>{
      ChartPointGroup.majorPlanets: '主要 10 天体',
      ChartPointGroup.nodes: 'ノード',
      ChartPointGroup.lilith: 'リリス',
      ChartPointGroup.chiron: 'キロン',
      ChartPointGroup.partOfFortune: 'パート・オブ・フォーチュン',
      ChartPointGroup.vertex: 'Vertex / Anti-Vertex',
      ChartPointGroup.asteroids: '小惑星',
    };

String labelOfChartPointGroup(ChartPointGroup group) =>
    chartPointGroupLabelsJa[group] ?? group.id;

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

String labelOfZodiacSign(ZodiacSign sign) =>
    zodiacSignLabelsJa[sign] ?? sign.id;

String labelOfChartType(ChartType type) => chartTypeLabelsJa[type] ?? type.id;

/// 在室ハウスの表示名。
///
/// [reference] には `HoroscopeChart.houseReference` を渡す。それが
/// [ownChartType] と違うときは**どちらのチャートのハウスなのかを明記する。**
/// トランジットの点はネイタルのハウスで読む（docs/decisions.md の `D-22`）ので、
/// 番号だけ出すと「トランジット自身のハウス」と読み違える。
String labelOfHouse(
  int house, {
  required ChartType reference,
  required ChartType ownChartType,
}) => reference == ownChartType
    ? '第$houseハウス'
    : '${labelOfChartType(reference)}の第$houseハウス';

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

String labelOfAspectType(AspectType type) =>
    aspectTypeLabelsJa[type] ?? type.id;

String labelOfAspectTypeEn(AspectType type) =>
    aspectTypeLabelsEn[type] ?? type.id;

String labelOfAspectCategory(AspectCategory category) =>
    aspectCategoryLabelsJa[category] ?? category.id;

/// ノードの向きの日本語表示名。
const Map<LunarNodeDirection, String> lunarNodeDirectionLabelsJa = {
  LunarNodeDirection.north: 'ノースノード',
  LunarNodeDirection.south: 'サウスノード',
};

String labelOfLunarNodeDirection(LunarNodeDirection direction) =>
    lunarNodeDirectionLabelsJa[direction] ?? direction.id;

/// 日付移動の単位の日本語表示名。
const Map<DateStep, String> dateStepLabelsJa = {
  DateStep.hour: '1時間',
  DateStep.day: '1日',
  DateStep.week: '1週間',
  DateStep.month: '1か月',
  DateStep.year: '1年',
};

String labelOfDateStep(DateStep step) => dateStepLabelsJa[step] ?? step.id;

/// セカンダリー・プログレスの 1 年の長さの日本語表示名（`D-13`）。
const Map<ProgressionYearLength, String> progressionYearLengthLabelsJa =
    <ProgressionYearLength, String>{
      ProgressionYearLength.siderealYear: '恒星年',
      ProgressionYearLength.tropicalYear: 'トロピカル年',
      ProgressionYearLength.julianYear: 'ユリウス年',
    };

String labelOfProgressionYearLength(ProgressionYearLength yearLength) =>
    progressionYearLengthLabelsJa[yearLength] ?? yearLength.id;

/// 四区分（元素）の日本語表示名。
const Map<SignElement, String> signElementLabelsJa = {
  SignElement.fire: '火',
  SignElement.earth: '地',
  SignElement.air: '風',
  SignElement.water: '水',
};

String labelOfSignElement(SignElement element) =>
    signElementLabelsJa[element] ?? element.id;

/// 三区分の日本語表示名。
const Map<SignModality, String> signModalityLabelsJa = {
  SignModality.cardinal: '活動',
  SignModality.fixed: '不動',
  SignModality.mutable: '柔軟',
};

String labelOfSignModality(SignModality modality) =>
    signModalityLabelsJa[modality] ?? modality.id;

/// 二区分の日本語表示名。
const Map<SignPolarity, String> signPolarityLabelsJa = {
  SignPolarity.positive: '陽',
  SignPolarity.negative: '陰',
};

String labelOfSignPolarity(SignPolarity polarity) =>
    signPolarityLabelsJa[polarity] ?? polarity.id;

/// 支配方式の日本語表示名（`D-30`）。
const Map<RulershipScheme, String> rulershipSchemeLabelsJa = {
  RulershipScheme.traditional: '伝統式',
  RulershipScheme.modern: '現代式',
};

String labelOfRulershipScheme(RulershipScheme scheme) =>
    rulershipSchemeLabelsJa[scheme] ?? scheme.id;
