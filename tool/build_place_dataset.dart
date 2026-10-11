/// 同梱する地点データ（`assets/places/places.json`）を GeoNames から作る開発用ツール。
///
/// **実行はここだけ。アプリ本体は生成済みの JSON を読むだけ。**
/// 手で座標を書かないために、出どころと抽出ルールをこのファイルに固定する。
///
/// 出どころ（CC BY 4.0。表記は `assets/places/LICENSE.txt`）:
///
/// - `cities15000.txt` — 人口 15,000 以上の都市
/// - `admin1CodesASCII.txt` — 第 1 行政区画（都道府県・州）の名前
/// - `countryInfo.txt` — 国名
/// - `alternatenames/JP.zip` の `JP.txt` — 日本の地名の日本語表記
///
/// 使い方:
///
/// ```
/// dart run tool/build_place_dataset.dart <ダウンロード先ディレクトリ> [出力先]
/// ```
///
/// 抽出ルール（[_keep] を参照）:
///
/// - 都道府県庁所在地と各国の首都は人口によらず残す
/// - 日本はそれに加えて人口 20 万以上
/// - 海外はそれに加えて人口 30 万以上
///
/// 日本の全市区町村（人口 15,000 以上で 1,300 件）は入れない。
/// 一覧が長くなるわりに、出生地として選ばれる確率が低い。
library;

import 'dart:convert';
import 'dart:io';

/// 海外の収録下限人口。第 3 引数で上書きできる（容量を比べるため）。
const int defaultForeignPopulationFloor = 300000;

/// 日本の収録下限人口。第 4 引数で上書きできる。
///
/// 海外より低いのは、出生地として選ばれる確率が高いため。
/// ただし全市区町村までは入れない（1,300 件あって一覧が重くなる）。
const int defaultJapanPopulationFloor = 200000;

/// 国の首都の feature code。人口が下限未満でも残す。
const String capitalFeatureCode = 'PPLC';

/// 第 1 行政区画（日本では都道府県）の中心地の feature code。
///
/// **日本にだけ適用する。** 海外にも適用すると州都・省都が 600 件ほど
/// 増えてしまい、絞り込んだ意味がなくなる。
/// 日本の県庁所在地 46 件がこれで、東京だけは [capitalFeatureCode]。
const String firstOrderSeatFeatureCode = 'PPLA';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      '使い方: dart run tool/build_place_dataset.dart <入力ディレクトリ> [出力先]',
    );
    exitCode = 64;
    return;
  }

  final source = Directory(args.first);
  final outputPath =
      args.length > 1 ? args[1] : 'assets/places/places.json';
  final foreignFloor = args.length > 2
      ? int.parse(args[2])
      : defaultForeignPopulationFloor;
  final japanFloor =
      args.length > 3 ? int.parse(args[3]) : defaultJapanPopulationFloor;

  final admin1 = _readAdmin1(File('${source.path}/admin1.txt'));
  final countries = _readCountries(File('${source.path}/countryInfo.txt'));
  final jpAlternates = File('${source.path}/JP.txt');
  final japaneseNames = _readJapaneseNames(jpAlternates);
  final japaneseReadings = _readJapaneseReadings(jpAlternates);

  final places = <Map<String, Object>>[];
  var scanned = 0;

  for (final line in File('${source.path}/cities15000.txt').readAsLinesSync()) {
    final fields = line.split('\t');
    if (fields.length < 18) continue;
    scanned++;

    final countryCode = fields[8];
    final population = int.tryParse(fields[14]) ?? 0;
    final featureCode = fields[7];
    if (!_keep(
      countryCode: countryCode,
      population: population,
      featureCode: featureCode,
      foreignFloor: foreignFloor,
      japanFloor: japanFloor,
    )) {
      continue;
    }

    final geonameId = fields[0];
    final name = fields[1];
    final alternates = fields[3];

    // 日本語名は 2 系統から取る。日本の地名は言語タグ付きの JP.txt から
    // （「仙台市」のような漢字名が Chinese と区別できないため）、
    // 海外の地名はカタカナ・ひらがなを含む別名から。
    final japanese = countryCode == 'JP'
        ? japaneseNames[geonameId]
        : _kanaAlternate(alternates);

    // 読み仮名。変換前のかな入力で探せるようにする。
    // 「せんだい」と打った時点で当てたいので、漢字名だけでは足りない。
    final reading = countryCode == 'JP' ? japaneseReadings[geonameId] : null;

    places.add(<String, Object>{
      'n': name,
      if (japanese != null && japanese != name) 'j': japanese,
      if (reading != null) 'k': reading as Object,
      'a': admin1['$countryCode.${fields[10]}'] ?? '',
      'c': countries[countryCode] ?? countryCode,
      // 小数 4 桁は約 11m。出生図の精度には十分で、桁を落とすと容量が減る。
      'lat': double.parse(fields[4]).toStringAsFixed(4),
      'lon': double.parse(fields[5]).toStringAsFixed(4),
      'tz': fields[17],
    });
  }

  places.sort((a, b) => (a['n']! as String).compareTo(b['n']! as String));

  final output = File(outputPath);
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(jsonEncode(places));

  final japaneseCount = places.where((place) => place.containsKey('j')).length;
  stdout.writeln('走査 $scanned 件 → 収録 ${places.length} 件');
  stdout.writeln('うち日本語名あり: $japaneseCount 件');
  stdout.writeln('${output.path}: ${output.lengthSync()} バイト');
}

