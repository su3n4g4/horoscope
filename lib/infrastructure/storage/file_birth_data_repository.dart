/// 出生情報をローカルの JSON ファイルへ保存する実装。
///
/// 保存先のディレクトリは外から渡す。`path_provider` に依存しないので、
/// テストでは一時ディレクトリを渡せる。アプリ側の配線だけが
/// `getApplicationSupportDirectory()` を使う。
///
/// バックエンドもクラウド同期も使わない（CLAUDE.md の前提）。
library;

import 'dart:convert';
import 'dart:io';

import '../../domain/model/birth_data.dart';
import '../../domain/storage/birth_data_repository.dart';
import 'birth_data_mapper.dart';

class FileBirthDataRepository implements BirthDataRepository {
  FileBirthDataRepository({
    required Directory directory,
    BirthDataMapper mapper = const BirthDataMapper(),
  })  : _directory = directory,
        _mapper = mapper;

  final Directory _directory;
  final BirthDataMapper _mapper;

  static const String fileName = 'birth_data.json';

  File get _file => File('${_directory.path}${Platform.pathSeparator}$fileName');

  @override
  Future<List<BirthData>> loadAll() async {
    final file = _file;
    if (!file.existsSync()) return const <BirthData>[];

    final Object? decoded;
    try {
      decoded = jsonDecode(await file.readAsString());
    } on Object catch (error) {
      throw StorageException('保存ファイルを読めませんでした', cause: error);
    }

    if (decoded is! Map<String, Object?>) {
      throw StorageException('保存ファイルの形式が想定と違います');
    }

    final version = decoded['schemaVersion'];
    if (version != birthDataSchemaVersion) {
      throw StorageException(
        '未知の保存形式です（version: $version、対応: $birthDataSchemaVersion）',
      );
    }

    final entries = decoded['entries'];
    if (entries is! List) {
      throw StorageException('保存ファイルに entries がありません');
    }

    return entries
        .map((entry) => _mapper.fromJson(entry! as Map<String, Object?>))
        .toList(growable: false);
  }

  @override
  Future<BirthData?> load(String id) async {
    for (final birthData in await loadAll()) {
      if (birthData.id == id) return birthData;
    }
    return null;
  }

  @override
  Future<void> save(BirthData birthData) async {
    final current = await loadAll();
    final next = <BirthData>[
      for (final existing in current)
        if (existing.id != birthData.id) existing,
      birthData,
    ];
    await _writeAll(next);
  }

  @override
  Future<void> delete(String id) async {
    final current = await loadAll();
    await _writeAll(
      <BirthData>[
        for (final existing in current)
          if (existing.id != id) existing,
      ],
    );
  }

  Future<void> _writeAll(List<BirthData> entries) async {
    final payload = <String, Object?>{
      'schemaVersion': birthDataSchemaVersion,
      'entries': entries.map(_mapper.toJson).toList(growable: false),
    };

    try {
      if (!_directory.existsSync()) {
        _directory.createSync(recursive: true);
      }
      // 途中で落ちても元のファイルを壊さないよう、一時ファイル経由で置き換える。
      final temporary = File('${_file.path}.tmp');
      await temporary.writeAsString(
        const JsonEncoder.withIndent('  ').convert(payload),
        flush: true,
      );
      await temporary.rename(_file.path);
    } on Object catch (error) {
      throw StorageException('保存に失敗しました', cause: error);
    }
  }
}
