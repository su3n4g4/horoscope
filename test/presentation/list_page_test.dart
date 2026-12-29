/// 一覧画面の検証。
///
/// **円では読めない数値がここで読めること**と、
/// 「円の表示フィルタで隠した点も一覧には出ること」を固定する。
///
/// 天体位置は [SyntheticEphemerisGateway] の任意値。実測値に依存させない。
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
import 'package:horoscope/domain/calculation/chart_analysis.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/model/rulership.dart';
import 'package:horoscope/domain/model/sign_classification.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';
import 'package:horoscope/presentation/chart/aspect_detail_sheet.dart';
import 'package:horoscope/presentation/chart/point_labels.dart';
import 'package:horoscope/presentation/l10n/astrology_labels.dart';
import 'package:horoscope/presentation/list/list_page.dart';
import 'package:horoscope/presentation/list/point_detail_sheet.dart';

import '../support/synthetic_ephemeris_gateway.dart';

/// 逆行する天体を 1 つ混ぜる。逆行表示の検証に要る（完了条件）。
SyntheticEphemerisGateway buildGateway() {
  final bodies = EphemerisBody.values;
  return SyntheticEphemerisGateway(
    longitudes: <EphemerisBody, double>{
      for (var index = 0; index < bodies.length; index++)
        bodies[index]: (index * 360.0 / bodies.length) % 360.0,
    },
    speeds: <EphemerisBody, double>{
      // 黄経速度が負なら逆行（天文学的事実）。
      EphemerisBody.mercury: -0.5,
    },
  );
}

BirthData buildBirthData() => BirthData(
  id: 'self',
  name: 'テスト',
  localWallClock: DateTime(1994, 2, 4, 20, 1),
  timeZoneId: 'Asia/Tokyo',
  placeName: 'Sendai',
  latitude: 38.25,
  longitude: 140.88333333333333,
);

