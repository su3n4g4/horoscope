/// 外部ソースから**手で転記した**天体位置の読み込み。
///
/// test/fixtures/ が「実機プローブの出力だけを入れる場所」であるのに対し、
/// test/external/ は「人間が外部ソースから転記した値を入れる場所」。
/// 出どころが違うものを同じディレクトリに混ぜると、
/// どちらが実測でどちらが転記か分からなくなるため厳密に分ける。
///
/// 転記値は fixture の検証に使うだけで、アプリの計算には一切使わない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/settings/house_system.dart';

import 'sign_notation.dart';

/// 外部ソースの独立性。
///
/// 何を検証できるかが変わるので必ず区別する。
/// - [swephBased]: 中身が同じ Swiss Ephemeris のソース（astro.com 等）。
///   「エンジンの呼び出し方が正しいか」を検証できるが、天体暦自体の検証にはならない。
/// - [independent]: 別系統の天体暦（JPL Horizons 等）。天体暦自体を検証できる。
enum ExternalSourceKind {
  swephBased('swephBased'),
  independent('independent');

  const ExternalSourceKind(this.id);
  final String id;

  static ExternalSourceKind fromId(String id) => values.firstWhere(
        (kind) => kind.id == id,
        orElse: () => throw ArgumentError.value(id, 'kind', '未知のソース種別です'),
      );
}

/// 照合できるアングル。ハウス方式に依存しない点のみを対象にする。
enum ExternalAngle {
  ascendant('ascendant'),
  midheaven('midheaven'),
  vertex('vertex');

  const ExternalAngle(this.id);
  final String id;

  static ExternalAngle fromId(String id) => values.firstWhere(
        (angle) => angle.id == id,
        orElse: () => throw ArgumentError.value(id, 'point', '未知のアングルです'),
      );
}

/// 照合時の条件。fixture の基準チャートと一致していなければ照合が無効になる。
class ExternalConditions {
  const ExternalConditions({
    required this.zoneId,
    required this.latitude,
    required this.longitude,
    required this.natalLocalWallClock,
    required this.zodiac,
    required this.houseSystem,
  });

  factory ExternalConditions.fromJson(Map<String, dynamic> json) {
    final natalLocal = json['natalLocal'] as String;
    final parsed = DateTime.parse(natalLocal);
    if (parsed.isUtc) {
      throw ArgumentError.value(
        natalLocal,
        'natalLocal',
        '壁時計時刻として扱うため、末尾に Z を付けないでください',
      );
    }
    return ExternalConditions(
      zoneId: json['zoneId'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      natalLocalWallClock: parsed,
      zodiac: json['zodiac'] as String,
      houseSystem: HouseSystem.fromId(json['houseSystem'] as String),
    );
  }

  final String zoneId;
  final double latitude;
  final double longitude;

  /// 出生地の壁時計時刻。UTC ではない。
  final DateTime natalLocalWallClock;

  final String zodiac;
  final HouseSystem houseSystem;
}

/// 転記した 1 件の観測値に共通する表記。
class SignReading {
  const SignReading({
    required this.signId,
    required this.degrees,
    required this.minutes,
    required this.seconds,
  });

  factory SignReading.fromJson(Map<String, dynamic> json) => SignReading(
        signId: json['sign'] as String,
        degrees: json['degrees'] as int,
        minutes: json['minutes'] as int,
        seconds: json['seconds'] as int?,
      );

  final String signId;
  final int degrees;
  final int minutes;

  /// 秒。分までしか表示しないソースでは null。
  final int? seconds;

  double get longitude => longitudeFromSign(
        signId: signId,
        degrees: degrees,
        minutes: minutes,
        seconds: seconds,
      );

  /// 秒が無い場合に残る表示丸めの幅（分）。
  double get roundingSlackArcminutes => seconds == null ? 0.5 : 0.0;

  @override
  String toString() {
    final base = "$signId $degrees°${minutes.toString().padLeft(2, '0')}'";
    return seconds == null
        ? base
        : '$base${seconds.toString().padLeft(2, '0')}"';
  }
}

/// 天体 1 件の転記値。
class ExternalBodyObservation {
  const ExternalBodyObservation({
    required this.body,
    required this.reading,
    required this.retrograde,
  });

