/// チャート上に描く記号。
///
/// **表示のための対応表なので presentation 層に置く**（CLAUDE.md）。
/// ドメインの enum は内部 ID だけを持ち、記号も日本語名も知らない。
///
/// Unicode の占星術記号を使う。
///
/// ## 未解決: Android で一部が絵文字になる
///
/// ♈〜♓（サイン 12 種）と ♀ ♂ は Unicode の既定が絵文字表示のため、
/// Android では色付きのバッジで描かれ、単色の ☿ ♄ ♃ などと混ざる。
/// 実機で確認済み。
///
/// 次の 2 つを試したがどちらも効かなかった。
///
/// - 異体字セレクタ U+FE0E（テキスト表示の要求）を付ける
/// - `fontFamilyFallback` に記号フォントを指定する
///
/// 残る手は「記号を自前で描く」「記号フォントを同梱する」
/// 「日本語の短い表記にする」のいずれか。見た目の判断が要るので保留中。
/// U+FE0E 自体は Unicode 上は正しい指定なので付けたままにしてある。
library;

import '../../domain/ephemeris/ephemeris_body.dart';
import '../../domain/model/angle_kind.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/lunar_node_direction.dart';
import '../../domain/model/zodiac_sign.dart';

/// テキスト表示を要求する異体字セレクタ。
///
/// これが無いと Android の絵文字フォントが優先され、
/// 記号が色付きのバッジになる。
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
