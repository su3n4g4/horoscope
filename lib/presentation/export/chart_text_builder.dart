/// 計算結果を人が読める日本語テキストへ組み立てる。
///
/// 形式は [docs/ai-export-spec.md](../../../docs/ai-export-spec.md) の
/// 「日本語テキスト出力」。そのまま AI へ貼れて、貼る前に人が目で確かめられる形。
///
/// **presentation 層に置いてある。** 日本語の表示名は
/// `astrology_labels.dart` にしか置かない決まり（CLAUDE.md）なので、
/// 日本語を組み立てる処理はドメインへ置けない。
/// 英語キーだけの JSON（`ChartJsonEncoder`）は domain 層にある。
///
/// **解釈は出さない。** 並べるのは計算結果と定義値だけで、
/// 「この配置が何を意味するか」は書かない。
///
/// 守ること 4 つ（spec の「守ること」）。
///
/// 1. **クロスチャートはチャート種別を文字列で書く**（「ネイタル太陽」）。
///    AI は色を見られないので、所属が文面から分からないと解釈できない
/// 2. **逆行を明示する**
/// 3. 度分秒は表示用。**丸める前にサインを判定する**（`ZodiacSign.of` が
///    元の double で判定している）
/// 4. **使用した計算方式を省略しない**
library;

import '../../core/angle.dart';
import '../../core/time_zone.dart';
import '../../domain/ephemeris/ephemeris_gateway.dart';
import '../../domain/export/ai_export_scope.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/aspect_type.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_point_ref.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../../domain/settings/calculation_settings.dart';
import '../chart/point_labels.dart';
import '../l10n/astrology_labels.dart';
import '../list/point_sections.dart';

/// AI へ渡す日本語テキストを組み立てる。
///
/// 引数は `ChartJsonEncoder` と同じものを取る。**同じ計算結果から
/// 2 つの形式を出す**ので、入力が食い違わないようにするため。
///
/// [charts] は内側から外側の順で、先頭はネイタル。
String buildAiExportText({
  required List<HoroscopeChart> charts,
  required List<Aspect> crossChartAspects,
  required CalculationSettings settings,
  required AiExportScope scope,
  required EphemerisEngineInfo engineInfo,
  required DateTime generatedAt,
}) {
  if (charts.isEmpty) {
    throw StateError('出力するチャートがありません');
  }
  if (charts.first.chartType != ChartType.natal) {
    throw StateError('charts の先頭はネイタルである必要があります');
  }

  final natal = charts.first;
  final lines = <String>[];

  void block(String heading, Iterable<String> body) {
    lines.add('【$heading】');
    lines.addAll(body);
    lines.add('');
  }

  block('出力について', <String>[
    // **オフセット付きで書く**（spec の決まり）。人が読む形も併記する。
    '出力日時: ${generatedAt.toUtc().toIso8601String()}'
        '（${_zoned(generatedAt.toUtc(), natal.birthData.timeZoneId)}）',
    '計算エンジン: ${engineInfo.name} ${engineInfo.version}',
    // どのチャートを重ねているかを最初に書く。あとの見出しが読み分けられる。
    '対象: ${charts.map((chart) => labelOfChartType(chart.chartType)).join(' / ')}',
  ]);

  block('出生情報', _birthDataLines(natal));
  block(
    '計算設定',
    _settingsLines(settings, dayChart: natal.partOfFortune?.isDayChart),
  );

  for (final chart in charts) {
    final label = labelOfChartType(chart.chartType);

    block('$label・日時', _chartTimeLines(chart, settings));
    block('$label・天体と感受点', _pointLines(chart, scope));

    if (chart.hasOwnHouses) {
      block('$label・ハウス', _houseLines(chart));
    } else {
      // 自分自身のハウス分割を持たないチャート（progressed、`D-14`）。
      block('$label・ハウス', <String>[
        '${labelOfChartType(chart.houseReference)}のハウスで読む'
            '（$labelは自身のハウス分割を持たない）',
      ]);
    }

    // 両端が出力に入っているものだけ。片端だけだと相手の度数が
    // 出力に無い行が並ぶ。
    final included = scope.includedPointIds(chart);
    final sameChart = _sorted(
      chart.aspects
          .where((aspect) => scope.allowsAspect(aspect, included))
          .toList(growable: false),
    );
    block('$label・アスペクト', <String>[
      if (sameChart.isEmpty) '（なし）',
      for (final aspect in sameChart) _aspectLine(aspect, chart, chart),
    ]);
  }

  if (charts.length > 1) {
    final allIncluded = <String>{
      for (final chart in charts) ...scope.includedPointIds(chart),
    };
    final cross = _sorted(
      crossChartAspects
          .where((aspect) => scope.allowsAspect(aspect, allIncluded))
          .toList(growable: false),
    );
    block('クロスチャートアスペクト', <String>[
      if (cross.isEmpty) '（なし）',
      for (final aspect in cross)
        _crossAspectLine(aspect, natal: natal, charts: charts),
    ]);
  }

  return lines.join('\n').trimRight();
}