  factory ExternalBodyObservation.fromJson(Map<String, dynamic> json) =>
      ExternalBodyObservation(
        body: EphemerisBody.fromId(json['body'] as String),
        reading: SignReading.fromJson(json),
        retrograde: json['retrograde'] as bool?,
      );

  final EphemerisBody body;
  final SignReading reading;

  /// 逆行表示。ソースに記載が無ければ null（照合しない）。
  final bool? retrograde;

  double get longitude => reading.longitude;
  double get roundingSlackArcminutes => reading.roundingSlackArcminutes;

  @override
  String toString() => '${body.id} $reading';
}

/// アングル 1 件の転記値。
class ExternalAngleObservation {
  const ExternalAngleObservation({
    required this.angle,
    required this.reading,
  });

  factory ExternalAngleObservation.fromJson(Map<String, dynamic> json) =>
      ExternalAngleObservation(
        angle: ExternalAngle.fromId(json['point'] as String),
        reading: SignReading.fromJson(json),
      );

  final ExternalAngle angle;
  final SignReading reading;

  double get longitude => reading.longitude;
  double get roundingSlackArcminutes => reading.roundingSlackArcminutes;

  @override
  String toString() => '${angle.id} $reading';
}

/// 1 ファイル = 1 外部ソースからの転記記録。
class ExternalReference {
  const ExternalReference({
    required this.filePath,
    required this.sourceName,
    required this.sourceKind,
    required this.retrievedOn,
    required this.verifiedAgainstEngineVersion,
    required this.toleranceArcminutes,
    required this.conditions,
    required this.bodies,
    required this.angles,
  });

  factory ExternalReference.fromJson(
    String filePath,
    Map<String, dynamic> json,
  ) {
    final source = json['source'] as Map<String, dynamic>;
    return ExternalReference(
      filePath: filePath,
      sourceName: source['name'] as String,
      sourceKind: ExternalSourceKind.fromId(source['kind'] as String),
      retrievedOn: source['retrievedOn'] as String?,
      verifiedAgainstEngineVersion:
          json['verifiedAgainstEngineVersion'] as String?,
      toleranceArcminutes: (json['toleranceArcminutes'] as num).toDouble(),
      conditions: ExternalConditions.fromJson(
        json['conditions'] as Map<String, dynamic>,
      ),
      bodies: ((json['observations'] as List<dynamic>?) ?? const [])
          .map((entry) => ExternalBodyObservation.fromJson(
                entry as Map<String, dynamic>,
              ))
          .toList(growable: false),
      angles: ((json['angles'] as List<dynamic>?) ?? const [])
          .map((entry) => ExternalAngleObservation.fromJson(
                entry as Map<String, dynamic>,
              ))
          .toList(growable: false),
    );
  }

  factory ExternalReference.fromFile(String path) =>
      ExternalReference.fromJson(
        path,
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
      );

  /// ディレクトリ内の全 JSON を読む。
  ///
  /// 新しい外部ソースを足すときはファイルを置くだけでよく、
  /// テストコードを変更しなくて済むようにしている。
  static List<ExternalReference> loadAll(String directoryPath) {
    final directory = Directory(directoryPath);
    if (!directory.existsSync()) return const <ExternalReference>[];
    final files = directory
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return files
        .map((file) => ExternalReference.fromFile(file.path))
        .toList(growable: false);
  }

  final String filePath;
  final String sourceName;
  final ExternalSourceKind sourceKind;

  /// 転記した日付（ISO-8601 の日付）。未転記なら null。
  final String? retrievedOn;

  /// 照合したときの Swiss Ephemeris の版数。
  ///
  /// エンジンが上がったら照合し直す必要があるため、記録して突き合わせる。
  final String? verifiedAgainstEngineVersion;

  /// 許容誤差（分）。ソースの表示精度に応じて設定する。
  final double toleranceArcminutes;

  final ExternalConditions conditions;
  final List<ExternalBodyObservation> bodies;
  final List<ExternalAngleObservation> angles;

  /// 転記済みの件数（天体＋アングル）。
  int get observationCount => bodies.length + angles.length;

  bool get hasObservations => observationCount > 0;
}
