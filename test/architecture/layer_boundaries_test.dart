/// 層の依存方向を機械的に検証する。
///
/// 「UI から Swiss Ephemeris を直接呼ばない」「ドメインを Flutter から独立させる」
/// という取り決めは、レビューではなくテストで守る。
/// 新しいファイルを追加した瞬間に破れば、このテストが落ちる。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 層ごとの禁止 import。
///
/// キーは lib/ 配下のディレクトリ、値は「その層が import してはいけないパッケージ」。
const Map<String, List<String>> _forbiddenImports = {
  // core / domain は純 Dart。Flutter にも計算エンジンにも依存しない。
  'core': ['package:flutter/', 'dart:ui', 'package:sweph/'],
  'domain': ['package:flutter/', 'dart:ui', 'package:sweph/'],

  // application はウィジェットを知らない。計算エンジンにも直接触らない。
  'application': [
    'package:flutter/material.dart',
    'package:flutter/cupertino.dart',
    'package:flutter/widgets.dart',
    'package:sweph/',
  ],

  // presentation は計算エンジンに触れない（ポート経由のみ）。
  'presentation': ['package:sweph/'],
};

/// `package:sweph` を import してよい唯一のディレクトリ。
const String _swephAllowedDirectory = 'lib/infrastructure/ephemeris';

final RegExp _importPattern = RegExp(r'''^\s*import\s+['"]([^'"]+)['"]''');

void main() {
  final libraryDirectory = Directory('lib');

  test('lib/ が存在する', () {
    expect(libraryDirectory.existsSync(), isTrue);
  });

  test('各層が禁止された import を持たない', () {
    final violations = <String>[];

    for (final file in _dartFilesIn(libraryDirectory)) {
      final relativePath = _normalize(file.path);
      final layer = _layerOf(relativePath);
      if (layer == null) continue;

      final forbidden = _forbiddenImports[layer];
      if (forbidden == null) continue;

      for (final import in _importsOf(file)) {
        for (final prefix in forbidden) {
          if (import.startsWith(prefix)) {
            violations.add('$relativePath -> $import ($layer 層は $prefix を禁止)');
          }
        }
      }
    }

    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('package:sweph の import は infrastructure/ephemeris のみ', () {
    final violations = <String>[];

    for (final file in _dartFilesIn(libraryDirectory)) {
      final relativePath = _normalize(file.path);
      final imports = _importsOf(file);
      final usesSweph = imports.any(
        (import) => import.startsWith('package:sweph/'),
      );
      if (!usesSweph) continue;
      if (relativePath.startsWith(_swephAllowedDirectory)) continue;
      violations.add(relativePath);
    }

    expect(
      violations,
      isEmpty,
      reason:
          'package:sweph は $_swephAllowedDirectory 配下でのみ import できます:\n'
          '${violations.join('\n')}',
    );
  });

  test('domain は infrastructure / presentation を参照しない', () {
    final violations = <String>[];

    for (final file in _dartFilesIn(Directory('lib/domain'))) {
      for (final import in _importsOf(file)) {
        if (import.contains('infrastructure/') ||
            import.contains('presentation/')) {
          violations.add('${_normalize(file.path)} -> $import');
        }
      }
    }

    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}

Iterable<File> _dartFilesIn(Directory directory) {
  if (!directory.existsSync()) return const <File>[];
  return directory
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'));
}

String _normalize(String path) => path.replaceAll(r'\', '/');

/// `lib/<layer>/...` の `<layer>` を返す。lib 直下のファイルは null。
String? _layerOf(String relativePath) {
  final segments = relativePath.split('/');
  if (segments.length < 3 || segments.first != 'lib') return null;
  return segments[1];
}

List<String> _importsOf(File file) {
  return file
      .readAsLinesSync()
      .map((line) => _importPattern.firstMatch(line)?.group(1))
      .whereType<String>()
      .toList();
}