List<String> _birthDataLines(HoroscopeChart natal) {
  final data = natal.birthData;
  final local = data.localWallClock;
  // **実際に計算へ渡した UTC をそのまま出す。** ユリウス日（double）から
  // 逆算すると往復の丸めで数マイクロ秒ずれる。
  final utc = TimeZoneService.resolve(
    zoneId: data.timeZoneId,
    localWallClock: data.localWallClock,
  ).utc;

  return <String>[
    // 名前は未入力なら行ごと出さない。空の項目を並べない。
    if (data.name.isNotEmpty) '名前: ${data.name}',
    // 壁時計時刻と UTC の両方を書く。片方だと受け取った側が
    // タイムゾーン変換をやり直して誤差を生む余地が残る。
    '生年月日時: ${local.year}年${local.month}月${local.day}日 '
        '${_hhmm(local)}（${data.timeZoneId}）',
    'UTC: ${utc.toIso8601String()}',
    'ユリウス日: ${natal.julianDay.value}',
    '出生地: ${data.placeName} '
        '緯度 ${data.latitude.toStringAsFixed(6)} / '
        '経度 ${data.longitude.toStringAsFixed(6)}',
  ];
}

List<String> _settingsLines(
  CalculationSettings settings, {
  required bool? dayChart,
}) {
  return <String>[
    'ハウスシステム: ${labelOfHouseSystem(settings.houseSystem)}',
    'ノード: ${labelOfLunarNodeType(settings.lunarNodeType)}',
    'リリス: ${labelOfLilithType(settings.lilithType)}',
    // 判定に使った昼夜も書く。境界の扱いが流派で分かれるので、
    // 式だけでは後から確かめられない。
    'パート・オブ・フォーチュン: '
        '${labelOfPartOfFortuneFormula(settings.partOfFortuneFormula)}'
        '${dayChart == null ? '' : '（判定: ${dayChart ? '昼' : '夜'}）'}',
    '黄道: ${settings.zodiac.id == 'tropical' ? 'トロピカル' : 'サイデリアル'}',
    'プログレスの 1 年: '
        '${labelOfProgressionYearLength(settings.progressionYearLength)}',
    // オーブはチャート種別ごとに違う。使った値を省略しない。
    for (final chartType in ChartType.values)
      'オーブ（${labelOfChartType(chartType)}）: '
          '${_orbSummary(settings, chartType)}',
  ];
}

String _orbSummary(CalculationSettings settings, ChartType chartType) {
  final profile = settings.orbProfiles.forChart(chartType);
  // 全 20 種を並べると読みにくいので、メジャーだけ名前付きで出し、
  // 残りは分類ごとの範囲にする。全件は JSON 出力に入っている。
  final major = AspectType.values
      .where((type) => type.category.id == 'major')
      .map((type) => '${labelOfAspectType(type)} ${profile.orbFor(type)}°')
      .join('、');
  return major;
}

List<String> _chartTimeLines(
  HoroscopeChart chart,
  CalculationSettings settings,
) {
  final zoneId = chart.birthData.timeZoneId;
  final lines = <String>['ユリウス日: ${chart.julianDay.value}'];

  final target = chart.targetDateTime;
  if (target != null) {
    lines.insert(0, '対象日時: ${_zoned(target, zoneId)}');
  } else {
    lines.insert(0, '日時: 出生時刻');
  }

  final progressed = chart.progressedDateTime;
  if (progressed != null) {
    // **対象日時と進行日時は別物。** どちらも書かないと、
    // どの瞬間の天体位置なのかが分からない。
    lines.insert(1, '進行日時（実際に計算した瞬間）: ${_zoned(progressed, zoneId)}');
    lines.insert(
      2,
      '進行の 1 年: ${labelOfProgressionYearLength(settings.progressionYearLength)}',
    );
  }

  return lines;
}

