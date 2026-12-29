/// ホロスコープ円の描画。
///
/// **素案。** 情報密度・配色・半径配分は実機で見てから調整する前提の値。
///
/// ドメインモデルは座標も色も持たない。ここが唯一、感受点を画面上の位置へ
/// 写す場所（CLAUDE.md「描画ロジックをドメインへ持ち込まない」）。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/model/angle_kind.dart';
import '../../domain/model/aspect.dart';
import '../../domain/model/aspect_category.dart';
import '../../domain/model/chart_point.dart';
import '../../domain/model/chart_point_ref.dart';
import '../../domain/model/chart_type.dart';
import '../../domain/model/horoscope_chart.dart';
import '../../domain/model/house_cusp.dart';
import '../../domain/model/zodiac_sign.dart';
import 'chart_geometry.dart';
import 'chart_symbols.dart';

/// 円に描く配色。
///
/// 素案。アスペクトはカテゴリで色を分け、選択時は関係ないものを薄くする。
class WheelPalette {
  const WheelPalette({
    required this.background,
    required this.ring,
    required this.signDivider,
    required this.houseDivider,
    required this.angleLine,
    required this.text,
    required this.dimmedText,
    required this.aspectColors,
  });

  factory WheelPalette.of(ThemeData theme) {
    final scheme = theme.colorScheme;
    return WheelPalette(
      background: scheme.surface,
      ring: scheme.outlineVariant,
      signDivider: scheme.outline,
      houseDivider: scheme.outlineVariant,
      angleLine: scheme.primary,
      text: scheme.onSurface,
      dimmedText: scheme.onSurface.withValues(alpha: 0.5),
      aspectColors: <AspectCategory, Color>{
        // メジャーは濃く、ハーモニックへ向かうほど淡くする。
        AspectCategory.major: scheme.primary,
        AspectCategory.minor: scheme.tertiary,
        AspectCategory.harmonic5: scheme.secondary,
        AspectCategory.harmonic7: scheme.error,
        AspectCategory.harmonic9: scheme.outline,
      },
    );
  }

  final Color background;
  final Color ring;
  final Color signDivider;
  final Color houseDivider;
  final Color angleLine;
  final Color text;
  final Color dimmedText;
  final Map<AspectCategory, Color> aspectColors;

  Color aspectColor(AspectCategory category) => aspectColors[category] ?? ring;
}

/// 画面上に置いた感受点。タップ判定に使う。
class PlacedPoint {
  const PlacedPoint({
    required this.point,
    required this.chartType,
    required this.center,
    required this.radius,
  });

  final ChartPoint point;

  /// どのチャートの環に描いた点か。
  ///
  /// 二重円では同じ天体が内外に 2 つ出るので、タップした点を
  /// 種別まで含めて特定できないと選択が取り違う。
  final ChartType chartType;

  /// 選択状態として持ち回る参照。
  ChartPointRef get ref => point.refIn(chartType);

  /// 記号の中心。
  final Offset center;

  /// タップ判定の半径。
  final double radius;

  bool contains(Offset position) => (position - center).distance <= radius;
}

class HoroscopeWheelPainter extends CustomPainter {
  HoroscopeWheelPainter({
    required this.chart,
    required this.visiblePoints,
    required this.visibleAspects,
    required this.palette,
    required this.textDirection,
    this.outerChart,
    this.outerVisiblePoints = const <ChartPoint>[],
    this.crossChartAspects = const <Aspect>[],
    this.selected,
    this.highlightedHouse,
    this.placements,
  });

  /// 内側のチャート。二重円では土台（ネイタル）。
  ///
  /// **円の向きはこのチャートの ASC で決まる。** 外側の日時を動かしても
  /// サイン環とハウスの位置が動かないので、ネイタルの枠の中で
  /// トランジットが回る見え方になる。
  final HoroscopeChart chart;
  final List<ChartPoint> visiblePoints;
  final List<Aspect> visibleAspects;

  /// 外側に重ねるチャート。null なら単円。
  final HoroscopeChart? outerChart;

  /// 外側の環に描く感受点。
  final List<ChartPoint> outerVisiblePoints;

