/// チャート上に描く記号。
///
/// **表示のための対応表なので presentation 層に置く**（CLAUDE.md）。
/// ドメインの enum は内部 ID だけを持ち、記号も日本語名も知らない。
///
/// Unicode の占星術記号を使う。
///
/// ## 絵文字化を避けるために同梱フォントを当てる
///
/// ♈〜♓（サイン 12 種）と ♀ ♂ は Unicode の既定が絵文字表示のため、
/// 端末のフォントに任せると色付きのバッジになり、単色の ☿ ♄ ♃ と混ざる。
/// Android の実機で確認した。iOS でも同じ符号位置なので同様になる。
///
/// 対処として Noto Sans Symbols を同梱し、[symbolFontFamily] で明示的に当てる。
/// 異体字セレクタ U+FE0E と、端末フォント名を並べた `fontFamilyFallback` は
/// どちらも効かなかった。
library;

import '../../domain/ephemeris/ephemeris_body.dart';
import '../../domain/model/angle_kind.dart';
import '../../domain/model/aspect_type.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/lunar_node_direction.dart';
import '../../domain/model/zodiac_sign.dart';

/// 記号を描くフォント。pubspec.yaml で同梱している。
///
/// 12 サイン・♀ ♂・月・水星〜冥王星・ノード・キロン・小惑星・リリスを持つ。
const String symbolFontFamily = 'NotoSansSymbols';

/// [symbolFontFamily] に無い記号。
///
/// 太陽 ☉（U+2609）・⊗（Part of Fortune）・℞（逆行）はこのフォントに無い。
/// どれも**絵文字表示が既定ではない**符号位置なので、端末の既定フォントが
/// 単色で描く。実機で確認済み。
const Set<int> codePointsFromSystemFont = <int>{0x2609, 0x2297, 0x211E};

/// テキスト表示を要求する異体字セレクタ。
///
/// 同梱フォントを当てれば不要だが、Unicode 上は正しい指定なので残す。
/// フォントの指定が外れたときの保険にもなる。
const String textPresentationSelector = '︎';

/// 記号にテキスト表示を強制する。
String asTextSymbol(String symbol) => '$symbol$textPresentationSelector';

/// サインの記号。
const Map<ZodiacSign, String> zodiacSignSymbols = {
  ZodiacSign.aries: '♈',
  ZodiacSign.taurus: '♉',
  ZodiacSign.gemini: '♊',
  ZodiacSign.cancer: '♋',
  ZodiacSign.leo: '♌',
  ZodiacSign.virgo: '♍',
  ZodiacSign.libra: '♎',
  ZodiacSign.scorpio: '♏',
  ZodiacSign.sagittarius: '♐',
  ZodiacSign.capricorn: '♑',
  ZodiacSign.aquarius: '♒',
  ZodiacSign.pisces: '♓',
};

/// サインの短い日本語表記。記号が出ない端末向けの控え。
const Map<ZodiacSign, String> zodiacSignShortLabelsJa = {
  ZodiacSign.aries: '牡羊',
  ZodiacSign.taurus: '牡牛',
  ZodiacSign.gemini: '双子',
  ZodiacSign.cancer: '蟹',
  ZodiacSign.leo: '獅子',
  ZodiacSign.virgo: '乙女',
  ZodiacSign.libra: '天秤',
  ZodiacSign.scorpio: '蠍',
  ZodiacSign.sagittarius: '射手',
  ZodiacSign.capricorn: '山羊',
  ZodiacSign.aquarius: '水瓶',
  ZodiacSign.pisces: '魚',
};

const Map<EphemerisBody, String> _bodySymbols = {
  EphemerisBody.sun: '☉',
  EphemerisBody.moon: '☽',
  EphemerisBody.mercury: '☿',
  EphemerisBody.venus: '♀',
  EphemerisBody.mars: '♂',
  EphemerisBody.jupiter: '♃',
  EphemerisBody.saturn: '♄',
  EphemerisBody.uranus: '♅',
  EphemerisBody.neptune: '♆',
  EphemerisBody.pluto: '♇',
  EphemerisBody.chiron: '⚷',
  EphemerisBody.ceres: '⚳',
  EphemerisBody.pallas: '⚴',
  EphemerisBody.juno: '⚵',
  EphemerisBody.vesta: '⚶',
};

const Map<AngleKind, String> _angleSymbols = {
  AngleKind.ascendant: 'AC',
  AngleKind.midheaven: 'MC',
  AngleKind.descendant: 'DC',
  AngleKind.ic: 'IC',
  AngleKind.vertex: 'Vx',
  AngleKind.antiVertex: 'AVx',
};

/// 感受点に描く記号。
///
/// 記号が決まっていないものは短い英字表記にする。
/// 絵文字化を避けるため異体字セレクタを付けて返す。
String symbolOfPoint(ChartPoint point) {
  final symbol = switch (point) {
    PlanetPosition(:final body) => _bodySymbols[body] ?? body.id,
    AsteroidPosition(:final asteroidType) =>
      _bodySymbols[asteroidType.body] ?? asteroidType.id,
    ChironPosition() => _bodySymbols[ChironPosition.body] ?? 'Chi',
    AnglePosition(:final kind) => _angleSymbols[kind] ?? kind.id,
    LunarNodePosition(:final direction) =>
      direction == LunarNodeDirection.north ? '☊' : '☋',
    LilithPosition() => '⚸',
    PartOfFortunePosition() => '⊗',
  };
  return asTextSymbol(symbol);
}

/// サインの記号（絵文字化を避けた形）。
String symbolOfSign(ZodiacSign sign) =>
    asTextSymbol(zodiacSignSymbols[sign] ?? zodiacSignShortLabelsJa[sign]!);

/// 逆行を示す記号。
const String retrogradeSymbol = '℞';

/// アスペクト記号のうち [symbolFontFamily] に無いもの。
///
/// □（U+25A1）・△（U+25B3）・∠（U+2220）は幾何記号で、絵文字表示が既定ではない
/// 符号位置なので端末の既定フォントが単色で描く。**実機での見た目は未確認**
/// （[codePointsFromSystemFont] と違い、まだ端末で見ていない）。
const Set<int> aspectCodePointsFromSystemFont = <int>{0x25A1, 0x25B3, 0x2220};

/// アスペクト種別の記号（分析パネルの対角マトリクス用）。
///
/// メジャーとマイナーは Unicode の占星術記号。ハーモニック系には広く通用する
/// 単一の記号が無いので、英字の略記にする（表示用の略記で、内部 ID ではない）。
/// 円の線や一覧の表記は従来どおり日本語名を使う。
const Map<AspectType, String> aspectTypeSymbols = {
  AspectType.conjunction: '☌',
  AspectType.sextile: '⚹',
  AspectType.square: '□',
  AspectType.trine: '△',
  AspectType.opposition: '☍',
  AspectType.semiSextile: '⚺',
  AspectType.semiSquare: '∠',
  AspectType.sesquiquadrate: '⚼',
  AspectType.quincunx: '⚻',
  AspectType.decile: 'D',
  AspectType.quintile: 'Q',
  AspectType.tredecile: 'tD',
  AspectType.biQuintile: 'bQ',
  AspectType.septile: 'S',
  AspectType.biseptile: 'bS',
  AspectType.triseptile: 'tS',
  AspectType.novile: 'N',
  AspectType.binovile: 'bN',
  AspectType.trinovile: 'tN',
  AspectType.quadranovile: 'qN',
};

/// アスペクト種別の記号（絵文字化を避けた形）。
String symbolOfAspectType(AspectType type) =>
    asTextSymbol(aspectTypeSymbols[type] ?? type.id);
