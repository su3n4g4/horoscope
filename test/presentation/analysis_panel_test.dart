/// ネイタルの分析パネル（`D-29`〜`D-32`）の UI 状態の検証。
///
/// パネルは選択中の 1 点の「アスペクト」「天体詳細」「ハウス詳細」。全件の
/// マトリクス・区分表は一覧へ移した（test/presentation/list_page_test.dart）。
///
/// 見た目ではなく状態の出入りを見る。天体位置は [SyntheticEphemerisGateway] の
/// 任意値で、実測値ではない。**占星術的な正しさはここでは見ない**
/// （支配星・区分の対応は test/domain/chart_analysis_test.dart）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/analysis_panel_providers.dart';
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/ephemeris_providers.dart';
import 'package:horoscope/application/export_providers.dart';
import 'package:horoscope/application/overlay_providers.dart';
import 'package:horoscope/application/progression_providers.dart';
import 'package:horoscope/application/transit_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_point_ref.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/rulership.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';
import 'package:horoscope/presentation/chart/analysis_panel.dart';
import 'package:horoscope/presentation/chart/aspect_detail_sheet.dart';
import 'package:horoscope/presentation/chart/chart_page.dart';
import 'package:horoscope/presentation/chart/horoscope_wheel_painter.dart';
import 'package:horoscope/presentation/chart/related_aspects_tab.dart';
import 'package:horoscope/presentation/chart/selection_bar.dart';
import 'package:horoscope/presentation/l10n/astrology_labels.dart';
import 'package:horoscope/presentation/list/point_detail_sheet.dart';

import '../support/synthetic_ephemeris_gateway.dart';

/// 全天体に別々の黄経を割り当てたゲートウェイ（chart_page_test と同じ散らし方）。
SyntheticEphemerisGateway _gateway() {
  final bodies = EphemerisBody.values;
  return SyntheticEphemerisGateway(
    longitudes: <EphemerisBody, double>{
      for (var index = 0; index < bodies.length; index++)
        bodies[index]: (index * 360.0 / bodies.length) % 360.0,
    },
  );
}

BirthData _birthData() => BirthData(
  id: 'self',
  name: 'テスト',
  localWallClock: DateTime(1994, 2, 4, 20, 1),
  timeZoneId: 'Asia/Tokyo',
  placeName: 'Sendai',
  latitude: 38.25,
  longitude: 140.88333333333333,
);

Finder _tab(String label) =>
    find.byKey(ValueKey<String>('analysis-tab-$label'));

Finder _wheel() => find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is HoroscopeWheelPainter,
);

/// アスペクトタブの関連行（押すと詳細を開く行）。
Finder _relatedRows() => find.descendant(
  of: find.byType(RelatedAspectsTab),
  matching: find.byIcon(Icons.chevron_right),
);

/// 円に描いた点の位置を押す（描画時の配置を使う）。
Future<void> _tapOnWheel(
  WidgetTester tester,
  String pointId, {
  ChartType chartType = ChartType.natal,
}) async {
  final painter =
      tester.widget<CustomPaint>(_wheel()).painter! as HoroscopeWheelPainter;
  final placed = painter.placements!.firstWhere(
    (placed) => placed.point.id == pointId && placed.ref.chartType == chartType,
  );
  await tester.tapAt(tester.getTopLeft(_wheel()) + placed.center);
  await tester.pumpAndSettle();
}

HoroscopeWheelPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_wheel()).painter! as HoroscopeWheelPainter;

/// シートが円を覆っているか（全面）。
bool _wheelCovered(WidgetTester tester) =>
    tester.getRect(find.byType(AnalysisPanel)).top <=
    tester.getRect(_wheel()).top + 1;

