/// 同梱地点一覧の provider。
///
/// **アプリの起動時には読まない。** 出生地を選ぶときだけ要るデータなので、
/// 最初に検索画面を開いた時点で読み込んで、以後は保持する。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/model/place.dart';
import '../domain/place/place_catalog.dart';
import '../infrastructure/place/asset_place_catalog_loader.dart';

/// 読み込み口。テストでは差し替える。
final placeCatalogLoaderProvider = Provider<PlaceCatalogLoader>(
  (ref) => AssetPlaceCatalogLoader(),
);

/// 地点一覧。3,000 件ほどの配列なので読み直さない。
final placeCatalogProvider = FutureProvider<PlaceCatalog>(
  (ref) => ref.watch(placeCatalogLoaderProvider).load(),
);

/// 検索語。画面を閉じてもしばらく残しておく（入れ直しの手間を省く）。
final placeQueryProvider = StateProvider<String>((ref) => '');

/// 検索結果。語が空なら空。
final placeSearchResultsProvider = Provider<List<Place>>((ref) {
  final catalog = ref.watch(placeCatalogProvider).valueOrNull;
  if (catalog == null) return const <Place>[];
  return catalog.search(ref.watch(placeQueryProvider));
});
