/// 永続化の provider 群。
///
/// 保存先ディレクトリは `path_provider` から取る。ここだけが端末の
/// ディレクトリ構成を知っていて、repository 自体は渡された場所に書く。
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/settings/display_settings.dart';
import '../domain/storage/ai_export_repository.dart';
import '../domain/storage/birth_data_repository.dart';
import '../domain/storage/display_settings_repository.dart';
import '../infrastructure/storage/file_ai_export_repository.dart';
import '../infrastructure/storage/file_birth_data_repository.dart';
import '../infrastructure/storage/file_display_settings_repository.dart';
import 'chart_providers.dart';

/// 保存先のディレクトリ。
///
/// テストでは `overrideWithValue` で一時ディレクトリに差し替える。
final storageDirectoryProvider = FutureProvider<Directory>(
  (ref) => getApplicationSupportDirectory(),
);

final birthDataRepositoryProvider = FutureProvider<BirthDataRepository>((
  ref,
) async {
  final directory = await ref.watch(storageDirectoryProvider.future);
  return FileBirthDataRepository(directory: directory);
});

final displaySettingsRepositoryProvider =
    FutureProvider<DisplaySettingsRepository>((ref) async {
      final directory = await ref.watch(storageDirectoryProvider.future);
      return FileDisplaySettingsRepository(directory: directory);
    });

/// 起動時に保存済みの状態を読み込む。
///
/// 出生情報が無ければチャートは計算されない（未設定の案内を出す）。
/// 表示設定は読めなくても既定値で続行する。
final restoreSavedStateProvider = FutureProvider<void>((ref) async {
  final birthRepository = await ref.watch(birthDataRepositoryProvider.future);
  final saved = await birthRepository.loadAll();
  if (saved.isNotEmpty) {
    ref.read(birthDataProvider.notifier).state = saved.first;
  }

  final displayRepository = await ref.watch(
    displaySettingsRepositoryProvider.future,
  );
  final settings = await displayRepository.load();
  ref.read(pointDisplayFilterProvider.notifier).state = settings.pointFilter;
  ref.read(aspectFilterProvider.notifier).state = settings.aspectFilter;
});

/// 表示設定の変更を保存へ反映する。
///
/// 「毎回保存ボタンを押させない」要件なので、変更のたびに書き込む。
/// **保存に失敗しても表示は続ける。** フィルタが保存できないことは
/// 操作を止める理由にならない。
///
/// 監視を始めるには、起動時にこの provider を watch する。
final persistDisplaySettingsProvider = Provider<void>((ref) {
  Future<void> persist() async {
    try {
      final repository = await ref.read(
        displaySettingsRepositoryProvider.future,
      );
      await repository.save(
        DisplaySettings(
          pointFilter: ref.read(pointDisplayFilterProvider),
          aspectFilter: ref.read(aspectFilterProvider),
        ),
      );
    } on Object {
      // 保存できなくても操作は続けられる。
    }
  }

  ref.listen(pointDisplayFilterProvider, (_, _) => persist());
  ref.listen(aspectFilterProvider, (_, _) => persist());
});

/// AI 出力の保存先。
///
/// 他の保存物と同じディレクトリの下に `ai_exports/` を作る。
final aiExportRepositoryProvider = FutureProvider<AiExportRepository>((
  ref,
) async {
  final directory = await ref.watch(storageDirectoryProvider.future);
  return FileAiExportRepository(directory: directory);
});

/// 保存済みの AI 出力の一覧（新しい順）。
///
/// 保存のたびに `ref.invalidate` して作り直す。
final savedAiExportsProvider = FutureProvider<List<SavedAiExport>>((ref) async {
  final repository = await ref.watch(aiExportRepositoryProvider.future);
  return repository.list();
});