List<String> _pointLines(HoroscopeChart chart, AiExportScope scope) {
  final sections = groupIntoSections(chart.points.where(scope.points.allows));
  final lines = <String>[];

  for (final entry in sections.entries) {
    if (entry.value.isEmpty) continue;
    lines.add('- ${entry.key.label}');
    for (final point in entry.value) {
      lines.add('  ${_pointLine(point, chart)}');
    }
  }

  if (lines.isEmpty) lines.add('（なし）');
  return lines;
}

String _pointLine(ChartPoint point, HoroscopeChart chart) {
  final moving = point is MovingChartPoint ? point : null;
  final house = point.house;

  return <String>[
    // 等幅でないので桁は揃わない。詰め物を入れると余分な空白になる。
    labelOfChartPoint(point),
    '${labelOfZodiacSign(point.sign)} '
        '${Dms.fromDegrees(point.degreeInSign).toDegreeMinuteSecondString()}',
    if (house != null)
      labelOfHouse(
        house,
        reference: chart.houseReference,
        ownChartType: chart.chartType,
      ),
    // 逆行は必ず書く。順行も書いて「書き忘れ」と区別できるようにする。
    if (moving != null) (moving.isRetrograde ? '逆行' : '順行'),
    '黄経 ${point.longitude.toStringAsFixed(6)}°',
  ].join('　');
}

List<String> _houseLines(HoroscopeChart chart) {
  return <String>[
    for (final cusp in chart.cusps)
      '第${cusp.house}ハウス　'
          '${labelOfZodiacSign(cusp.sign)} '
          '${Dms.fromDegrees(cusp.degreeInSign).toDegreeMinuteString()}　'
          '黄経 ${cusp.longitude.toStringAsFixed(6)}°',
  ];
}

String _aspectLine(Aspect aspect, HoroscopeChart from, HoroscopeChart to) {
  return '${_pointName(aspect.from, from)}　'
      '${labelOfAspectType(aspect.type)}　'
      '${_pointName(aspect.to, to)}　'
      'オーブ ${Dms.fromDegrees(aspect.orb).toDegreeMinuteString()}　'
      '（${labelOfAspectCategory(aspect.category)}'
      '　理論角度 ${aspect.exactAngle.toStringAsFixed(2)}°'
      '　分離角 ${aspect.actualSeparation.toStringAsFixed(2)}°）';
}

/// クロスチャートの 1 行。**どちらのチャートの点かを名前に前置する。**
String _crossAspectLine(
  Aspect aspect, {
  required HoroscopeChart natal,
  required List<HoroscopeChart> charts,
}) {
  HoroscopeChart? chartOf(ChartPointRef ref) {
    for (final chart in charts) {
      if (chart.chartType == ref.chartType) return chart;
    }
    return null;
  }

  String named(ChartPointRef ref) =>
      '${labelOfChartType(ref.chartType)}'
      '${_pointName(ref, chartOf(ref))}';

  return '${named(aspect.from)} × ${named(aspect.to)}　'
      '${labelOfAspectType(aspect.type)}　'
      'オーブ ${Dms.fromDegrees(aspect.orb).toDegreeMinuteString()}　'
      '（${labelOfAspectCategory(aspect.category)}）';
}

String _pointName(ChartPointRef ref, HoroscopeChart? chart) {
  final point = chart?.pointById(ref.pointId);
  // 引けなければ内部 ID をそのまま出す。黙って空にしない。
  return point == null ? ref.pointId : labelOfChartPoint(point);
}

List<Aspect> _sorted(List<Aspect> aspects) {
  // カテゴリ順 → オーブの狭い順（`D-19`）。表示上の選択であって
  // 占星術的な強さの断定ではない。
  return <Aspect>[...aspects]..sort((a, b) {
    final byCategory = a.category.priority.compareTo(b.category.priority);
    return byCategory != 0 ? byCategory : a.orb.compareTo(b.orb);
  });
}

String _zoned(DateTime utc, String zoneId) {
  final zoned = TimeZoneService.toZone(zoneId: zoneId, utc: utc);
  return '${zoned.year}年${zoned.month}月${zoned.day}日 '
      '${_hhmm(zoned)} ${zoned.timeZoneName}';
}

String _hhmm(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}';
