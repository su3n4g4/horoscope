/// `appVersion` 定数が `pubspec.yaml` とずれていないことの検証。
///
/// 定数は二重管理なので、ずれたら機械的に落とす。
/// `pubspec.yaml` を上げて定数を忘れると、AI 出力の `metadata.appVersion` が
/// 嘘になる。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/core/app_version.dart';

void main() {
  test('appVersion が pubspec.yaml の version と一致する', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final line = pubspec.firstWhere(
      (line) => line.startsWith('version:'),
      orElse: () => throw StateError('pubspec.yaml に version がありません'),
    );

    // `0.1.0+1` のビルド番号は落として比較する。
    final declared = line.substring('version:'.length).trim().split('+').first;

    expect(
      appVersion,
      declared,
      reason: 'pubspec.yaml を上げたら lib/core/app_version.dart も直す',
    );
  });
}
