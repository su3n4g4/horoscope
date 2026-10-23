/// 同梱地点データの読み取りと、データそのものの健全性の検証。
///
/// **実ファイルを読む。** `assets/places/places.json` はビルド時に
/// `tool/build_place_dataset.dart` が作るもので、壊れていればここで落ちる。
///
/// 座標の正しさは検証しない（GeoNames の値をそのまま持つため）。
/// ここで見るのは形式と、計算側が前提にしている範囲に収まっているか。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/place/place_catalog.dart';
import 'package:horoscope/infrastructure/place/place_mapper.dart';

const String _assetPath = 'assets/places/places.json';

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  group('形式', () {
    test('配列でなければ失敗する', () {
      expect(
        () => const PlaceMapper().parse('{"n":"Sendai"}'),
        throwsA(isA<FormatException>()),
      );
    });

    test('要素がオブジェクトでなければ失敗する', () {
      expect(
        () => const PlaceMapper().parse('["Sendai"]'),
        throwsA(isA<FormatException>()),
      );
    });

    test('必須の項目が欠ければ失敗する', () {
      // 黙って読み飛ばすと、作り方の誤りに気付けない。
      expect(
        () => const PlaceMapper().parse('[{"n":"Sendai"}]'),
        throwsA(anything),
      );
    });

    test('日本語名と行政区画は無くてもよい', () {
      final catalog = const PlaceMapper().parse(
        '[{"n":"Reykjavik","c":"Iceland","lat":"64.1355","lon":"-21.8954",'
        '"tz":"Atlantic/Reykjavik"}]',
      );
      expect(catalog.places.single.nameJa, isNull);
      expect(catalog.places.single.admin1, '');
    });
  });

  group('同梱データ', () {
    late PlaceCatalog catalog;

    setUpAll(() {
      catalog = const PlaceMapper().parse(File(_assetPath).readAsStringSync());
    });

    test('読み込める', () {
      expect(catalog.length, greaterThan(1000));
    });

    test('タイムゾーンがすべて tzdata に実在する', () {
      // ここが崩れていると、選んだ瞬間に出生時刻を UTC へ直せなくなる。
      final unknown = <String>{};
      for (final place in catalog.places) {
        try {
          TimeZoneService.resolve(
            zoneId: place.timeZoneId,
            localWallClock: DateTime(2000, 1, 1, 12),
          );
        } on Object {
          unknown.add(place.timeZoneId);
        }
      }
      expect(unknown, isEmpty);
    });

    test('日本の都道府県庁所在地が日本語で引ける', () {
      // 抽出ルールの下限（人口 15,000）を下回る県庁所在地は無い。
      // GeoNames の英語名は 'Tottori-shi' のように揺れるので日本語で引く。
      for (final name in <String>['仙台', '那覇', '札幌', '鳥取', '福井']) {
        expect(catalog.search(name), isNotEmpty, reason: name);
      }
    });

    test('日本の地点は英語でも引ける', () {
      for (final name in <String>['Sendai', 'Sapporo', 'Naha']) {
        expect(
          catalog.search(name).map((place) => place.name),
          contains(name),
          reason: name,
        );
      }
    });

    test('海外の主要都市が英語でもカタカナでも引ける', () {
      const pairs = <String, String>{
        'New York City': 'ニューヨーク',
        'London': 'ロンドン',
        'Paris': 'パリ',
      };
      for (final entry in pairs.entries) {
        expect(
          catalog.search(entry.key).map((place) => place.name),
          contains(entry.key),
          reason: entry.key,
        );
        expect(
          catalog.search(entry.value).map((place) => place.name),
          contains(entry.key),
          reason: entry.value,
        );
      }
    });

    test('47 都道府県すべてに地点がある', () {
      // 日本は「県庁所在地 + 人口 20 万以上」で絞っている。
      // 県庁所在地が落ちると、その県の出生地が 1 つも選べなくなる。
      final prefectures = catalog.places
          .where((place) => place.country == 'Japan')
          .map((place) => place.admin1)
          .toSet();
      expect(prefectures, hasLength(47));
    });

    test('人口 20 万に満たない県庁所在地も入っている', () {
      // 鳥取・山口などは人口で切ると落ちる。feature code で拾っている。
      for (final name in <String>['鳥取', '山口', '甲府']) {
        expect(catalog.search(name), isNotEmpty, reason: name);
      }
    });

    test('主要な日本の都市は読み仮名でも引ける', () {
      // 読み仮名は GeoNames に入っている分だけで、全件は埋まらない
      // （東京には無い）。入っているものが引けることだけを見る。
      for (final reading in <String>['せんだい', 'よこはま', 'おおさか']) {
        expect(catalog.search(reading), isNotEmpty, reason: reading);
      }
    });

    test('読み仮名はひらがなで入っている', () {
      for (final place in catalog.places) {
        final reading = place.reading;
        if (reading == null) continue;
        // カタカナが残っていると、ひらがな入力で当たらなくなる。
        expect(
          reading.runes.any((rune) => rune >= 0x30A1 && rune <= 0x30F6),
          isFalse,
          reason: '${place.name}: $reading',
        );
      }
    });

    test('日本語で引ける地点が大半を占める', () {
      final withJapanese = catalog.places
          .where((place) => place.nameJa != null)
          .length;
      expect(withJapanese / catalog.length, greaterThan(0.5));
    });

    test('緯度経度が範囲に収まっている', () {
      // Place の構築時に検証済みだが、データ側の異常を早く出すために見る。
      for (final place in catalog.places) {
        expect(place.latitude.abs(), lessThanOrEqualTo(90.0));
        expect(place.longitude.abs(), lessThanOrEqualTo(180.0));
      }
    });
  });
}
