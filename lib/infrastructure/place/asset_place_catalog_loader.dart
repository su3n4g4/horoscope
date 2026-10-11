/// 同梱アセットから地点一覧を読む。
///
/// **読み込みは 1 回だけ。** 3,000 件ほどの配列を検索のたびに作り直さない。
/// provider 側で保持する前提なので、ここでは呼ばれた回数だけ読む。
library;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../../domain/place/place_catalog.dart';
import 'place_mapper.dart';

/// 同梱データのアセットパス。
const String placeAssetPath = 'assets/places/places.json';

class AssetPlaceCatalogLoader implements PlaceCatalogLoader {
  AssetPlaceCatalogLoader({AssetBundle? bundle, PlaceMapper? mapper})
      : _bundle = bundle,
        _mapper = mapper ?? const PlaceMapper();

  final AssetBundle? _bundle;
  final PlaceMapper _mapper;

  @override
  Future<PlaceCatalog> load() async {
    final bundle = _bundle ?? rootBundle;
    return _mapper.parse(await bundle.loadString(placeAssetPath));
  }
}
