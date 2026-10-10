/// 表示設定の永続化ポート。
///
/// 「毎回保存ボタンを押させない」要件なので、変更のたびに書き込む想定。
/// 失敗しても表示は続けられるべきなので、呼び出し側は
/// [StorageException] を致命的に扱わない。
library;

import '../settings/display_settings.dart';

abstract interface class DisplaySettingsRepository {
  /// 保存済みの表示設定を読む。保存が無ければ既定値。
  Future<DisplaySettings> load();

  /// 表示設定を保存する。
  Future<void> save(DisplaySettings settings);
}