  /// 内側と外側の間のアスペクト。`from` が内側、`to` が外側。
  final List<Aspect> crossChartAspects;
  final WheelPalette palette;
  final TextDirection textDirection;

  /// 選択中の感受点。非 null なら関係ないアスペクトを薄くする。
  final ChartPointRef? selected;

  /// 強調する室の番号（チャートのハウス詳細で見ている室）。null なら強調しない。
  final int? highlightedHouse;

  /// 描画中に求めた配置の書き出し先。タップ判定に使う。
  final List<PlacedPoint>? placements;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 8;
    final outer = outerChart;
    final layout = outer == null
        ? WheelLayout(radius)
        : WheelLayout.biWheel(radius);
    final ascendant = _ascendantLongitude();

    placements?.clear();

    _paintSignRing(canvas, center, layout, ascendant);
    _paintHouseHighlight(canvas, center, layout, ascendant);
    _paintHouses(canvas, center, layout, ascendant);
    _paintAspects(canvas, center, layout, ascendant);
    _paintPointRing(
      canvas,
      center,
      layout,
      ascendant,
      points: visiblePoints,
      chartType: chart.chartType,
      glyphRadius: layout.planetGlyph,
      tickOuter: layout.planetTickOuter,
      tickInner: layout.planetTickInner,
    );

    if (outer != null) {
      // 2 本の環の境目。どちらの環の記号かを読み分けるための線。
      canvas.drawCircle(
        center,
        layout.ringSeparator,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = palette.ring,
      );
      _paintPointRing(
        canvas,
        center,
        layout,
        ascendant,
        points: outerVisiblePoints,
        chartType: outer.chartType,
        glyphRadius: layout.outerPlanetGlyph,
        tickOuter: layout.outerPlanetTickOuter,
        tickInner: layout.outerPlanetTickInner,
      );
    }

