/// 計算結果を AI へ渡す JSON へ移し替える。
///
/// スキーマは [docs/ai-export-spec.md](../../../docs/ai-export-spec.md)。
/// **解釈は一切行わない。** 並べるのは計算結果と定義値だけで、
/// 「この配置が何を意味するか」は書かない（CLAUDE.md）。
///
/// ```
/// charts[0] … ネイタル（常に先頭）
/// charts[1] … 重ねたチャート（トランジット等）
/// crossChartAspects … どの 1 枚にも属さないのでトップレベル（D-23）
/// ```
///
/// 設計上の約束 3 つ。
///
/// 1. **数値は出力時にだけ丸める**（`D-17`、小数 6 桁）。計算には常に元の
///    `double` を使う。丸めた値を計算へ戻さない
/// 2. **キーと値の ID は英語で固定**。日本語表示名はここへ入れない
/// 3. **範囲の絞り込みは [AiExportScope]**。チャートの表示フィルタは見ない
library;

import 'dart:convert';

import '../../core/app_version.dart';
import '../../core/time_zone.dart';
import '../ephemeris/ephemeris_gateway.dart';
import '../model/aspect.dart';
import '../model/aspect_type.dart';
import '../model/asteroid_type.dart';
import '../model/birth_data.dart';
import '../model/chart_point.dart';
import '../model/chart_point_ref.dart';
import '../model/chart_type.dart';
import '../model/horoscope_chart.dart';
import '../model/house_cusp.dart';
import '../settings/calculation_settings.dart';
import 'ai_export_scope.dart';

/// この出力スキーマの版（`D-16`）。
///
/// スキーマを変えたら上げる。`charts` を配列にした時点で `2`（`D-23`）。
/// 自前のカスプを `ownHouses` へ分けた時点で `3`（`D-27`）。
const String aiExportSchemaVersion = '3';

/// 黄経などの角度を出力するときの小数桁数（`D-17`）。
const int exportedAngleFractionDigits = 6;

class ChartJsonEncoder {
  const ChartJsonEncoder({
    required this.charts,
    required this.crossChartAspects,
    required this.settings,
    required this.scope,
    required this.engineInfo,
    required this.generatedAt,
  });

  /// 出力するチャート。**内側から外側の順**で、先頭はネイタル。
  ///
  /// `birthData` の UTC とユリウス日は先頭のチャートから取る
  /// （出生時刻の計算に実際に使った値をそのまま出すため）。
  final List<HoroscopeChart> charts;

  /// チャートをまたぐアスペクト。重ねていなければ空。
  final List<Aspect> crossChartAspects;

  final CalculationSettings settings;
  final AiExportScope scope;
  final EphemerisEngineInfo engineInfo;

  /// 出力時刻。`DateTime.now()` を内部で呼ばない（テストで固定できるように）。
  final DateTime generatedAt;

