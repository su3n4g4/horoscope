/// 同梱地点データ（`assets/places/places.json`）の読み取り。
///
/// **ドメインモデルに JSON を持ち込まない。** 配列の形や短いキーは
/// 容量のための都合なので、ここに閉じる。
///
/// 形式は `tool/build_place_dataset.dart` が書き出すもの。
/// キーが短いのは 3,000 件ぶんのキー名が効いてくるため。
///
/// ```json
/// [{"n":"Sendai","j":"仙台","k":"せんだい","a":"Miyagi","c":"Japan",
///   "lat":"38.2667","lon":"140.8667","tz":"Asia/Tokyo"}]
/// ```
///
/// `k` は読み仮名。変換前のかな入力で探すために持つ。
library;

import 'dart:convert';

import '../../domain/model/place.dart';
import '../../domain/place/place_catalog.dart';

class PlaceMapper {
  const PlaceMapper();

  /// JSON 文字列から一覧を組み立てる。
  ///
  /// **壊れた行は落とさずに失敗させる。** 同梱データはビルド時に作るので、
  /// 読めない時点で作り方が間違っている。黙って減らすと気付けない。
  PlaceCatalog parse(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! List) {
      throw FormatException('地点データの最上位が配列ではありません', source, 0);
    }

    return PlaceCatalog(<Place>[
      for (final entry in decoded) _placeOf(entry),
    ]);
  }

  Place _placeOf(Object? entry) {
    if (entry is! Map<String, Object?>) {
      throw FormatException('地点の要素がオブジェクトではありません: $entry');
    }

    return Place(
      name: entry['n']! as String,
      nameJa: entry['j'] as String?,
      reading: entry['k'] as String?,
      admin1: (entry['a'] as String?) ?? '',
      country: (entry['c'] as String?) ?? '',
      latitude: double.parse(entry['lat']! as String),
      longitude: double.parse(entry['lon']! as String),
      timeZoneId: entry['tz']! as String,
    );
  }
}
