/// 記号フォントの同梱が崩れていないかの検査。
///
/// ♈〜♓ と ♀ ♂ は Unicode の既定が絵文字表示なので、端末のフォントに任せると
/// 色付きのバッジになる。同梱フォントを当てることで避けているが、
/// アセットの宣言が外れると**黙って絵文字へ戻る**。見た目だけの問題に見えて
/// 実機を見るまで気づけないので、ここで機械的に止める。
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/aspect_type.dart';
import 'package:horoscope/domain/model/zodiac_sign.dart';
import 'package:horoscope/presentation/chart/chart_symbols.dart';

const String _symbolsFont = 'assets/fonts/NotoSansSymbols-Regular.ttf';

/// フォントの cmap を読んで、その符号位置に字形があるかを調べる。
///
/// 「フォントを置いた」だけでは足りない。必要な字が入っているかまで見る。
class _CmapReader {
  _CmapReader(String path) : _bytes = File(path).readAsBytesSync();

  final Uint8List _bytes;

  ByteData get _data => ByteData.sublistView(_bytes);

  int? _format4Offset() {
    final data = _data;
    final tableCount = data.getUint16(4);
    var cmapOffset = -1;
    for (var i = 0; i < tableCount; i++) {
      final record = 12 + i * 16;
      final tag = String.fromCharCodes(_bytes.sublist(record, record + 4));
      if (tag == 'cmap') cmapOffset = data.getUint32(record + 8);
    }
    if (cmapOffset < 0) return null;

    final subtableCount = data.getUint16(cmapOffset + 2);
    for (var i = 0; i < subtableCount; i++) {
      final record = cmapOffset + 4 + i * 8;
      final platform = data.getUint16(record);
      final encoding = data.getUint16(record + 2);
      final offset = cmapOffset + data.getUint32(record + 4);
      final isUnicode =
          platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10));
      if (isUnicode && data.getUint16(offset) == 4) return offset;
    }
    return null;
  }

  bool hasGlyphFor(int codePoint) {
    final base = _format4Offset();
    if (base == null) return false;

    final data = _data;
    final segmentBytes = data.getUint16(base + 6);
    final segments = segmentBytes ~/ 2;
    final endBase = base + 14;
    final startBase = endBase + segmentBytes + 2;
    final deltaBase = startBase + segmentBytes;
    final rangeBase = deltaBase + segmentBytes;

    for (var i = 0; i < segments; i++) {
      final end = data.getUint16(endBase + i * 2);
      if (codePoint > end) continue;
      final start = data.getUint16(startBase + i * 2);
      if (codePoint < start) return false;

      final delta = data.getInt16(deltaBase + i * 2);
      final rangeOffset = data.getUint16(rangeBase + i * 2);
      if (rangeOffset == 0) return ((codePoint + delta) & 0xFFFF) != 0;

      final glyphIndex =
          rangeBase + i * 2 + rangeOffset + (codePoint - start) * 2;
      if (glyphIndex + 1 >= _bytes.length) return false;
      return data.getUint16(glyphIndex) != 0;
    }
    return false;
  }
}