final DateTime fixedNow = DateTime.utc(2026, 10, 18, 3);

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  Future<ProviderContainer> pumpListPage(
    WidgetTester tester, {
    BirthData? birthData,
  }) async {
    final container = ProviderContainer(
      overrides: <Override>[
        ephemerisGatewayProvider.overrideWithValue(buildGateway()),
        clockProvider.overrideWithValue(() => fixedNow),
      ],
    );
    addTearDown(container.dispose);

    if (birthData != null) {
      container.read(birthDataProvider.notifier).state = birthData;
    }

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ListPage()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  /// 一覧は遅延生成なので、下の方の行は送り出してから探す。
  Future<void> scrollTo(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      300,
      scrollable: find.byType(Scrollable).last,
    );
  }

  group('出生情報の有無', () {
    testWidgets('未設定なら入力を促す', (tester) async {
      await pumpListPage(tester);
      expect(find.textContaining('出生情報が未設定です'), findsOneWidget);
    });

    testWidgets('天体・アスペクト・ハウス・区分の順に 4 つのタブが出る', (tester) async {
      await pumpListPage(tester, birthData: buildBirthData());

      final lefts = <double>[
        for (final label in <String>['天体', 'アスペクト', 'ハウス', '区分'])
          tester.getTopLeft(find.widgetWithText(Tab, label)).dx,
      ];
      expect(lefts, orderedEquals(<double>[...lefts]..sort()));
    });
  });

  group('天体タブ', () {
    testWidgets('セクションで区切って全件出す（D-15）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();
      final chart = await container.read(natalChartProvider.future);

      // 見出しは 3 つ。タブは増やさない。
      expect(find.text('主要天体'), findsOneWidget);
      await scrollTo(tester, find.text('感受点'));
      expect(find.text('感受点'), findsOneWidget);

      // 円の既定では隠れている点も並ぶ。
      await scrollTo(tester, find.text('パート・オブ・フォーチュン'));
      expect(find.text('パート・オブ・フォーチュン'), findsOneWidget);
      await scrollTo(tester, find.text('小惑星'));
      expect(find.text('小惑星'), findsOneWidget);
      await scrollTo(tester, find.text('キロン'));
      expect(find.text('キロン'), findsOneWidget);
      expect(chart!.points.length, greaterThan(20));
    });

    testWidgets('円の表示フィルタを絞っても一覧は減らない', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();

      container.read(pointDisplayFilterProvider.notifier).state =
          const PointDisplayFilter(enabledGroups: <ChartPointGroup>{});
      await tester.pumpAndSettle();

      // 一覧は計算した全件を並べる場所。
      expect(find.text('太陽'), findsOneWidget);
      await scrollTo(tester, find.text('キロン'));
      expect(find.text('キロン'), findsOneWidget);
    });

    testWidgets('逆行を文字で明示する', (tester) async {
      // 記号だけだと見落とす（Phase 7 の完了条件）。
      await pumpListPage(tester, birthData: buildBirthData());

      expect(find.text('逆行'), findsWidgets);
    });

    testWidgets('タップすると度分秒と黄経が出る', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!;

      await tester.tap(find.text('太陽'));
      await tester.pumpAndSettle();

      expect(find.byType(PointDetailSheet), findsOneWidget);
      // 円には出てこない値。
      expect(find.text('黄経'), findsOneWidget);
      expect(find.text('${sun.longitude.toStringAsFixed(6)}°'), findsWidgets);
      expect(find.text('黄経速度'), findsOneWidget);
      expect(find.text('順行'), findsOneWidget);
    });

    testWidgets('詳細の関連アスペクトからアスペクト詳細へ行ける', (tester) async {
      await pumpListPage(tester, birthData: buildBirthData());

      await tester.tap(find.text('太陽'));
      await tester.pumpAndSettle();
      expect(find.text('関連アスペクト'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pumpAndSettle();

      expect(find.byType(AspectDetailSheet), findsOneWidget);
      expect(find.text('許容オーブ'), findsOneWidget);
    });

    testWidgets('方式を持つ点は方式も出す', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();

      await scrollTo(tester, find.text('パート・オブ・フォーチュン'));
      await tester.tap(find.text('パート・オブ・フォーチュン'));
      await tester.pumpAndSettle();

      // 流派が分かれる項目は方式と判定結果を出す。
      expect(find.text('式'), findsOneWidget);
      expect(find.text('昼夜の判定'), findsOneWidget);
    });
  });

  group('ハウスタブ', () {
    testWidgets('12 のカスプが並ぶ', (tester) async {
      await pumpListPage(tester, birthData: buildBirthData());
      await openTab(tester, 'ハウス');

      expect(find.text('第1ハウス'), findsOneWidget);
      expect(find.textContaining('ハウス方式'), findsOneWidget);
      await scrollTo(tester, find.text('第12ハウス'));
      expect(find.text('第12ハウス'), findsOneWidget);
    });

    testWidgets('見出しに支配星名 → 在室先と在室数を出す（L-05）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();
      await openTab(tester, 'ハウス');

      final first = container.read(houseRulersProvider).first;
      expect(
        find.text('支配星 ${labelOfBody(first.ruler)} → ${first.rulerHouse}室'),
        findsOneWidget,
      );
      expect(find.text('在室 ${first.occupants.length}'), findsWidgets);
      // 空室も省かず 12 室。
      expect(container.read(houseRulersProvider), hasLength(12));
    });

    testWidgets('開くと精密値と在室天体、別の室を開くと前の室は閉じる（L-06）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();
      final chart = await container.read(natalChartProvider.future);
      await openTab(tester, 'ハウス');

      // 在室している点がある最初のハウスを開く。
      final house = chart!.cusps
          .map((cusp) => cusp.house)
          .firstWhere((house) => chart.pointsInHouse(house).isNotEmpty);
      final header = find.byKey(ValueKey<String>('list-house-$house'));
      await scrollTo(tester, header);
      await tester.tap(header);
      await tester.pumpAndSettle();

      expect(container.read(listExpandedHouseProvider), house);
      expect(find.text('次のカスプまで'), findsOneWidget);
      final count = chart.pointsInHouse(house).length;
      expect(find.text('在室天体（$count）'), findsOneWidget);

      // 在室天体の行から個別の詳細を開き、閉じると同じ室が開いたまま。
      final occupant = chart.pointsInHouse(house).first;
      final row = find.byKey(
        ValueKey<String>('list-house-occupant-${occupant.id}'),
      );
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(PointDetailSheet), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(PointDetailSheet), findsNothing);
      expect(container.read(listExpandedHouseProvider), house);

      // 別の室を開くと前の室は閉じる。
      final other = house % 12 + 1;
      final otherHeader = find.byKey(ValueKey<String>('list-house-$other'));
      await scrollTo(tester, otherHeader);
      await tester.tap(otherHeader);
      await tester.pumpAndSettle();
      expect(container.read(listExpandedHouseProvider), other);
      expect(find.text('在室天体（$count）'), findsNothing);
    });

    testWidgets('支配方式はチャートと同じ状態を切り替える', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      await openTab(tester, 'ハウス');
      expect(
        container.read(rulershipSchemeProvider),
        RulershipScheme.traditional,
      );
      await tester.tap(find.text('現代式'));
      await tester.pumpAndSettle();
      expect(container.read(rulershipSchemeProvider), RulershipScheme.modern);
    });

    testWidgets('トランジットの天体もネイタルの室に並べる（D-22）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      final transit = await container.read(transitChartProvider.future);
      await tester.pumpAndSettle();
      await openTab(tester, 'ハウス');

      expect(find.textContaining('ネイタルのハウスで読んでいます'), findsOneWidget);
      final house = <int>[
        for (var h = 1; h <= 12; h++) h,
      ].firstWhere((h) => transit!.pointsInHouse(h).isNotEmpty);
      final header = find.byKey(ValueKey<String>('list-house-$house'));
      await scrollTo(tester, header);
      await tester.tap(header);
      await tester.pumpAndSettle();

      // カスプと支配星はネイタル、在室天体はチャートごとに分ける。
      expect(find.text('次のカスプまで'), findsOneWidget);
      final natal = await container.read(natalChartProvider.future);
      expect(
        find.text('ネイタルの在室天体（${natal!.pointsInHouse(house).length}）'),
        findsOneWidget,
      );
      final outer = transit!.pointsInHouse(house);
      expect(find.text('トランジットの在室天体（${outer.length}）'), findsOneWidget);

      // トランジットの行はトランジットの位置で詳細を開く。
      final row = find.byKey(
        ValueKey<String>('list-house-occupant-transit-${outer.first.id}'),
      );
      // 開いた室の下のほうにあるので、画面内へ来るまで一覧を送る。
      final list = find.byKey(
        const PageStorageKey<String>('list-houses-transit'),
      );
      for (var i = 0; i < 10 && tester.getCenter(row).dy > 450; i++) {
        await tester.drag(list, const Offset(0, -150));
        await tester.pumpAndSettle();
      }
      await tester.tap(row);
      await tester.pumpAndSettle();
      final sheet = tester.widget<PointDetailSheet>(
        find.byType(PointDetailSheet),
      );
      expect(sheet.chart.chartType, ChartType.transit);
    });
  });

  group('アスペクトタブ', () {
    testWidgets('感受点どうしは初期は隠し、切り替えると全件を出す。詳細へ行ける', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();
      final chart = await container.read(natalChartProvider.future);
      await openTab(tester, 'アスペクト');
      final circle = container.read(aspectFilterProvider);
      final scope = container.read(aiExportScopeProvider);

      // 初期は感受点どうしのペアを隠す（件数が多く、主要天体のペアが埋もれる）。
      final withoutSensitive = chart!.aspects
          .where((a) => !isSensitivePointPair(a))
          .length;
      expect(withoutSensitive, lessThan(chart.aspects.length));
      expect(
        find.text('$withoutSensitive 件を表示（計算した全件は ${chart.aspects.length} 件）'),
        findsOneWidget,
      );

      // 切り替えると計算した全件。円のフィルタ・出力範囲には触れない。
      await tester.tap(find.text('感受点どうしも出す'));
      await tester.pumpAndSettle();
      expect(container.read(listIncludeSensitivePairsProvider), isTrue);
      expect(
        find.textContaining('${chart.aspects.length} 件（計算した全件）'),
        findsOneWidget,
      );
      expect(container.read(aspectFilterProvider), same(circle));
      expect(container.read(aiExportScopeProvider), scope);

      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pumpAndSettle();
      expect(find.byType(AspectDetailSheet), findsOneWidget);
    });

    testWidgets('カテゴリの絞り込みは一覧だけで、円と出力には反映しない', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();
      final chart = await container.read(natalChartProvider.future);
      await openTab(tester, 'アスペクト');
      final circle = container.read(aspectFilterProvider);
      final scope = container.read(aiExportScopeProvider);

      await tester.tap(find.text(labelOfAspectCategory(AspectCategory.major)));
      await tester.pumpAndSettle();

      expect(
        container.read(listAspectCategoriesProvider),
        isNot(contains(AspectCategory.major)),
      );
      final shown = chart!.aspects
          .where(
            (a) =>
                a.category != AspectCategory.major && !isSensitivePointPair(a),
          )
          .length;
      expect(
        find.text('$shown 件を表示（計算した全件は ${chart.aspects.length} 件）'),
        findsOneWidget,
      );
      expect(container.read(aspectFilterProvider), same(circle));
      expect(container.read(aiExportScopeProvider), scope);
    });

    testWidgets('マトリクスは全点を並べ、円の表示フィルタを掛けない（L-04）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();
      final chart = await container.read(natalChartProvider.future);
      container
          .read(pointDisplayFilterProvider.notifier)
          .state = PointDisplayFilter.defaults().withGroupEnabled(
        ChartPointGroup.nodes,
        false,
      );
      await openTab(tester, 'アスペクト');
      await tester.tap(find.text('マトリクス'));
      await tester.pumpAndSettle();

      // 円で隠した点も対角線に並ぶ。
      final visibleIds = container
          .read(visiblePointsProvider)
          .map((p) => p.id)
          .toSet();
      final hiddenOnWheel = chart!.points
          .where((p) => !visibleIds.contains(p.id))
          .toList();
      expect(hiddenOnWheel, isNotEmpty);
      for (final point in hiddenOnWheel) {
        expect(
          find.byKey(ValueKey<String>('matrix-diagonal-${point.id}')),
          findsOneWidget,
          reason: point.id,
        );
      }
      // 同一ペアは 1 マス。
      final pairs = <String>{
        for (final aspect in chart.aspects)
          // 感受点どうしは初期は出さない。
          if (!isSensitivePointPair(aspect))
            (<String>[
              aspect.from.pointId,
              aspect.to.pointId,
            ]..sort()).join('|'),
      };
      final cells = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('matrix-pair-'),
      );
      expect(cells.evaluate().length, pairs.length);

      // 対角線は天体の詳細、交点はアスペクト詳細。選択は変えない。
      // （先頭の行は開いた直後に見えている。入れ子のスクロールで位置を動かさない）
      await tester.tap(
        find.byKey(ValueKey<String>('matrix-diagonal-${EphemerisBody.sun.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PointDetailSheet), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(PointDetailSheet), findsNothing);

      await tester.tap(cells.first);
      await tester.pumpAndSettle();
      expect(find.byType(AspectDetailSheet), findsOneWidget);
      expect(container.read(selectedChartPointProvider), isNull);
    });

    testWidgets('トランジットではネイタル × トランジットの表になる', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      // 計算した全件を見る（既定は表示設定に合わせる）。
      container.read(listFollowDisplayProvider.notifier).state = false;
      await tester.pumpAndSettle();
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      final transit = await container.read(transitChartProvider.future);
      await tester.pumpAndSettle();
      await openTab(tester, 'アスペクト');
      await tester.tap(find.text('マトリクス'));
      await tester.pumpAndSettle();

      final natal = await container.read(natalChartProvider.future);
      final sun = EphemerisBody.sun.id;
      expect(find.byKey(ValueKey<String>('matrix-row-$sun')), findsOneWidget);
      expect(
        find.byKey(ValueKey<String>('matrix-column-$sun')),
        findsOneWidget,
      );
      // マスはチャートの間のアスペクトのペアごと（向きつきなので同じ名前の
      // 点どうしも別のペア）。
      final pairs = <String>{
        for (final aspect in transit!.crossChartAspects)
          if (!isSensitivePointPair(aspect))
            '${aspect.from.pointId}|${aspect.to.pointId}',
      };
      final cells = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('matrix-pair-'),
      );
      expect(cells.evaluate().length, pairs.length);
      expect(natal!.points, isNotEmpty);

      // 列の見出しはトランジットの点の詳細を開く。
      await tester.tap(find.byKey(ValueKey<String>('matrix-column-$sun')));
      await tester.pumpAndSettle();
      final sheet = tester.widget<PointDetailSheet>(
        find.byType(PointDetailSheet),
      );
      expect(sheet.chart.chartType, ChartType.transit);
    });
  });

  group('区分タブ（D-31）', () {
    testWidgets('各軸の合計は 12 で、円で非表示にしても変わらない', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      await openTab(tester, '区分');
      final before = container.read(signDistributionProvider)!;
      expect(before.points, hasLength(12));
      int sum<T>(List<T> values, int Function(T) count) =>
          values.fold(0, (total, value) => total + count(value));
      expect(sum(SignElement.values, before.countOfElement), 12);
      expect(sum(SignModality.values, before.countOfModality), 12);
      expect(sum(SignPolarity.values, before.countOfPolarity), 12);
      expect(find.text('四区分 × 三区分'), findsOneWidget);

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

    testWidgets('円で非表示の天体も開け、表示設定と選択は変えない', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      final hidden = PointDisplayFilter.defaults().withGroupEnabled(
        ChartPointGroup.majorPlanets,
        false,
      );
      container.read(pointDisplayFilterProvider.notifier).state = hidden;
      await openTab(tester, '区分');

      final button = find
          .bySemanticsLabel(labelOfBody(EphemerisBody.sun))
          .first;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.byType(PointDetailSheet), findsOneWidget);
      expect(container.read(pointDisplayFilterProvider), same(hidden));
      expect(container.read(selectedChartPointProvider), isNull);
    });

    testWidgets('陰陽の天体は 1 行に横並びにする（1 天体 1 行にしない）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      await openTab(tester, '区分');
      final distribution = container.read(signDistributionProvider)!;
      final polarity = SignPolarity.values.firstWhere(
        (p) => distribution.pointsWithPolarity(p).length >= 2,
      );
      final points = distribution.pointsWithPolarity(polarity);
      final first = find.bySemanticsLabel(labelOfChartPoint(points[0])).last;
      final second = find.bySemanticsLabel(labelOfChartPoint(points[1])).last;
      await tester.ensureVisible(second);
      await tester.pumpAndSettle();
      expect(tester.getCenter(first).dy, tester.getCenter(second).dy);
      expect(tester.getSize(first).width, lessThan(100));
    });

    testWidgets('トランジットではトランジットの天体で集計する', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      final transit = await container.read(transitChartProvider.future);
      await tester.pumpAndSettle();
      await openTab(tester, '区分');

      expect(find.text('四区分 × 三区分'), findsOneWidget);
      // 同じ太陽でもネイタルではなくトランジットの点の詳細を開く。
      final distribution = SignDistribution.of(transit!);
      final sun = distribution.points.firstWhere(
        (p) => p.id == EphemerisBody.sun.id,
      );
      final glyph = find.bySemanticsLabel(labelOfChartPoint(sun)).first;
      await tester.ensureVisible(glyph);
      await tester.tap(glyph);
      await tester.pumpAndSettle();
      final sheet = tester.widget<PointDetailSheet>(
        find.byType(PointDetailSheet),
      );
      expect(sheet.chart.chartType, ChartType.transit);
      expect(sheet.point.longitude, sun.longitude);
    });
  });

  group('表示設定に合わせる（既定）', () {
    testWidgets('天体は表示設定の点だけ。全件に切り替えられる', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      final chart = await container.read(natalChartProvider.future);
      container
          .read(pointDisplayFilterProvider.notifier)
          .state = PointDisplayFilter.defaults().withGroupEnabled(
        ChartPointGroup.nodes,
        false,
      );
      await tester.pumpAndSettle();

      expect(container.read(listFollowDisplayProvider), isTrue);
      final shown = container.read(visiblePointsProvider).length;
      expect(shown, lessThan(chart!.points.length));
      expect(
        find.text('表示設定の $shown 件（計算した全件は ${chart.points.length} 件）'),
        findsOneWidget,
      );

      await tester.tap(find.text('全件').first);
      await tester.pumpAndSettle();
      expect(container.read(listFollowDisplayProvider), isFalse);
      expect(
        find.textContaining('全計算点 ${chart.points.length} 件'),
        findsOneWidget,
      );
    });

    testWidgets('アスペクトとマトリクスは円と同じ条件で絞る', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      final chart = await container.read(natalChartProvider.future);
      await openTab(tester, 'アスペクト');

      // 一覧だけの絞り込みは出さない（表示設定で変える）。
      expect(find.text('感受点どうしも出す'), findsNothing);
      final visible = container.read(visibleAspectsProvider);
      expect(
        find.text(
          '表示設定の ${visible.length} 件（計算した全件は ${chart!.aspects.length} 件）',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('マトリクス'));
      await tester.pumpAndSettle();
      final visibleIds = container
          .read(visiblePointsProvider)
          .map((p) => p.id)
          .toSet();
      for (final point in chart.points) {
        expect(
          find.byKey(ValueKey<String>('matrix-diagonal-${point.id}')),
          visibleIds.contains(point.id) ? findsOneWidget : findsNothing,
          reason: point.id,
        );
      }
      final pairs = <String>{
        for (final aspect in visible)
          (<String>[aspect.from.pointId, aspect.to.pointId]..sort()).join('|'),
      };
      final cells = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('matrix-pair-'),
      );
      expect(cells.evaluate().length, pairs.length);
    });

    testWidgets('ハウスの在室天体も表示設定の点だけ', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      final chart = await container.read(natalChartProvider.future);
      await openTab(tester, 'ハウス');

      // 円で隠している点が在室する室を開く。
      final visibleIds = container
          .read(visiblePointsProvider)
          .map((p) => p.id)
          .toSet();
      final house = <int>[for (var h = 1; h <= 12; h++) h].firstWhere(
        (h) => chart!.pointsInHouse(h).any((p) => !visibleIds.contains(p.id)),
      );
      final shown = chart!
          .pointsInHouse(house)
          .where((p) => visibleIds.contains(p.id))
          .toList();
      final header = find.byKey(ValueKey<String>('list-house-$house'));
      await scrollTo(tester, header);
      expect(
        find.descendant(of: header, matching: find.text('在室 ${shown.length}')),
        findsOneWidget,
      );
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('在室天体（${shown.length}）'), findsOneWidget);
      for (final point in chart.pointsInHouse(house)) {
        expect(
          find.byKey(ValueKey<String>('list-house-occupant-${point.id}')),
          visibleIds.contains(point.id) ? findsOneWidget : findsNothing,
          reason: point.id,
        );
      }
    });

    testWidgets('トランジットのマトリクスも円の線と同じ組', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      await container.read(transitChartProvider.future);
      await tester.pumpAndSettle();
      await openTab(tester, 'アスペクト');
      await tester.tap(find.text('マトリクス'));
      await tester.pumpAndSettle();

      final pairs = <String>{
        for (final aspect in container.read(visibleCrossChartAspectsProvider))
          '${aspect.from.pointId}|${aspect.to.pointId}',
      };
      final cells = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('matrix-pair-'),
      );
      expect(cells.evaluate().length, pairs.length);
    });
  });

  group('360dp 幅', () {
    for (final scale in <double>[1.0, 2.0]) {
      testWidgets('文字 $scale 倍で 4 タブ・室の展開・マトリクスがはみ出さない', (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final container = await pumpListPage(
          tester,
          birthData: buildBirthData(),
        );

        await openTab(tester, 'アスペクト');
        container.read(listAspectMatrixProvider.notifier).state = true;
        await tester.pumpAndSettle();
        await openTab(tester, 'ハウス');
        container.read(listExpandedHouseProvider.notifier).state = 1;
        await tester.pumpAndSettle();
        await openTab(tester, '区分');
        await openTab(tester, '天体');
        // はみ出しがあれば例外として拾われる。
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('チャート種別', () {
    testWidgets('種別を切り替えるとその一覧になる', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      await container.read(transitChartProvider.future);
      await tester.pumpAndSettle();

      expect(container.read(selectedChartTypeProvider), ChartType.transit);
      expect(
        container.read(selectedChartProvider).valueOrNull?.chartType,
        ChartType.transit,
      );
    });

    testWidgets('トランジットのハウスはネイタルのカスプで並ぶ（D-22）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      await container.read(transitChartProvider.future);
      await tester.pumpAndSettle();
      await openTab(tester, 'ハウス');

      final natal = await container.read(natalChartProvider.future);
      expect(container.read(houseReferenceChartProvider), natal);
      // 番号の基準と並べるカスプが食い違わないことを画面にも書く。
      expect(find.textContaining('ネイタルのハウスで読んでいます'), findsOneWidget);
    });

    testWidgets('プログレスは主要 10 天体だけ並ぶ（D-14）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());

      await tester.tap(find.text('プログレス'));
      await tester.pumpAndSettle();
      await container.read(progressedChartProvider.future);
      await tester.pumpAndSettle();

      expect(find.text('主要天体'), findsOneWidget);
      // 感受点・小惑星は進行させないので見出しも出ない。
      expect(find.text('感受点'), findsNothing);
      expect(find.text('小惑星'), findsNothing);
    });
  });
}
