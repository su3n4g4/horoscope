/// 地点検索の並びと一致条件の検証。
///
/// **入力支援の機能で、天文計算には関わらない。** ここで見るのは
/// 「探している地名が上に出るか」だけ。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/domain/model/place.dart';
import 'package:horoscope/domain/place/place_catalog.dart';

Place buildPlace({
  required String name,
  String? nameJa,
  String? reading,
  String admin1 = 'Miyagi',
  String country = 'Japan',
  double latitude = 38.0,
  double longitude = 140.0,
  String timeZoneId = 'Asia/Tokyo',
}) {
  return Place(
    name: name,
    nameJa: nameJa,
    reading: reading,
    admin1: admin1,
    country: country,
    latitude: latitude,
    longitude: longitude,
    timeZoneId: timeZoneId,
  );
}

void main() {
  final catalog = PlaceCatalog(<Place>[
    buildPlace(name: 'Sendai', nameJa: '仙台', reading: 'せんだい'),
    buildPlace(name: 'Sendaidaimae', nameJa: '仙台大前'),
    buildPlace(name: 'Nishitokyo', nameJa: '西東京市', admin1: 'Tokyo'),
    buildPlace(name: 'Tokyo', nameJa: '東京', admin1: 'Tokyo'),
    buildPlace(
      name: 'New York City',
      nameJa: 'ニューヨーク',
      admin1: 'New York',
      country: 'United States',
      latitude: 40.7143,
      longitude: -74.006,
      timeZoneId: 'America/New_York',
    ),
    buildPlace(
      name: 'Reykjavik',
      admin1: '',
      country: 'Iceland',
      latitude: 64.1355,
      longitude: -21.8954,
      timeZoneId: 'Atlantic/Reykjavik',
    ),
  ]);

  group('一致の強さ', () {
    test('完全一致が前方一致より上に来る', () {
      final results = catalog.search('東京');
      expect(results.first.name, 'Tokyo');
      expect(results.map((place) => place.name), contains('Nishitokyo'));
    });

    test('前方一致が部分一致より上に来る', () {
      final results = catalog.search('Sendai');
      expect(results.first.name, 'Sendai');
      expect(results[1].name, 'Sendaidaimae');
    });

    test('日本語でも英語でも同じ地点に当たる', () {
      expect(catalog.search('仙台').first.name, 'Sendai');
      expect(catalog.search('sendai').first.name, 'Sendai');
    });

    test('カタカナの地名も引ける', () {
      expect(catalog.search('ニューヨーク').first.name, 'New York City');
    });

    test('大文字小文字と前後の空白は無視する', () {
      expect(catalog.search('  TOKYO ').first.name, 'Tokyo');
    });
  });

  group('かな入力', () {
    test('読み仮名で引ける（変換前のかな入力）', () {
      // 「せんだい」と打った時点で当てたい。漢字へ変換しないと
      // 当たらないのでは、入力支援にならない。
      expect(catalog.search('せんだい').first.name, 'Sendai');
    });

    test('カタカナとひらがなを区別しない', () {
      expect(catalog.search('センダイ').first.name, 'Sendai');
      expect(catalog.search('にゅーよーく').first.name, 'New York City');
    });

    test('読み仮名の前方一致でも当たる', () {
      expect(
        catalog.search('せんだ').map((place) => place.name),
        contains('Sendai'),
      );
    });
  });

  group('地名以外での絞り込み', () {
    test('行政区画でも引けるが、地名の一致より弱い', () {
      final results = catalog.search('Tokyo');
      // 地名が Tokyo のものが先。admin1 が Tokyo だけのものは後。
      expect(results.first.name, 'Tokyo');
      expect(results.map((place) => place.name), contains('Nishitokyo'));
    });

    test('国名でも引ける', () {
      expect(
        catalog.search('Iceland').map((place) => place.name),
        contains('Reykjavik'),
      );
    });
  });

  group('空の扱い', () {
    test('空白だけなら何も返さない', () {
      // 全件を並べても選べないので、あえて出さない。
      expect(catalog.search('   '), isEmpty);
    });

    test('合わなければ空', () {
      expect(catalog.search('この地名は無い'), isEmpty);
    });

    test('上限を超えて返さない', () {
      expect(catalog.search('a', limit: 2).length, lessThanOrEqualTo(2));
    });
  });

  group('表示用の文字列', () {
    test('日本語名があればそちらを主に出す', () {
      final place = catalog.places.first;
      expect(place.displayName, '仙台');
      expect(place.qualifier, 'Miyagi, Japan');
      expect(place.birthDataPlaceName, '仙台 (Sendai), Miyagi, Japan');
    });

    test('日本語名が無ければ英語名のまま', () {
      final place = catalog.places.last;
      expect(place.displayName, 'Reykjavik');
      // 行政区画が無い国では国名だけになる。
      expect(place.qualifier, 'Iceland');
      expect(place.birthDataPlaceName, 'Reykjavik, Iceland');
    });
  });

  group('値の検証', () {
    test('緯度が範囲外なら作れない', () {
      expect(() => buildPlace(name: 'X', latitude: 91.0), throwsArgumentError);
    });

    test('経度が範囲外なら作れない', () {
      expect(
        () => buildPlace(name: 'X', longitude: -181.0),
        throwsArgumentError,
      );
    });

    test('タイムゾーンが空なら作れない', () {
      expect(
        () => buildPlace(name: 'X', timeZoneId: ''),
        throwsArgumentError,
      );
    });
  });
}