  /// JSON 文字列。人が読める形に整形する（そのまま AI へ貼るため）。
  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toMap());

  Map<String, Object?> toMap() {
    if (charts.isEmpty) {
      throw StateError('出力するチャートがありません');
    }
    if (charts.first.chartType != ChartType.natal) {
      throw StateError('charts の先頭はネイタルである必要があります');
    }

    return <String, Object?>{
      'metadata': _metadata(),
      'settings': _settings(),
      'charts': <Object?>[for (final chart in charts) _chart(chart)],
      'crossChartAspects': <Object?>[
        for (final aspect in crossChartAspects)
          // 両端が出力に入っているものだけ。
          if (scope.allowsAspect(aspect, _allIncludedPointIds()))
            _aspect(aspect),
      ],
    };
  }

  // ------------------------------------------------------------------
  // metadata / settings
  // ------------------------------------------------------------------

  Map<String, Object?> _metadata() => <String, Object?>{
    // **オフセット付きで書く**（spec の `metadata` の決まり）。
    // ローカル時刻のまま出すと「どの地域の時刻か」が読めず、
    // ファイル名（UTC）とも食い違って見える。
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    'appVersion': appVersion,
    // エンジン名と版数はハードコードせずゲートウェイから取る。
    'calculationEngine': engineInfo.name,
    'calculationEngineVersion': engineInfo.version,
    'schemaVersion': aiExportSchemaVersion,
  };

  Map<String, Object?> _settings() => <String, Object?>{
    'houseSystem': settings.houseSystem.id,
    'lunarNodeType': settings.lunarNodeType.id,
    'lilithType': settings.lilithType.id,
    'partOfFortuneFormula': settings.partOfFortuneFormula.id,
    'orbProfiles': <String, Object?>{
      for (final chartType in ChartType.values)
        chartType.id: <String, Object?>{
          for (final type in AspectType.values)
            type.id: _angle(
              settings.orbProfiles.forChart(chartType).orbFor(type),
            ),
        },
    },
    // ここは **AI 出力設定**の値。チャートの表示フィルタではない。
    'enabledAspectTypes': <String>[
      for (final type in AspectType.values)
        if (scope.aspects.allowsType(type)) type.id,
    ],
    // 感受点は ID で出す。チャートが持つ点へ範囲を当てた結果なので、
    // 「何が出力に入っているか」がそのまま読める。
    'enabledPoints': <String>[
      for (final point in charts.first.points)
        if (scope.points.allows(point)) point.id,
    ],
    'enabledAsteroids': <String>[
      for (final type in AsteroidType.values)
        if (scope.points.enabledAsteroids.contains(type)) type.id,
    ],
    'zodiac': settings.zodiac.id,
    // progressed を出力していなくても方式は出す。設定値そのものなので、
    // 「どの方式で計算する設定だったか」は後から解釈に要る。
    'progressionYearLength': settings.progressionYearLength.id,
  };

  /// 出力に入るすべてのチャートの感受点 ID。
  ///
  /// クロスチャートは両端が別のチャートにいるので、まとめて見る。
  Set<String> _allIncludedPointIds() => <String>{
    for (final chart in charts) ...scope.includedPointIds(chart),
  };

  // ------------------------------------------------------------------
  // chart
  // ------------------------------------------------------------------

  Map<String, Object?> _chart(HoroscopeChart chart) {
    final natal = charts.first;

    return <String, Object?>{
      'chartType': chart.chartType.id,
      // 在室ハウスをどのチャートのカスプで判定したか（`D-22`）。
      // 番号だけでは後から解釈できない。
      'houseReference': chart.houseReference.id,
      'birthData': _birthData(chart.birthData, natal: natal),
      'targetDateTime': chart.targetDateTime?.toIso8601String(),
      'progressedDateTime': chart.progressedDateTime?.toIso8601String(),
      'planets': _points(chart.planets),
      'angles': _points(chart.angles),
      'nodes': _points(chart.nodes),
      'lilith': _point(chart.lilith),
      'partOfFortune': _point(chart.partOfFortune),
      'chiron': _point(chart.chiron),
      'asteroids': _points(chart.asteroids),
      // **在室判定に使ったカスプだけを `houses` に出す**（`D-27`）。
      // 重ねたチャートの自前のカスプは別のキーへ逃がす。同じ名前で並べると、
      // 点の `house`（ネイタル基準）と `houses` の番号が別物を指してしまう。
      ..._houseEntries(chart),
      'aspects': <Object?>[
        for (final aspect in chart.aspects)
          if (scope.allowsAspect(aspect, scope.includedPointIds(chart)))
            _aspect(aspect),
      ],
    };
  }

  /// 出生情報。**壁時計時刻と UTC の両方を入れる。**
  ///
  /// どちらか一方だと受け取った側がタイムゾーン変換をやり直して誤差を生む。
  /// UTC とユリウス日は [natal] の計算に実際に使った値から出す。
  Map<String, Object?> _birthData(
    BirthData data, {
    required HoroscopeChart natal,
  }) => <String, Object?>{
    'name': data.name,
    'localDateTime': data.localWallClock.toIso8601String(),
    'timeZone': data.timeZoneId,
    // **実際に計算へ渡した UTC をそのまま出す。**
    // ユリウス日（double）から逆算すると、往復の丸めで数マイクロ秒
    // ずれた時刻が出る（`...T11:01:00.000010Z` のような値になる）。
    'utcDateTime': TimeZoneService.resolve(
      zoneId: data.timeZoneId,
      localWallClock: data.localWallClock,
    ).utc.toIso8601String(),
    // 計算の起点。角度ではないので丸めない。
    'julianDay': natal.julianDay.value,
    'placeName': data.placeName,
    'latitude': _angle(data.latitude),
    'longitude': _angle(data.longitude),
  };

  List<Object?> _points(Iterable<ChartPoint> points) => <Object?>[
    for (final point in points)
      if (scope.points.allows(point)) _pointMap(point),
  ];

  Object? _point(ChartPoint? point) {
    if (point == null) return null;
    return scope.points.allows(point) ? _pointMap(point) : null;
  }

  Map<String, Object?> _pointMap(ChartPoint point) {
    final map = <String, Object?>{
      'id': point.id,
      'longitude': _angle(point.longitude),
      'sign': point.sign.id,
      'degreeInSign': _angle(point.degreeInSign),
      'house': point.house,
      // 黄経速度が負なら逆行。天文学的事実であって慣習ではない。
      'isRetrograde': point is MovingChartPoint && point.isRetrograde,
    };

    // 種別ごとの追加フィールド。
    switch (point) {
      case BodyPosition(
        :final latitude,
        :final distanceAu,
        :final longitudeSpeedPerDay,
      ):
        map['latitude'] = _angle(latitude);
        map['distanceAu'] = _angle(distanceAu);
        map['longitudeSpeedPerDay'] = _angle(longitudeSpeedPerDay);
        if (point is AsteroidPosition) {
          map['asteroidType'] = point.asteroidType.id;
        }
      case AnglePosition(:final kind, :final isDerived):
        map['kind'] = kind.id;
        map['isDerived'] = isDerived;
      case LunarNodePosition(:final direction, :final nodeType):
        map['direction'] = direction.id;
        map['nodeType'] = nodeType.id;
      case LilithPosition(:final type):
        map['lilithType'] = type.id;
      case PartOfFortunePosition(:final formula, :final isDayChart):
        map['formula'] = formula.id;
        // 判定に使った昼夜フラグ。境界の扱いが流派で分かれるので必ず出す。
        map['isDayChart'] = isDayChart;
    }

    return map;
  }

  /// ハウスのカスプ。**キー名がどのチャートの分割かを語るようにする**（`D-27`）。
  ///
  /// - `houses` … 点の `house` を判定したカスプ（`houseReference` が自分自身）
  /// - `ownHouses` … このチャート自身の分割。在室判定には使っていない。
  ///   自前の分割を持たないチャート（progressed、`D-14`）では空配列になる
  Map<String, Object?> _houseEntries(HoroscopeChart chart) {
    final key = chart.houseReference == chart.chartType
        ? 'houses'
        : 'ownHouses';
    return <String, Object?>{
      key: <Object?>[for (final cusp in chart.cusps) _cusp(cusp)],
    };
  }

  Map<String, Object?> _cusp(HouseCusp cusp) => <String, Object?>{
    'house': cusp.house,
    'cuspLongitude': _angle(cusp.longitude),
    'sign': cusp.sign.id,
    'degreeInSign': _angle(cusp.degreeInSign),
  };

  Map<String, Object?> _aspect(Aspect aspect) => <String, Object?>{
    'from': _ref(aspect.from),
    'to': _ref(aspect.to),
    'aspectType': aspect.type.id,
    'category': aspect.category.id,
    'harmonic': aspect.harmonic,
    'exactAngle': _angle(aspect.exactAngle),
    'actualSeparation': _angle(aspect.actualSeparation),
    'orb': _angle(aspect.orb),
  };

  /// **`chartType` を落とさない。** クロスチャートでは `from` と `to` で
  /// 異なり、どちらのチャートの点かはデータとして持つ必要がある。
  Map<String, Object?> _ref(ChartPointRef ref) => <String, Object?>{
    'chartType': ref.chartType.id,
    'pointId': ref.pointId,
  };

  /// 出力時の丸め（`D-17`）。計算には元の `double` を使う。
  static double _angle(double value) =>
      double.parse(value.toStringAsFixed(exportedAngleFractionDigits));
}