/// 収録するか。
bool _keep({
  required String countryCode,
  required int population,
  required String featureCode,
  required int foreignFloor,
  required int japanFloor,
}) {
  // 各国の首都は人口によらず残す。
  if (featureCode == capitalFeatureCode) return true;

  if (countryCode == 'JP') {
    // 県庁所在地も人口によらず残す（鳥取・山口などは 20 万に届かない）。
    if (featureCode == firstOrderSeatFeatureCode) return true;
    return population >= japanFloor;
  }
  return population >= foreignFloor;
}

/// `JP.04` → `Miyagi` の対応表。
Map<String, String> _readAdmin1(File file) {
  final result = <String, String>{};
  for (final line in file.readAsLinesSync()) {
    final fields = line.split('\t');
    if (fields.length < 2) continue;
    result[fields[0]] = fields[1];
  }
  return result;
}

/// `JP` → `Japan` の対応表。
Map<String, String> _readCountries(File file) {
  final result = <String, String>{};
  for (final line in file.readAsLinesSync()) {
    if (line.startsWith('#')) continue;
    final fields = line.split('\t');
    if (fields.length < 5) continue;
    result[fields[0]] = fields[4];
  }
  return result;
}

/// 日本の地名の日本語表記（geonameid → 名前）。
///
/// `isolanguage` が `ja` の行だけを見る。同じ地名に複数あれば
/// preferred を優先し、無ければ最初のものを採る。
Map<String, String> _readJapaneseNames(File file) {
  final result = <String, String>{};
  final preferred = <String>{};

  for (final line in file.readAsLinesSync()) {
    final fields = line.split('\t');
    if (fields.length < 5) continue;
    if (fields[2] != 'ja') continue;

    final geonameId = fields[1];
    final name = fields[3];
    final isPreferred = fields.length > 4 && fields[4] == '1';

    if (isPreferred) {
      result[geonameId] = name;
      preferred.add(geonameId);
    } else if (!preferred.contains(geonameId)) {
      result[geonameId] ??= name;
    }
  }
  return result;
}

/// 日本の地名の読み仮名（geonameid → ひらがな）。
///
/// `ja` の別名のうち、**かなだけで書かれたもの**を読みとみなす。
/// 「仙台市」には「せんだいし」「せんだい」「センダイ」が併記されている。
/// 短いほうを採る（「せんだい」で当てたい）。カタカナはひらがなへ寄せる。
Map<String, String> _readJapaneseReadings(File file) {
  final result = <String, String>{};

  for (final line in file.readAsLinesSync()) {
    final fields = line.split('\t');
    if (fields.length < 4) continue;
    if (fields[2] != 'ja') continue;

    final name = fields[3];
    if (!_isKanaOnly(name)) continue;

    final geonameId = fields[1];
    final reading = _toHiragana(name);
    final existing = result[geonameId];
    if (existing == null || reading.length < existing.length) {
      result[geonameId] = reading;
    }
  }
  return result;
}

/// かな（ひらがな・カタカナ・長音符・中黒）だけで書かれているか。
bool _isKanaOnly(String value) {
  if (value.isEmpty) return false;
  for (final rune in value.runes) {
    final isKana = rune >= 0x3041 && rune <= 0x30FF;
    final isSeparator = rune == 0x30FB || rune == 0x0020;
    if (!isKana && !isSeparator) return false;
  }
  return true;
}

/// カタカナをひらがなへ寄せる。比較を 1 つの字種に揃えるため。
String _toHiragana(String value) {
  return String.fromCharCodes(<int>[
    for (final rune in value.runes)
      // 長音符（U+30FC）は変換しない。ひらがなでもそのまま使う。
      if (rune >= 0x30A1 && rune <= 0x30F6) rune - 0x60 else rune,
  ]);
}

/// 別名のうち、カタカナかひらがなを含むもの。
///
/// 漢字だけの別名は中国語と区別できないので採らない。
/// 「ニューヨーク」「ロンドン」は取れて、「紐育」は取らない。
String? _kanaAlternate(String alternates) {
  if (alternates.isEmpty) return null;
  for (final candidate in alternates.split(',')) {
    if (_containsKana(candidate)) return candidate;
  }
  return null;
}

/// ひらがな（U+3040〜309F）かカタカナ（U+30A0〜30FF）を含むか。
bool _containsKana(String value) {
  for (final rune in value.runes) {
    if (rune >= 0x3040 && rune <= 0x30FF) return true;
  }
  return false;
}
