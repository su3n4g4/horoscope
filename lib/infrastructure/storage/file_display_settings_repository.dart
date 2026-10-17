/// 表示設定をローカルの JSON ファイルへ保存する実装。
///
/// 出生情報と同じく、保存先のディレクトリは外から渡す。
///
/// **読み込みは壊れていても落とさない。** 表示設定が読めないことは
/// アプリが使えない理由にならないので、既定値へ落とす。
/// 出生情報（[FileBirthDataRepository]）とはここが違う。あちらは
/// 黙って既定値にすると入力した出生情報が消えたように見えるため例外にする。
library;

import 'dart:convert';
import 'dart:io';

import '../../domain/model/aspect_category.dart';
import '../../domain/model/aspect_type.dart';
import '../../domain/model/asteroid_type.dart';
import '../../domain/settings/aspect_filter.dart';
import '../../domain/settings/display_settings.dart';
import '../../domain/settings/point_display_filter.dart';
import '../../domain/storage/birth_data_repository.dart';
import '../../domain/storage/display_settings_repository.dart';

/// 保存形式の版。
const int displaySettingsSchemaVersion = 1;

class FileDisplaySettingsRepository implements DisplaySettingsRepository {
  FileDisplaySettingsRepository({required Directory directory})
    : _directory = directory;

  final Directory _directory;

  static const String fileName = 'display_settings.json';

  File get _file =>
      File('${_directory.path}${Platform.pathSeparator}$fileName');

  @override
  Future<DisplaySettings> load() async {
    final file = _file;
    if (!file.existsSync()) return DisplaySettings.defaults();

    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, Object?>) return DisplaySettings.defaults();
      if (decoded['schemaVersion'] != displaySettingsSchemaVersion) {
        return DisplaySettings.defaults();
      }
      return _fromJson(decoded);
    } on Object {
      // 壊れていても表示は続けられる。既定値で起動する。
      return DisplaySettings.defaults();
    }
  }

  @override
  Future<void> save(DisplaySettings settings) async {
    final payload = <String, Object?>{
      'schemaVersion': displaySettingsSchemaVersion,
      ..._toJson(settings),
    };

    try {
      if (!_directory.existsSync()) {
        _directory.createSync(recursive: true);
      }
      final temporary = File('${_file.path}.tmp');
      await temporary.writeAsString(
        const JsonEncoder.withIndent('  ').convert(payload),
        flush: true,
      );
      await temporary.rename(_file.path);
    } on Object catch (error) {
      throw StorageException('表示設定の保存に失敗しました', cause: error);
    }
  }

  Map<String, Object?> _toJson(DisplaySettings settings) {
    return <String, Object?>{
      'enabledPointGroups': settings.pointFilter.enabledGroups
          .map((group) => group.id)
          .toList(growable: false),
      'enabledAsteroids': settings.pointFilter.enabledAsteroids
          .map((type) => type.id)
          .toList(growable: false),
      'enabledAspectCategories': settings.aspectFilter.enabledCategories
          .map((category) => category.id)
          .toList(growable: false),
      'disabledAspectTypes': settings.aspectFilter.disabledTypes
          .map((type) => type.id)
          .toList(growable: false),
      'includeSensitivePointPairs':
          settings.aspectFilter.includeSensitivePointPairs,
    };
  }

  DisplaySettings _fromJson(Map<String, Object?> json) {
    return DisplaySettings(
      pointFilter: PointDisplayFilter(
        enabledGroups: _parse(
          json['enabledPointGroups'],
          ChartPointGroup.fromId,
        ),
        enabledAsteroids: _parse(json['enabledAsteroids'], AsteroidType.fromId),
      ),
      aspectFilter: AspectFilter(
        enabledCategories: _parse(
          json['enabledAspectCategories'],
          AspectCategory.fromId,
        ).toList(growable: false),
        disabledTypes: _parse(json['disabledAspectTypes'], AspectType.fromId),
        includeSensitivePointPairs:
            json['includeSensitivePointPairs'] as bool? ?? false,
      ),
    );
  }

  /// 内部 ID のリストを enum の集合へ戻す。
  ///
  /// **知らない ID は黙って捨てる。** 将来 ID が増えた版で保存したファイルを
  /// 古い版が読んでも、読める範囲で動くようにする。
  Set<T> _parse<T>(Object? raw, T Function(String) fromId) {
    if (raw is! List) return <T>{};
    final result = <T>{};
    for (final entry in raw) {
      if (entry is! String) continue;
      try {
        result.add(fromId(entry));
      } on ArgumentError {
        continue;
      }
    }
    return result;
  }
}