/// 円がシートに覆われず全部見えているか（標準・畳んだ状態）。
bool _wheelVisible(WidgetTester tester) =>
    tester.getRect(find.byType(AnalysisPanel)).top >=
    tester.getRect(_wheel()).bottom - 1;

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  /// 画面の大きさ（論理 px）と文字倍率を決めてチャート画面を立てる。
  Future<ProviderContainer> pump(
    WidgetTester tester, {
    Size size = const Size(412, 1400),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final container = ProviderContainer(
      overrides: <Override>[
        ephemerisGatewayProvider.overrideWithValue(_gateway()),
        clockProvider.overrideWithValue(() => DateTime.utc(2026, 10, 14)),
      ],
    );
    addTearDown(container.dispose);
    container.read(birthDataProvider.notifier).state = _birthData();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ChartPage()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  group('1. パネルの枠', () {
    testWidgets('ネイタルでは円の下に 3 タブが出る', (tester) async {
      final container = await pump(tester);
      expect(_wheel(), findsOneWidget);
      expect(find.byType(AnalysisPanel), findsOneWidget);
      for (final label in <String>['アスペクト', '天体詳細', 'ハウス詳細']) {
        expect(_tab(label), findsOneWidget, reason: label);
      }
      for (final label in <String>['天体', 'ハウス', '区分']) {
        expect(_tab(label), findsNothing, reason: label);
      }
      expect(container.read(analysisTabProvider), AnalysisTab.aspects);
      // 未選択時は案内を出す。
      expect(find.text('円の天体を選択してください'), findsOneWidget);
    });

    testWidgets('トランジット・プログレスでも同じシートを出す', (tester) async {
      await pump(tester);
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisPanel), findsOneWidget);
      expect(_wheel(), findsOneWidget);
      expect(_wheelVisible(tester), isTrue);

      await tester.tap(find.text('プログレス'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisPanel), findsOneWidget);
      expect(_wheelVisible(tester), isTrue);
    });

    testWidgets('全面に引き上げたときだけ円を隠し、タブと選択を保つ', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!.refIn(ChartType.natal);
      container.read(selectedChartPointProvider.notifier).state = sun;
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();

      expect(_wheelVisible(tester), isTrue);
      await tester.tap(find.byTooltip('表を拡大'));
      await tester.pumpAndSettle();
      expect(container.read(analysisPanelExpandedProvider), isTrue);
      expect(_wheelCovered(tester), isTrue);
      expect(container.read(analysisTabProvider), AnalysisTab.house);
      expect(container.read(selectedChartPointProvider), sun);
      // 選択要約（2 段）はシートの最上段に残る。
      expect(find.byType(SelectionBar), findsOneWidget);
      expect(find.byTooltip('選択を解除'), findsOneWidget);

      await tester.tap(find.byTooltip('表を縮小'));
      await tester.pumpAndSettle();
      expect(container.read(analysisPanelExpandedProvider), isFalse);
      expect(_wheelVisible(tester), isTrue);
      expect(container.read(analysisTabProvider), AnalysisTab.house);
      expect(container.read(selectedChartPointProvider), sun);
    });

    testWidgets('全面での戻る操作は標準の高さへ戻す', (tester) async {
      final container = await pump(tester);
      await tester.tap(find.byTooltip('表を拡大'));
      await tester.pumpAndSettle();
      expect(container.read(analysisPanelExpandedProvider), isTrue);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(container.read(analysisPanelExpandedProvider), isFalse);
      expect(find.byType(ChartPage), findsOneWidget);
      expect(_wheelVisible(tester), isTrue);
    });

    testWidgets('見出しを払うと畳め、上へ払うと標準へ戻る', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();
      final standard = tester.getRect(find.byType(AnalysisPanel)).top;

      await tester.fling(_tab('天体詳細'), const Offset(0, 400), 1500);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(AnalysisPanel)).top,
        greaterThan(standard),
      );
      // 畳んでも要約とタブは見えて押せる。
      expect(_tab('アスペクト').hitTestable(), findsOneWidget);
      expect(find.byTooltip('選択を解除').hitTestable(), findsOneWidget);

      await tester.fling(_tab('天体詳細'), const Offset(0, -150), 1000);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(AnalysisPanel)).top,
        moreOrLessEquals(standard, epsilon: 1),
      );
    });

    testWidgets('要約は見出しと補足の 2 段で、関連へ移るボタンは置かない', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();

      final texts = find.descendant(
        of: find.byType(SelectionBar),
        matching: find.byType(Text),
      );
      // 記号・見出し・補足。
      expect(texts, findsNWidgets(3));
      expect(find.byTooltip('太陽の関連を表で見る'), findsNothing);
    });

    testWidgets('詳細を開いているときの戻る操作は詳細だけを閉じる', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('表を拡大'));
      await tester.pumpAndSettle();

      final row = _relatedRows().first;
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(AspectDetailSheet), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AspectDetailSheet), findsNothing);
      expect(container.read(analysisPanelExpandedProvider), isTrue);
    });

    for (final width in <double>[320, 360, 412]) {
      for (final (height, scale) in <(double, double)>[
        (780, 1.0),
        (780, 2.0),
        (480, 1.0),
        (480, 1.5),
      ]) {
        testWidgets('$width×$height・文字 $scale 倍でもはみ出さずに操作できる', (tester) async {
          final container = await pump(
            tester,
            size: Size(width, height),
            textScale: scale,
          );
          final chart = await container.read(natalChartProvider.future);
          container.read(selectedChartPointProvider.notifier).state = chart!
              .planetOf(EphemerisBody.sun)!
              .refIn(ChartType.natal);
          await tester.pumpAndSettle();

          Future<void> tapVisible(Finder finder) async {
            await tester.tap(finder);
            await tester.pumpAndSettle();
          }

          for (final label in <String>['天体詳細', 'ハウス詳細', 'アスペクト']) {
            await tapVisible(_tab(label));
          }
          expect(container.read(analysisTabProvider), AnalysisTab.aspects);

          await tapVisible(find.byTooltip('表を拡大'));
          expect(_wheelCovered(tester), isTrue);
          for (final label in <String>['天体詳細', 'ハウス詳細']) {
            await tapVisible(_tab(label));
          }
          expect(container.read(analysisTabProvider), AnalysisTab.house);
          await tapVisible(find.byTooltip('表を縮小'));
          expect(container.read(analysisPanelExpandedProvider), isFalse);

          await tapVisible(find.byTooltip('選択を解除'));
          expect(container.read(selectedChartPointProvider), isNull);
          // はみ出しがあれば例外として拾われる。
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('2. アスペクトと天体詳細', () {
    testWidgets('円で天体を押すとアスペクトタブに関連行、行で詳細（2 タップ）', (tester) async {
      final container = await pump(tester);
      container.read(analysisTabProvider.notifier).state = AnalysisTab.point;
      await tester.pumpAndSettle();

      await _tapOnWheel(tester, EphemerisBody.sun.id);
      final selected = container.read(selectedChartPointProvider);
      expect(selected?.chartType, ChartType.natal);
      expect(selected?.pointId, EphemerisBody.sun.id);
      expect(container.read(analysisTabProvider), AnalysisTab.aspects);

      final related = container.read(selectedPointAspectsProvider);
      expect(related, isNotEmpty);
      expect(find.text('太陽のアスペクト　${related.length}件'), findsOneWidget);
      expect(_relatedRows(), findsNWidgets(related.length));

      await tester.tap(_relatedRows().first);
      await tester.pumpAndSettle();
      expect(find.byType(AspectDetailSheet), findsOneWidget);
      expect(container.read(selectedChartPointProvider), selected);
    });

    testWidgets('未選択ではアスペクト・天体詳細・ハウス詳細とも案内を出す', (tester) async {
      await pump(tester);
      expect(find.textContaining('円の天体を選ぶと'), findsOneWidget);
      for (final label in <String>['天体詳細', 'ハウス詳細']) {
        await tester.tap(_tab(label));
        await tester.pumpAndSettle();
        expect(find.textContaining('円の天体を選ぶと'), findsOneWidget);
      }
    });

    testWidgets('カテゴリの切替は円の条件だけを変え、一覧・出力とは独立', (tester) async {
      final container = await pump(tester);
      final listCategories = container.read(listAspectCategoriesProvider);
      final scope = container.read(aiExportScopeProvider);

      await tester.tap(find.text(labelOfAspectCategory(AspectCategory.minor)));
      await tester.pumpAndSettle();

      expect(
        container
            .read(aspectFilterProvider)
            .allowsCategory(AspectCategory.minor),
        isTrue,
      );
      expect(container.read(listAspectCategoriesProvider), listCategories);
      expect(container.read(aiExportScopeProvider), scope);
    });

    testWidgets('種別をすべて外すと関連は 0 件、選択は残る', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!.refIn(ChartType.natal);
      container.read(selectedChartPointProvider.notifier).state = sun;
      container.read(aspectFilterProvider.notifier).state =
          AspectFilter.defaults().withCategories(const <AspectCategory>[]);
      await tester.pumpAndSettle();

      expect(find.text('太陽のアスペクト　0件'), findsOneWidget);
      expect(find.text('表示中の種別・天体では成立していません'), findsOneWidget);
      expect(container.read(selectedChartPointProvider), sun);
    });

    testWidgets('天体詳細は選んだ 1 点の精密値を出す', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!;
      container.read(selectedChartPointProvider.notifier).state = sun.refIn(
        ChartType.natal,
      );
      await tester.tap(_tab('天体詳細'));
      await tester.pumpAndSettle();

      expect(find.text('${sun.longitude.toStringAsFixed(6)}°'), findsOneWidget);
      expect(
        find.text('${sun.longitudeSpeedPerDay.toStringAsFixed(6)}°/日'),
        findsOneWidget,
      );
      expect(find.text(sun.isRetrograde ? '逆行' : '順行'), findsWidgets);
      expect(find.text('サイン内度数'), findsOneWidget);
    });
  });

  group('3. ハウス詳細（D-29・D-30）', () {
    /// 円に表示中の点が 2 つ以上いる室と、その点。
    Future<(int, List<String>)> crowdedHouse(ProviderContainer c) async {
      final byHouse = <int, List<String>>{};
      for (final point in c.read(visiblePointsProvider)) {
        final house = point.house;
        if (house == null) continue;
        (byHouse[house] ??= <String>[]).add(point.id);
      }
      final entry = byHouse.entries.firstWhere((e) => e.value.length >= 2);
      return (entry.key, entry.value);
    }

    testWidgets('在室・支配星・支配星の在室を主語付きで分け、円の室を強調する', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!;
      final house = sun.house!;
      container.read(selectedChartPointProvider.notifier).state = sun.refIn(
        ChartType.natal,
      );
      await tester.pumpAndSettle();
      expect(_painter(tester).highlightedHouse, isNull);

      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();

      final row = container.read(houseRulersProvider)[house - 1];
      final rulerName = labelOfBody(row.ruler);
      expect(find.textContaining('太陽の在室ハウス'), findsOneWidget);
      expect(find.text('第$house室の支配星'), findsOneWidget);
      expect(find.text('$rulerNameの在室ハウス'), findsOneWidget);
      expect(
        // 在室天体は円の表示設定で絞る（選択中の点は残す）。
        find.text(
          '第$house室にいる天体（${row.occupants.where((p) => container.read(visiblePointsProvider).any((v) => v.id == p.id) || container.read(selectedChartPointProvider) == p.refIn(ChartType.natal)).length}）',
        ),
        findsOneWidget,
      );
      expect(_painter(tester).highlightedHouse, house);
    });

    testWidgets('初期は伝統式。現代式に替えてもタブ往復で保つ', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();
      expect(
        container.read(rulershipSchemeProvider),
        RulershipScheme.traditional,
      );

      await tester.tap(find.text('現代式'));
      await tester.pumpAndSettle();
      expect(container.read(rulershipSchemeProvider), RulershipScheme.modern);

      await tester.tap(_tab('天体詳細'));
      await tester.pumpAndSettle();
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();
      expect(container.read(rulershipSchemeProvider), RulershipScheme.modern);
    });

    testWidgets('支配方式を替えても計算結果は作り直さない', (tester) async {
      final container = await pump(tester);
      final before = await container.read(natalChartProvider.future);
      container.read(rulershipSchemeProvider.notifier).state =
          RulershipScheme.modern;
      await tester.pumpAndSettle();
      expect(await container.read(natalChartProvider.future), same(before));
    });

    testWidgets('同室の天体を選んでもハウス詳細・シートの高さを保つ', (tester) async {
      final container = await pump(tester);
      final (house, ids) = await crowdedHouse(container);
      container.read(selectedChartPointProvider.notifier).state = ChartPointRef(
        chartType: ChartType.natal,
        pointId: ids.first,
      );
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();
      final top = tester.getRect(find.byType(AnalysisPanel)).top;

      // 表の行から。
      final occupant = find.byKey(
        ValueKey<String>('house-occupant-natal-${ids[1]}'),
      );
      await tester.ensureVisible(occupant);
      await tester.tap(occupant);
      await tester.pumpAndSettle();
      expect(container.read(selectedChartPointProvider)?.pointId, ids[1]);
      expect(container.read(analysisTabProvider), AnalysisTab.house);
      expect(_painter(tester).highlightedHouse, house);

      // 円から。
      await _tapOnWheel(tester, ids.first);
      expect(container.read(selectedChartPointProvider)?.pointId, ids.first);
      expect(container.read(analysisTabProvider), AnalysisTab.house);
      expect(tester.getRect(find.byType(AnalysisPanel)).top, top);
    });

    testWidgets('円で別の室の天体を選ぶとアスペクトタブへ移る', (tester) async {
      final container = await pump(tester);
      final (house, ids) = await crowdedHouse(container);
      final other = container
          .read(visiblePointsProvider)
          .firstWhere((p) => p.house != null && p.house != house);
      container.read(selectedChartPointProvider.notifier).state = ChartPointRef(
        chartType: ChartType.natal,
        pointId: ids.first,
      );
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();

      await _tapOnWheel(tester, other.id);
      expect(container.read(selectedChartPointProvider)?.pointId, other.id);
      expect(container.read(analysisTabProvider), AnalysisTab.aspects);
    });

    testWidgets('支配星の在室ハウスを押すと支配星を選び、ハウス詳細を保つ', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!;
      container.read(selectedChartPointProvider.notifier).state = sun.refIn(
        ChartType.natal,
      );
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();
      final row = container.read(houseRulersProvider)[sun.house! - 1];

      final ruler = find.byKey(const ValueKey<String>('house-detail-ruler'));
      await tester.ensureVisible(ruler);
      await tester.tap(ruler);
      await tester.pumpAndSettle();

      expect(
        container.read(selectedChartPointProvider),
        row.rulerPosition!.refIn(ChartType.natal),
      );
      expect(container.read(analysisTabProvider), AnalysisTab.house);
      expect(_painter(tester).highlightedHouse, row.rulerHouse);
      // 支配星自身の室の見出しに替わる。
      expect(
        find.textContaining('${labelOfBody(row.ruler)}の在室ハウス'),
        findsWidgets,
      );
    });

    testWidgets('在室天体は表示設定の点だけ（選択中の点は残す）', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final visibleIds = container
          .read(visiblePointsProvider)
          .map((p) => p.id)
          .toSet();
      // 円で隠している点が在室し、表示中の点もいる室。
      final house = <int>[for (var h = 1; h <= 12; h++) h].firstWhere(
        (h) =>
            chart!.pointsInHouse(h).any((p) => !visibleIds.contains(p.id)) &&
            chart.pointsInHouse(h).any((p) => visibleIds.contains(p.id)),
      );
      final subject = chart!
          .pointsInHouse(house)
          .firstWhere((p) => visibleIds.contains(p.id));
      container.read(selectedChartPointProvider.notifier).state = subject.refIn(
        ChartType.natal,
      );
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();

      final shown = chart
          .pointsInHouse(house)
          .where((p) => visibleIds.contains(p.id))
          .length;
      expect(find.text('第$house室にいる天体（$shown）'), findsOneWidget);
      for (final point in chart.pointsInHouse(house)) {
        expect(
          find.byKey(ValueKey<String>('house-occupant-natal-${point.id}')),
          visibleIds.contains(point.id) ? findsOneWidget : findsNothing,
          reason: point.id,
        );
      }
    });

    testWidgets('円で非表示の天体は選ばず詳細シートを開き、表示設定を変えない', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!.refIn(ChartType.natal);
      container.read(selectedChartPointProvider.notifier).state = sun;
      final hidden = PointDisplayFilter.defaults().withGroupEnabled(
        ChartPointGroup.majorPlanets,
        false,
      );
      container.read(pointDisplayFilterProvider.notifier).state = hidden;
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();
      expect(find.textContaining('円で非表示'), findsWidgets);

      final ruler = find.byKey(const ValueKey<String>('house-detail-ruler'));
      await tester.ensureVisible(ruler);
      await tester.tap(ruler);
      await tester.pumpAndSettle();

      expect(find.byType(PointDetailSheet), findsOneWidget);
      expect(container.read(selectedChartPointProvider), sun);
      expect(container.read(pointDisplayFilterProvider), same(hidden));
    });
  });

  group('4. 回帰', () {
    testWidgets('タブ・選択・拡大の操作でネイタルを再計算しない', (tester) async {
      final container = await pump(tester);
      final before = await container.read(natalChartProvider.future);

      container.read(selectedChartPointProvider.notifier).state = before!
          .planetOf(EphemerisBody.moon)!
          .refIn(ChartType.natal);
      for (final label in <String>['天体詳細', 'ハウス詳細', 'アスペクト']) {
        await tester.tap(_tab(label));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('表を拡大'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('表を縮小'));
      await tester.pumpAndSettle();

      expect(await container.read(natalChartProvider.future), same(before));
    });

    testWidgets('種別を切り替えると選択と拡大が解除される', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      container.read(analysisPanelExpandedProvider.notifier).state = true;
      await tester.pumpAndSettle();

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      expect(container.read(selectedChartPointProvider), isNull);
      expect(container.read(analysisPanelExpandedProvider), isFalse);

      await tester.tap(find.text('ネイタル'));
      await tester.pumpAndSettle();
      expect(_wheel(), findsOneWidget);
    });
  });

  group('5. 二重円（トランジット・プログレス）', () {
    Future<void> showOverlay(
      WidgetTester tester,
      ProviderContainer container,
      String label,
    ) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      if (label == 'トランジット') {
        await container.read(transitChartProvider.future);
      } else {
        await container.read(progressedChartProvider.future);
      }
      await tester.pumpAndSettle();
    }

    testWidgets('外側の点を選ぶと、その瞬間の位置で要約と天体詳細を出す', (tester) async {
      final container = await pump(tester);
      await showOverlay(tester, container, 'トランジット');
      final transit = container.read(transitChartProvider).valueOrNull!;
      final sun = transit.planetOf(EphemerisBody.sun)!;

      await _tapOnWheel(tester, sun.id, chartType: ChartType.transit);
      expect(
        container.read(selectedChartPointProvider),
        sun.refIn(ChartType.transit),
      );
      expect(find.byType(AnalysisPanel), findsOneWidget);
      // どちらの環の点か、どちらのハウスかを書く（D-22）。
      expect(
        find.descendant(
          of: find.byType(SelectionBar),
          matching: find.textContaining('トランジット'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(SelectionBar),
          matching: find.textContaining('ネイタルの第${sun.house}ハウス'),
        ),
        findsOneWidget,
      );

      await tester.tap(_tab('天体詳細'));
      await tester.pumpAndSettle();
      expect(find.text('${sun.longitude.toStringAsFixed(6)}°'), findsOneWidget);
    });

    testWidgets('アスペクトタブは円の線と同じ組を分けて並べる', (tester) async {
      final container = await pump(tester);
      await showOverlay(tester, container, 'トランジット');
      final natal = await container.read(natalChartProvider.future);
      final transit = container.read(transitChartProvider).valueOrNull!;

      // ネイタルの点: ネイタルの中と、トランジットとの間。
      await _tapOnWheel(tester, EphemerisBody.sun.id);
      final inside = container.read(selectedPointAspectsProvider).length;
      final cross = container
          .read(selectedPointCrossChartAspectsProvider)
          .length;
      // その表示で見たい重ねたチャートとの間を先に出す。
      expect(find.text('トランジットとのアスペクト　$cross件'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('ネイタルの中　$inside件'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(RelatedAspectsTab),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('ネイタルの中　$inside件'), findsOneWidget);

      // 外側の点: 相手はネイタルだけ（外側どうしは円に引かない）。
      await _tapOnWheel(
        tester,
        transit.planetOf(EphemerisBody.sun)!.id,
        chartType: ChartType.transit,
      );
      final outerCross = container
          .read(selectedPointCrossChartAspectsProvider)
          .length;
      expect(find.text('ネイタルとのアスペクト　$outerCross件'), findsOneWidget);
      expect(find.textContaining('ネイタルの中'), findsNothing);
      expect(natal, isNotNull);
    });

    testWidgets('ハウス詳細はネイタルの室で、在室をチャートごとに分ける', (tester) async {
      final container = await pump(tester);
      await showOverlay(tester, container, 'トランジット');
      final natal = await container.read(natalChartProvider.future);
      final transit = container.read(transitChartProvider).valueOrNull!;
      final sun = transit.planetOf(EphemerisBody.sun)!;
      final house = sun.house!;

      await _tapOnWheel(tester, sun.id, chartType: ChartType.transit);
      await tester.tap(_tab('ハウス詳細'));
      await tester.pumpAndSettle();

      expect(_painter(tester).highlightedHouse, house);
      expect(find.textContaining('ネイタルの第$house室'), findsOneWidget);
      expect(
        find.text(
          '第$house室にいるネイタルの天体'
          '（${natal!.pointsInHouse(house).where((p) => container.read(visiblePointsProvider).any((v) => v.id == p.id)).length}）',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          '第$house室にいるトランジットの天体'
          '（${transit.pointsInHouse(house).where((p) => container.read(visibleOverlayPointsProvider).any((v) => v.id == p.id) || p.id == sun.id).length}）',
        ),
        findsOneWidget,
      );
      // 外側の在室天体は選択中の点として印が付く。
      expect(
        find.byKey(ValueKey<String>('house-occupant-transit-${sun.id}')),
        findsOneWidget,
      );
    });

    testWidgets('プログレスでも同じシートで、360dp・文字 2 倍ではみ出さない', (tester) async {
      final container = await pump(
        tester,
        size: const Size(360, 780),
        textScale: 2.0,
      );
      await showOverlay(tester, container, 'プログレス');
      final progressed = container.read(progressedChartProvider).valueOrNull!;
      final moon = progressed.planetOf(EphemerisBody.moon)!;

      container.read(selectedChartPointProvider.notifier).state = moon.refIn(
        ChartType.progressed,
      );
      await tester.pumpAndSettle();
      for (final label in <String>['アスペクト', '天体詳細', 'ハウス詳細']) {
        await tester.tap(_tab(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: label);
      }
      // 狭い画面では日時の操作が高さを取るので、引き上げて中身を読む。
      await tester.tap(find.byTooltip('表を拡大'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('プログレスの月の在室ハウス'), findsOneWidget);
    });
  });
}
