/// 出生情報の永続化ポート。
///
/// ドメインは「どこに・どんな形式で保存するか」を知らない。
/// 実装は infrastructure 層に置く。
///
/// **複数件を扱える形にしてある**（docs/decisions.md の D-03）。
/// MVP では 1 件しか見せないが、構造としては最初からリスト。
library;

import '../model/birth_data.dart';

abstract interface class BirthDataRepository {
  /// 保存済みの出生情報をすべて読む。保存が無ければ空。
  Future<List<BirthData>> loadAll();

  /// 1 件読む。見つからなければ null。
  Future<BirthData?> load(String id);

  /// 保存する。同じ [BirthData.id] があれば差し替える。
  Future<void> save(BirthData birthData);

  /// 削除する。存在しない id を指定しても例外にしない。
  Future<void> delete(String id);
}

/// 永続化層で起きた失敗の唯一の例外型。
///
/// ファイルが壊れている、読めない、といった事情をドメインへ生のまま
/// 伝えないための境界。原因は [cause] に保持する。
class StorageException implements Exception {
  StorageException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => cause == null
      ? 'StorageException: $message'
      : 'StorageException: $message ($cause)';
}
