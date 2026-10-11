/// 同梱した地点一覧と、その検索。
///
/// **検索はドメイン側に置く。** 純 Dart なので並び方や一致条件を
/// ウィジェットを起動せずにテストできる。読み込み（アセットやファイル）は
/// [PlaceCatalogLoader] の実装側の仕事。
///
/// 一致は「含む」ではなく**前方一致を優先**する。「東京」で探したときに
/// 「東京」が上に来ず「西東京市」が先に出ると選びにくい。
library;

import '../model/place.dart';

/// 検索結果の既定の上限。画面に出す件数であって、データの件数ではない。
const int defaultPlaceSearchLimit = 30;

class PlaceCatalog {
  PlaceCatalog(List<Place> places)
      : places = List<Place>.unmodifiable(places);

  /// 収録されている全地点。**検索で絞った結果とは別物。**
  final List<Place> places;

  int get length => places.length;

  /// [query] に合う地点を、一致の強い順に返す。
  ///
  /// 空白のみの [query] では空を返す（全件を列挙しても選べないため）。
  List<Place> search(String query, {int limit = defaultPlaceSearchLimit}) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) return const <Place>[];

    final scored = <(int, int, Place)>[];
    for (var index = 0; index < places.length; index++) {
      final place = places[index];
      final score = _scoreOf(place, normalized);
      if (score == null) continue;
      // 同点なら収録順（名前順）で安定させる。
      scored.add((score, index, place));
    }

    scored.sort((a, b) {
      final byScore = a.$1.compareTo(b.$1);
      return byScore != 0 ? byScore : a.$2.compareTo(b.$2);
    });

    return <Place>[
      for (final entry in scored.take(limit)) entry.$3,
    ];
  }

  /// 一致の強さ。小さいほど強い。合わなければ null。
  ///
  /// 日本語名と英語名を同じ土俵で見る。どちらで入力しても同じように当たる。
  int? _scoreOf(Place place, String query) {
    final japanese = place.nameJa;
    final reading = place.reading;
    final name = _normalize(place.name);
    final nameJa = japanese == null ? null : _normalize(japanese);
    // 読み仮名は変換前のかな入力のため。表記と同じ強さで見る。
    final kana = reading == null ? null : _normalize(reading);

    if (name == query || nameJa == query || kana == query) return 0;
    if (name.startsWith(query) ||
        (nameJa?.startsWith(query) ?? false) ||
        (kana?.startsWith(query) ?? false)) {
      return 1;
    }
    if (name.contains(query) ||
        (nameJa?.contains(query) ?? false) ||
        (kana?.contains(query) ?? false)) {
      return 2;
    }

    // 地名が合わないときだけ、行政区画と国を見る。
    // 「宮城」や「Japan」で絞り込めるが、地名の一致より弱い。
    if (_normalize(place.admin1).contains(query) ||
        _normalize(place.country).contains(query)) {
      return 3;
    }
    return null;
  }

  /// 比較用に揃える。
  ///
  /// 大文字小文字と前後の空白を落とし、**カタカナをひらがなへ寄せる**。
  /// 「ニューヨーク」と「にゅーよーく」、「センダイ」と「せんだい」を
  /// 同じものとして扱うため（かな入力では未変換のひらがなが先に出る）。
  ///
  /// 全角・半角英数の揺れはここでは吸収しない。変換表が要るので、
  /// 必要になってから足す。
  static String _normalize(String value) =>
      _toHiragana(value.trim().toLowerCase());

  /// カタカナ（U+30A1〜30F6）をひらがなへ。
  ///
  /// 長音符（U+30FC）はひらがな表記でもそのまま使うので変換しない。
  static String _toHiragana(String value) {
    return String.fromCharCodes(<int>[
      for (final rune in value.runes)
        if (rune >= 0x30A1 && rune <= 0x30F6) rune - 0x60 else rune,
    ]);
  }
}

/// 地点一覧の読み込み口。実装は infrastructure 層。
abstract interface class PlaceCatalogLoader {
  Future<PlaceCatalog> load();
}
