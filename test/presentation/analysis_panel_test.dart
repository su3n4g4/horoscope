/// ネイタルの分析パネル（`D-29`〜`D-31`）の UI 状態の検証。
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
import 'package:horoscope/application/transit_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/rulership.dart';
import 'package:horoscope/domain/model/sign_classification.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';
import 'package:horoscope/presentation/chart/analysis_panel.dart';
import 'package:horoscope/presentation/chart/aspect_detail_sheet.dart';
import 'package:horoscope/presentation/chart/chart_page.dart';
import 'package:horoscope/presentation/chart/horoscope_wheel_painter.dart';
import 'package:horoscope/presentation/chart/selection_bar.dart';
import 'package:horoscope/presentation/l10n/astrology_labels.dart';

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
    testWidgets('ネイタルでは円の下に 4 タブが出る', (tester) async {
      await pump(tester);
      expect(_wheel(), findsOneWidget);
      expect(find.byType(AnalysisPanel), findsOneWidget);
      for (final label in <String>['天体', 'アスペクト', 'ハウス', '区分']) {
        expect(_tab(label), findsOneWidget, reason: label);
      }
      // 未選択時は案内を出す。
      expect(find.text('円または表から天体を選択'), findsOneWidget);
    });

    testWidgets('トランジット・プログレスでは出さない（二重円は従来どおり）', (tester) async {
      await pump(tester);
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisPanel), findsNothing);
      expect(_wheel(), findsOneWidget);

      await tester.tap(find.text('プログレス'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisPanel), findsNothing);
    });

    testWidgets('全面に引き上げたときだけ円を隠し、タブと選択を保つ', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!.refIn(ChartType.natal);
      container.read(selectedChartPointProvider.notifier).state = sun;
      await tester.tap(_tab('ハウス'));
      await tester.pumpAndSettle();

      expect(_wheelVisible(tester), isTrue);
      await tester.tap(find.byTooltip('表を拡大'));
      await tester.pumpAndSettle();
      expect(container.read(analysisPanelExpandedProvider), isTrue);
      expect(_wheelCovered(tester), isTrue);
      expect(container.read(analysisTabProvider), AnalysisTab.houses);
      expect(container.read(selectedChartPointProvider), sun);
      // 選択要約（1 行）はシートの最上段に残る。
      expect(find.byType(SelectionBar), findsOneWidget);
      expect(find.byTooltip('選択を解除'), findsOneWidget);

      await tester.tap(find.byTooltip('表を縮小'));
      await tester.pumpAndSettle();
      expect(container.read(analysisPanelExpandedProvider), isFalse);
      expect(_wheelVisible(tester), isTrue);
      expect(container.read(analysisTabProvider), AnalysisTab.houses);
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

      await tester.fling(_tab('天体'), const Offset(0, 400), 1500);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(AnalysisPanel)).top,
        greaterThan(standard),
      );
      // 畳んでも要約とタブは見えて押せる。
      expect(_tab('アスペクト').hitTestable(), findsOneWidget);
      expect(find.byTooltip('選択を解除').hitTestable(), findsOneWidget);

      await tester.fling(_tab('天体'), const Offset(0, -150), 1000);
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
      container.read(analysisTabProvider.notifier).state = AnalysisTab.aspects;
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('表を拡大'));
      await tester.pumpAndSettle();

      final pair = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('matrix-pair-'),
      );
      await tester.ensureVisible(pair.first);
      await tester.tap(pair.first);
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

          for (final label in <String>['アスペクト', 'ハウス', '区分', '天体']) {
            await tapVisible(_tab(label));
          }
          expect(container.read(analysisTabProvider), AnalysisTab.points);

          await tapVisible(find.byTooltip('表を拡大'));
          expect(_wheelCovered(tester), isTrue);
          for (final label in <String>['アスペクト', 'ハウス', '区分']) {
            await tapVisible(_tab(label));
          }
          expect(container.read(analysisTabProvider), AnalysisTab.signs);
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

  group('2. 天体表とアスペクト', () {
    testWidgets('天体表の行は円と同じ表示対象で、押すと選択する', (tester) async {
      final container = await pump(tester);
      final visible = container.read(visiblePointsProvider);
      final moon = visible.firstWhere((p) => p.id == EphemerisBody.moon.id);

      await tester.tap(find.text(labelOfBody(EphemerisBody.moon)).last);
      await tester.pumpAndSettle();
      expect(
        container.read(selectedChartPointProvider),
        moon.refIn(ChartType.natal),
      );
    });

    testWidgets('同一ペアを一度だけ描き、対角線で選択する', (tester) async {
      final container = await pump(tester);
      container.read(analysisTabProvider.notifier).state = AnalysisTab.aspects;
      await tester.pumpAndSettle();

      final visible = container.read(visiblePointsProvider);
      final aspects = container.read(visibleAspectsProvider);
      final pairs = <String>{
        for (final aspect in aspects)
          (<String>[aspect.from.pointId, aspect.to.pointId]..sort()).join('|'),
      };
      final cells = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('matrix-pair-'),
      );
      expect(cells.evaluate().length, pairs.length);

      final diagonal = find.byKey(
        ValueKey<String>('matrix-diagonal-${visible.first.id}'),
      );
      expect(diagonal, findsOneWidget);
      await tester.tap(diagonal);
      await tester.pumpAndSettle();
      expect(
        container.read(selectedChartPointProvider),
        visible.first.refIn(ChartType.natal),
      );
    });

    testWidgets('交点で詳細を開き、閉じても選択は変わらない', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final aspect = container.read(visibleAspectsProvider).first;
      final selected = aspect.from;
      container.read(selectedChartPointProvider.notifier).state = selected;
      container.read(analysisTabProvider.notifier).state = AnalysisTab.aspects;
      await tester.pumpAndSettle();

      final visible = container.read(visiblePointsProvider);
      final a = visible.indexWhere((p) => p.id == aspect.from.pointId);
      final b = visible.indexWhere((p) => p.id == aspect.to.pointId);
      final row = visible[a > b ? a : b].id;
      final column = visible[a > b ? b : a].id;
      final cell = find.byKey(ValueKey<String>('matrix-pair-$row-$column'));
      await tester.ensureVisible(cell);
      await tester.tap(cell);
      await tester.pumpAndSettle();
      expect(find.byType(AspectDetailSheet), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(AspectDetailSheet), findsNothing);
      expect(container.read(selectedChartPointProvider), selected);
      expect(container.read(analysisTabProvider), AnalysisTab.aspects);
      // 計算結果はそのまま。
      expect(await container.read(natalChartProvider.future), same(chart));
    });

    testWidgets('カテゴリの切替は円の条件だけを変え、一覧・出力とは独立', (tester) async {
      final container = await pump(tester);
      container.read(analysisTabProvider.notifier).state = AnalysisTab.aspects;
      await tester.pumpAndSettle();
      final listFilter = container.read(aspectListFilterProvider);
      final scope = container.read(aiExportScopeProvider);

      await tester.tap(find.text(labelOfAspectCategory(AspectCategory.minor)));
      await tester.pumpAndSettle();

      expect(
        container
            .read(aspectFilterProvider)
            .allowsCategory(AspectCategory.minor),
        isTrue,
      );
      expect(container.read(aspectListFilterProvider), listFilter);
      expect(container.read(aiExportScopeProvider), scope);
    });

    testWidgets('種別をすべて外すと交点は 0 件、選択は残る', (tester) async {
      final container = await pump(tester);
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!.refIn(ChartType.natal);
      container.read(selectedChartPointProvider.notifier).state = sun;
      container.read(aspectFilterProvider.notifier).state =
          AspectFilter.defaults().withCategories(const <AspectCategory>[]);
      container.read(analysisTabProvider.notifier).state = AnalysisTab.aspects;
      await tester.pumpAndSettle();

      // 凡例と関連一覧はマトリクスの下。縦の一覧をスクロールして確かめる。
      final list = find
          .descendant(
            of: find.byType(AnalysisPanel),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            ),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('表示中のアスペクト種別がありません'),
        200,
        scrollable: list,
      );
      await tester.scrollUntilVisible(
        find.textContaining('のアスペクト　0件'),
        200,
        scrollable: list,
      );
      expect(container.read(selectedChartPointProvider), sun);
    });

    testWidgets('非表示の天体はマトリクスに出さない', (tester) async {
      final container = await pump(tester);
      container
          .read(pointDisplayFilterProvider.notifier)
          .state = PointDisplayFilter.defaults().withGroupEnabled(
        ChartPointGroup.nodes,
        false,
      );
      container.read(analysisTabProvider.notifier).state = AnalysisTab.aspects;
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          ValueKey<String>('matrix-diagonal-${EphemerisBody.meanNode.id}'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey<String>('matrix-diagonal-${EphemerisBody.sun.id}')),
        findsOneWidget,
      );
    });
  });

  group('3. 支配星表（D-30）', () {
    testWidgets('初期は伝統式で 12 行。現代式に替えてもタブ往復で保つ', (tester) async {
      final container = await pump(tester);
      await tester.tap(_tab('ハウス'));
      await tester.pumpAndSettle();
      expect(
        container.read(rulershipSchemeProvider),
        RulershipScheme.traditional,
      );
      expect(container.read(houseRulersProvider), hasLength(12));

      await tester.tap(find.text('現代式'));
      await tester.pumpAndSettle();
      expect(container.read(rulershipSchemeProvider), RulershipScheme.modern);

      await tester.tap(_tab('天体'));
      await tester.pumpAndSettle();
      await tester.tap(_tab('ハウス'));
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

    testWidgets('飛び先を押すと支配星を選んでアスペクトタブへ移る', (tester) async {
      final container = await pump(tester);
      await tester.tap(_tab('ハウス'));
      await tester.pumpAndSettle();

      final first = container.read(houseRulersProvider).first;
      final destination = find.text('→ ${first.rulerHouse}室').first;
      await tester.ensureVisible(destination);
      await tester.tap(destination);
      await tester.pumpAndSettle();

      final selected = container.read(selectedChartPointProvider);
      expect(selected?.chartType, ChartType.natal);
      // 押した行の支配星と同じ在室先を持つ天体が選ばれている。
      final chart = await container.read(natalChartProvider.future);
      final ruler = chart!.planetOf(
        EphemerisBody.values.firstWhere((b) => b.id == selected!.pointId),
      );
      expect(ruler?.house, first.rulerHouse);
      expect(container.read(analysisTabProvider), AnalysisTab.aspects);
    });
  });

  group('4. 区分（D-31）', () {
    testWidgets('各軸の合計は 12 で、非表示にしても変わらない', (tester) async {
      final container = await pump(tester);
      final before = container.read(signDistributionProvider)!;
      expect(before.points, hasLength(12));
      int sum<T>(List<T> values, int Function(T) count) =>
          values.fold(0, (total, value) => total + count(value));
      expect(sum(SignElement.values, before.countOfElement), 12);
      expect(sum(SignModality.values, before.countOfModality), 12);
      expect(sum(SignPolarity.values, before.countOfPolarity), 12);

      // 主要 10 天体を円から外す。
      container
          .read(pointDisplayFilterProvider.notifier)
          .state = PointDisplayFilter.defaults().withGroupEnabled(
        ChartPointGroup.majorPlanets,
        false,
      );
      await tester.pumpAndSettle();
      final after = container.read(signDistributionProvider)!;
      for (final element in SignElement.values) {
        expect(after.countOfElement(element), before.countOfElement(element));
      }
    });

    testWidgets('円で非表示の天体も区分表から選べ、表示設定は変えない', (tester) async {
      final container = await pump(tester);
      final hidden = PointDisplayFilter.defaults().withGroupEnabled(
        ChartPointGroup.majorPlanets,
        false,
      );
      container.read(pointDisplayFilterProvider.notifier).state = hidden;
      await tester.tap(_tab('区分'));
      await tester.pumpAndSettle();

      final sunLabel = labelOfBody(EphemerisBody.sun);
      final button = find.bySemanticsLabel(sunLabel).first;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(
        container.read(selectedChartPointProvider),
        isA<Object>().having(
          (ref) => ref.toString(),
          'ref',
          '${ChartType.natal.id}:${EphemerisBody.sun.id}',
        ),
      );
      expect(container.read(pointDisplayFilterProvider), same(hidden));
      expect(find.textContaining('円では非表示'), findsOneWidget);
    });
  });

  group('5. 回帰', () {
    testWidgets('タブ・選択・拡大の操作でネイタルを再計算しない', (tester) async {
      final container = await pump(tester);
      final before = await container.read(natalChartProvider.future);

      for (final label in <String>['アスペクト', 'ハウス', '区分', '天体']) {
        await tester.tap(_tab(label));
        await tester.pumpAndSettle();
      }
      container.read(selectedChartPointProvider.notifier).state = before!
          .planetOf(EphemerisBody.moon)!
          .refIn(ChartType.natal);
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
}