    _paintAngleMarkers(canvas, center, layout, ascendant);
  }

  double _ascendantLongitude() =>
      chart.angleOf(AngleKind.ascendant)?.longitude ??
      chart.cusps.first.longitude;

  // ------------------------------------------------------------------
  // サイン環
  // ------------------------------------------------------------------

  void _paintSignRing(
    Canvas canvas,
    Offset center,
    WheelLayout layout,
    double ascendant,
  ) {
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = palette.ring;

    canvas.drawCircle(center, layout.signOuter, ringPaint);
    canvas.drawCircle(center, layout.signInner, ringPaint);

    final dividerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = palette.signDivider;

    for (final sign in ZodiacSign.values) {
      final angle = screenAngleFor(
        longitude: sign.startLongitude,
        ascendantLongitude: ascendant,
      );
      canvas.drawLine(
        pointOnCircle(center, layout.signInner, angle),
        pointOnCircle(center, layout.signOuter, angle),
        dividerPaint,
      );

      // 記号はサインの真ん中へ置く。
      final middle = screenAngleFor(
        longitude: sign.startLongitude + ZodiacSign.degreesPerSign / 2,
        ascendantLongitude: ascendant,
      );
      _drawText(
        canvas,
        symbolOfSign(sign),
        pointOnCircle(center, layout.signGlyph, middle),
        color: palette.text,
        fontSize: 16,
        asSymbol: true,
      );
    }
  }

  // ------------------------------------------------------------------
  // ハウス
  // ------------------------------------------------------------------

  void _paintHouses(
    Canvas canvas,
    Offset center,
    WheelLayout layout,
    double ascendant,
  ) {
    canvas.drawCircle(
      center,
      layout.houseInner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = palette.ring,
    );

    final cuspPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = palette.houseDivider;

    for (final cusp in chart.cusps) {
      final angle = screenAngleFor(
        longitude: cusp.longitude,
        ascendantLongitude: ascendant,
      );
      canvas.drawLine(
        pointOnCircle(center, layout.houseInner, angle),
        pointOnCircle(center, layout.houseOuter, angle),
        cuspPaint,
      );

      _drawText(
        canvas,
        '${cusp.house}',
        pointOnCircle(
          center,
          layout.houseNumber,
          _middleOfHouse(cusp, ascendant),
        ),
        color: palette.dimmedText,
        fontSize: 10,
      );
    }
  }

  /// [highlightedHouse] の室の帯（ハウス環）を塗る。線と記号より先に描く。
  void _paintHouseHighlight(
    Canvas canvas,
    Offset center,
    WheelLayout layout,
    double ascendant,
  ) {
    final house = highlightedHouse;
    if (house == null || house < 1 || house > chart.cusps.length) return;
    final cusp = chart.cuspOf(house);
    final next = chart.cuspOf(house % houseCount + 1);
    var span = next.longitude - cusp.longitude;
    if (span <= 0) span += 360.0;

    // 画面角度は黄経が増えると減る（screenAngleFor）。掃引は負の向き。
    final start = screenAngleFor(
      longitude: cusp.longitude,
      ascendantLongitude: ascendant,
    );
    final sweep = -span * math.pi / 180.0;

    final outer = Rect.fromCircle(center: center, radius: layout.houseOuter);
    final inner = Rect.fromCircle(center: center, radius: layout.houseInner);
    final path = Path()
      ..arcTo(outer, start, sweep, true)
      ..arcTo(inner, start + sweep, -sweep, false)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = palette.angleLine.withValues(alpha: 0.18),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = palette.angleLine.withValues(alpha: 0.8),
    );
  }

  /// ハウスの中間の画面角度。番号をハウスの真ん中へ置くために使う。
  double _middleOfHouse(HouseCusp cusp, double ascendant) {
    final next = chart.cuspOf(cusp.house % houseCount + 1);
    var span = next.longitude - cusp.longitude;
    if (span <= 0) span += 360.0;
    return screenAngleFor(
      longitude: cusp.longitude + span / 2,
      ascendantLongitude: ascendant,
    );
  }

  // ------------------------------------------------------------------
  // アングル（ASC / MC だけ外へ目立たせる）
  // ------------------------------------------------------------------

  void _paintAngleMarkers(
    Canvas canvas,
    Offset center,
    WheelLayout layout,
    double ascendant,
  ) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = palette.angleLine;

    for (final kind in <AngleKind>[AngleKind.ascendant, AngleKind.midheaven]) {
      final angle = chart.angleOf(kind);
      if (angle == null) continue;

      final screen = screenAngleFor(
        longitude: angle.longitude,
        ascendantLongitude: ascendant,
      );
      canvas.drawLine(
        pointOnCircle(center, layout.houseInner, screen),
        pointOnCircle(center, layout.signOuter, screen),
        paint,
      );
    }
  }

  // ------------------------------------------------------------------
  // 感受点
  // ------------------------------------------------------------------

  /// 感受点の環を 1 本描く。二重円では内側と外側で 2 回呼ぶ。
  ///
  /// 記号の押し広げ（[spreadLongitudes]）は環ごとに独立して行う。
  /// 内外の記号が別の半径にあるので、互いに避ける必要がない。
  void _paintPointRing(
    Canvas canvas,
    Offset center,
    WheelLayout layout,
    double ascendant, {
    required List<ChartPoint> points,
    required ChartType chartType,
    required double glyphRadius,
    required double tickOuter,
    required double tickInner,
  }) {
    if (points.isEmpty) return;

    // ASC / MC / DSC / IC は外側の線で示すので、記号は重ねない。
    final drawn = points
        .where((point) => !_isQuadrantAngle(point))
        .toList(growable: false);
    if (drawn.isEmpty) return;

    final spread = spreadLongitudes(
      drawn.map((point) => point.longitude).toList(growable: false),
      minimumSeparationDegrees: layout.minimumGlyphSeparationDegrees(
        22,
        atRadius: glyphRadius,
      ),
    );

    final tickPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = palette.ring;

    for (var index = 0; index < drawn.length; index++) {
      final point = drawn[index];
      final isSelected =
          selected != null &&
          point.id == selected!.pointId &&
          chartType == selected!.chartType;
      final dimmed = selected != null && !isSelected;

      // 目盛りは本来の黄経、記号はずらした位置。線で結ぶ。
      final trueAngle = screenAngleFor(
        longitude: point.longitude,
        ascendantLongitude: ascendant,
      );
      final glyphAngle = screenAngleFor(
        longitude: spread[index],
        ascendantLongitude: ascendant,
      );

      canvas.drawLine(
        pointOnCircle(center, tickOuter, trueAngle),
        pointOnCircle(center, tickInner, trueAngle),
        tickPaint,
      );

      final glyphCenter = pointOnCircle(center, glyphRadius, glyphAngle);

      if (isSelected) {
        canvas.drawCircle(
          glyphCenter,
          15,
          Paint()
            ..style = PaintingStyle.fill
            ..color = palette.angleLine.withValues(alpha: 0.18),
        );
      }

      _drawText(
        canvas,
        symbolOfPoint(point),
        glyphCenter,
        color: dimmed ? palette.dimmedText : palette.text,
        fontSize: 18,
        asSymbol: true,
      );

      if (point is MovingChartPoint && point.isRetrograde) {
        _drawText(
          canvas,
          retrogradeSymbol,
          glyphCenter + const Offset(13, 8),
          color: dimmed ? palette.dimmedText : palette.text,
          fontSize: 10,
          asSymbol: true,
        );
      }

      placements?.add(
        PlacedPoint(
          point: point,
          chartType: chartType,
          center: glyphCenter,
          radius: 18,
        ),
      );
    }
  }

  bool _isQuadrantAngle(ChartPoint point) {
    return point is AnglePosition &&
        point.kind != AngleKind.vertex &&
        point.kind != AngleKind.antiVertex;
  }

  // ------------------------------------------------------------------
  // アスペクト線
  // ------------------------------------------------------------------

  /// アスペクト線を引く。
  ///
  /// **二重円では内側と外側の間の線だけを引く。** ネイタルどうしの線は
  /// ネイタル表示で見られるもので、二重円に重ねると中心が埋まって
  /// どの線がトランジットのものか読めなくなる。計算結果は減らない。
  void _paintAspects(
    Canvas canvas,
    Offset center,
    WheelLayout layout,
    double ascendant,
  ) {
    final outer = outerChart;
    final innerById = <String, ChartPoint>{
      for (final point in chart.points) point.id: point,
    };
    final outerById = <String, ChartPoint>{
      if (outer != null)
        for (final point in outer.points) point.id: point,
    };

    final drawn = outer == null ? visibleAspects : crossChartAspects;

    for (final aspect in drawn) {
      // 二重円では from が内側、to が外側（CrossChartAspectCalculator）。
      final from = innerById[aspect.from.pointId];
      final to = outer == null
          ? innerById[aspect.to.pointId]
          : outerById[aspect.to.pointId];
      if (from == null || to == null) continue;

      final related = selected == null || aspect.involves(selected!);
      final color = palette.aspectColor(aspect.category);

      canvas.drawLine(
        pointOnCircle(
          center,
          layout.aspectCircle,
          screenAngleFor(
            longitude: from.longitude,
            ascendantLongitude: ascendant,
          ),
        ),
        pointOnCircle(
          center,
          layout.aspectCircle,
          screenAngleFor(
            longitude: to.longitude,
            ascendantLongitude: ascendant,
          ),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = related ? 1.4 : 0.6
          ..color = color.withValues(alpha: related ? 0.75 : 0.12),
      );
    }
  }

  // ------------------------------------------------------------------

  /// 文字を中心揃えで描く。
  ///
  /// [asSymbol] が true のときは同梱の記号フォントを当てる。
  /// 端末のフォントに任せると ♈〜♓ や ♀ ♂ が絵文字になるため。
  /// ハウス番号のような数字は既定フォントのほうが読みやすいので false。
  void _drawText(
    Canvas canvas,
    String text,
    Offset center, {
    required Color color,
    required double fontSize,
    bool asSymbol = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontFamily: asSymbol ? symbolFontFamily : null,
        ),
      ),
      textDirection: textDirection,
    )..layout();

    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(HoroscopeWheelPainter oldDelegate) {
    return oldDelegate.chart != chart ||
        oldDelegate.visiblePoints != visiblePoints ||
        oldDelegate.visibleAspects != visibleAspects ||
        oldDelegate.outerChart != outerChart ||
        oldDelegate.outerVisiblePoints != outerVisiblePoints ||
        oldDelegate.crossChartAspects != crossChartAspects ||
        oldDelegate.selected != selected ||
        oldDelegate.highlightedHouse != highlightedHouse;
  }
}
