/// アプリの版数。
///
/// `pubspec.yaml` は実行時に読めない（アセットに含めていない）ため、
/// ここに定数として持つ。**二重管理になるので、ずれていないことを
/// [test/core/app_version_test.dart] が `pubspec.yaml` を読んで検証する。**
/// 依存パッケージを増やさずにずれを機械的に止めるため。
///
/// AI 出力の `metadata.appVersion` に入る（docs/ai-export-spec.md）。
library;

/// `pubspec.yaml` の `version` と一致させる。
///
/// ビルド番号（`+1`）は含めない。出力に入るのは版数だけ。
const String appVersion = '0.1.0';
