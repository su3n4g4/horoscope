/// [BirthData] と保存用 JSON の相互変換。
///
/// **ドメインモデルに JSON を持ち込まない。** 保存形式が変わっても
/// ドメインが影響を受けないよう、変換はここに閉じる。
///
/// 保存形式は AI 出力形式（docs/ai-export-spec.md）とは**別物**。
/// AI 出力は `utcDateTime` や `julianDay` のような導出値も含むが、
/// 保存には入力した値だけを残す。導出値は読み込み後に計算し直す。
///
/// JSON キーは英語で固定する（CLAUDE.md）。
library;

import '../../domain/model/birth_data.dart';
import '../../domain/storage/birth_data_repository.dart';

/// 保存形式の版。
///
/// 形式を変えたときに、読み込み側が古いデータを判別できるようにする。
const int birthDataSchemaVersion = 1;

class BirthDataMapper {
  const BirthDataMapper();

  Map<String, Object?> toJson(BirthData birthData) {
    return <String, Object?>{
      'id': birthData.id,
      'name': birthData.name,
      // 壁時計時刻。オフセットを付けない形で保存する。
      'localDateTime': _formatLocal(birthData.localWallClock),
      'timeZone': birthData.timeZoneId,
      'placeName': birthData.placeName,
      'latitude': birthData.latitude,
      'longitude': birthData.longitude,
    };
  }

  BirthData fromJson(Map<String, Object?> json) {
    try {
      final localDateTime = DateTime.parse(json['localDateTime']! as String);
      if (localDateTime.isUtc) {
        throw StorageException(
          '壁時計時刻として保存されていません: ${json['localDateTime']}',
        );
      }
      return BirthData(
        id: json['id']! as String,
        name: (json['name'] as String?) ?? '',
        localWallClock: localDateTime,
        timeZoneId: json['timeZone']! as String,
        placeName: (json['placeName'] as String?) ?? '',
        latitude: (json['latitude']! as num).toDouble(),
        longitude: (json['longitude']! as num).toDouble(),
      );
    } on StorageException {
      rethrow;
    } on Object catch (error) {
      throw StorageException('出生情報を読めませんでした', cause: error);
    }
  }

  /// `1994-02-04T20:01:00` の形。末尾に Z やオフセットを付けない。
  ///
  /// `DateTime.toIso8601String()` はローカル時刻でもオフセットを付けないが、
  /// マイクロ秒まで出るので桁を固定しておく。
  String _formatLocal(DateTime value) {
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    final second = value.second.toString().padLeft(2, '0');
    return '$year-$month-${day}T$hour:$minute:$second';
  }
}
