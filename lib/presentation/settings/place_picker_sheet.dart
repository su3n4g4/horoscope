/// 出生地を一覧から選ぶ Bottom Sheet。
///
/// **選んだ結果は入力欄へ書き写すだけ。** 保存されるのは [BirthData] で、
/// 地点データへの参照は残さない。同梱データを差し替えても、
/// 保存済みの出生情報は動かない。
///
/// 一覧に無い地点は従来どおり手入力できる（docs/decisions.md の D-11）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/place_providers.dart';
import '../../domain/model/place.dart';

/// 選ばれた地点を返す。閉じられたら null。
Future<Place?> showPlacePickerSheet(BuildContext context) {
  return showModalBottomSheet<Place>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _PlacePickerSheet(),
  );
}

class _PlacePickerSheet extends ConsumerStatefulWidget {
  const _PlacePickerSheet();

  @override
  ConsumerState<_PlacePickerSheet> createState() => _PlacePickerSheetState();
}

class _PlacePickerSheetState extends ConsumerState<_PlacePickerSheet> {
  late final TextEditingController _query;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: ref.read(placeQueryProvider));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(placeCatalogProvider);
    final results = ref.watch(placeSearchResultsProvider);
    final query = ref.watch(placeQueryProvider);

    return SafeArea(
      child: Padding(
        // キーボードに隠れないよう、その高さぶん持ち上げる。
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _query,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: '地名で探す',
                    helperText: '日本語でも英語でも探せます（例: 仙台 / Sendai）',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _query.clear();
                              ref.read(placeQueryProvider.notifier).state = '';
                            },
                          ),
                  ),
                  onChanged: (value) {
                    ref.read(placeQueryProvider.notifier).state = value;
                  },
                ),
              ),
              Expanded(
                child: catalog.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => _Message(
                    '地点データを読み込めませんでした。\n'
                    '手入力はこれまでどおり使えます。\n$error',
                  ),
                  data: (loaded) {
                    if (query.trim().isEmpty) {
                      return _Message('${loaded.length} 件から探せます。');
                    }
                    if (results.isEmpty) {
                      // かな入力の途中（未変換）では当たらないことがある。
                      // 読み仮名は同梱データに一部しか入っていないため、
                      // 変換を促したほうが早い。
                      return _Message(
                        _isKanaOnly(query)
                            ? '見つかりませんでした。\n'
                                  '変換して漢字にすると見つかることがあります'
                                  '（例: せんだい → 仙台）。\n'
                                  '英語表記でも探せます。'
                            : '見つかりませんでした。\n'
                                  '一覧に無い地点は、閉じてから直接入力してください。',
                      );
                    }
                    return ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final place = results[index];
                        return ListTile(
                          dense: true,
                          title: Text(place.displayName),
                          subtitle: Text(
                            '${place.qualifier}　${place.timeZoneId}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          onTap: () => Navigator.of(context).pop(place),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ひらがな・カタカナ（と長音符）だけで書かれているか。
///
/// 日本語入力の変換前かどうかの目安に使う。漢字が 1 文字でも混ざれば false。
bool _isKanaOnly(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return false;
  for (final rune in trimmed.runes) {
    if (rune < 0x3041 || rune > 0x30FF) return false;
  }
  return true;
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}