void main() {
  group('アセットの宣言', () {
    test('フォントファイルが存在する', () {
      expect(File(_symbolsFont).existsSync(), isTrue, reason: _symbolsFont);
    });

    test('pubspec.yaml が宣言している', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('family: $symbolFontFamily'));
      expect(pubspec, contains(_symbolsFont));
    });

    test('ライセンス全文を同梱している', () {
      // SIL OFL は再配布時にライセンス全文の添付を求める。
      final license = File('assets/fonts/OFL.txt');
      expect(license.existsSync(), isTrue);
      expect(license.readAsStringSync(), contains('SIL OPEN FONT LICENSE'));
    });
  });

  group('必要な字形がそろっている', () {
    late _CmapReader symbols;

    setUpAll(() => symbols = _CmapReader(_symbolsFont));

    /// 同梱フォントが持つか、端末の既定フォントに任せてよい符号位置か。
    bool covered(int codePoint) =>
        symbols.hasGlyphFor(codePoint) ||
        codePointsFromSystemFont.contains(codePoint);

    test('12 サインすべて', () {
      for (final sign in ZodiacSign.values) {
        final symbol = zodiacSignSymbols[sign]!;
        expect(
          covered(symbol.runes.first),
          isTrue,
          reason: '${sign.id} の記号 $symbol が同梱フォントに無い',
        );
      }
    });

    test('絵文字になりやすい ♀ ♂ が入っている', () {
      // この 2 つは Unicode の既定が絵文字表示。同梱フォントで上書きする。
      expect(covered(0x2640), isTrue, reason: '金星');
      expect(covered(0x2642), isTrue, reason: '火星');
    });

    test('主要 10 天体の記号', () {
      const codePoints = <int, String>{
        0x2609: '太陽',
        0x263D: '月',
        0x263F: '水星',
        0x2640: '金星',
        0x2642: '火星',
        0x2643: '木星',
        0x2644: '土星',
        0x2645: '天王星',
        0x2646: '海王星',
        0x2647: '冥王星',
      };
      codePoints.forEach((codePoint, name) {
        expect(covered(codePoint), isTrue, reason: name);
      });
    });

    test('同梱フォントに無い 3 字は既定フォント任せと明示されている', () {
      // 太陽 ☉・⊗（Part of Fortune）・℞（逆行）。
      // どれも絵文字表示が既定ではないので単色で描かれる。
      // このためだけに Noto Sans Symbols 2（656KB）を積まない判断の根拠。
      for (final codePoint in codePointsFromSystemFont) {
        expect(
          symbols.hasGlyphFor(codePoint),
          isFalse,
          reason:
              'U+${codePoint.toRadixString(16)} は同梱フォントにある。'
              'codePointsFromSystemFont から外せる',
        );
      }
    });

    test('ノード・リリス・キロン・小惑星', () {
      const codePoints = <int, String>{
        0x260A: 'ノースノード',
        0x260B: 'サウスノード',
        0x26B8: 'リリス',
        0x26B7: 'キロン',
        0x26B3: 'セレス',
        0x26B4: 'パラス',
        0x26B5: 'ジュノー',
        0x26B6: 'ベスタ',
      };
      codePoints.forEach((codePoint, name) {
        expect(covered(codePoint), isTrue, reason: name);
      });
    });
    test('メジャー・マイナーのアスペクト記号', () {
      // ハーモニック系は英字の略記なので対象外。
      final missing = <String>[];
      for (final type in AspectType.values) {
        if (type.category != AspectCategory.major &&
            type.category != AspectCategory.minor) {
          continue;
        }
        final symbol = aspectTypeSymbols[type]!;
        final codePoint = symbol.runes.first;
        if (!covered(codePoint) &&
            !aspectCodePointsFromSystemFont.contains(codePoint)) {
          missing.add('${type.id} $symbol');
        }
      }
      expect(missing, isEmpty, reason: '同梱フォントに無いアスペクト記号');
    });
  });

  group('記号の組み立て', () {
    test('サイン記号に異体字セレクタが付く', () {
      for (final sign in ZodiacSign.values) {
        expect(symbolOfSign(sign), endsWith(textPresentationSelector));
      }
    });

    test('全アスペクト種別に記号がある', () {
      for (final type in AspectType.values) {
        expect(aspectTypeSymbols[type], isNotNull, reason: type.id);
        expect(symbolOfAspectType(type), endsWith(textPresentationSelector));
      }
    });

    test('全サインに記号と日本語の控えがある', () {
      for (final sign in ZodiacSign.values) {
        expect(zodiacSignSymbols[sign], isNotNull, reason: sign.id);
        expect(zodiacSignShortLabelsJa[sign], isNotNull, reason: sign.id);
      }
    });
  });
}
