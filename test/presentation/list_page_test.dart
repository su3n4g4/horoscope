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
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/ephemeris_providers.dart';
import 'package:horoscope/application/overlay_providers.dart';
import 'package:horoscope/application/progression_providers.dart';
import 'package:horoscope/application/transit_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';
import 'package:horoscope/presentation/chart/aspect_detail_sheet.dart';
import 'package:horoscope/presentation/list/house_detail_sheet.dart';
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

    testWidgets('3 つのタブが出る', (tester) async {
      await pumpListPage(tester, birthData: buildBirthData());

      expect(find.widgetWithText(Tab, '天体'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'ハウス'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'アスペクト'), findsOneWidget);
    });
  });

  group('天体タブ', () {
    testWidgets('セクションで区切って全件出す（D-15）', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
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
      await pumpListPage(tester, birthData: buildBirthData());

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

    testWidgets('タップすると在室天体が出る', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      final chart = await container.read(natalChartProvider.future);
      await openTab(tester, 'ハウス');

      // 在室している点がある最初のハウスを開く。
      final house = chart!.cusps
          .map((cusp) => cusp.house)
          .firstWhere((house) => chart.pointsInHouse(house).isNotEmpty);
      await tester.tap(find.text('第$houseハウス'));
      await tester.pumpAndSettle();

      expect(find.byType(HouseDetailSheet), findsOneWidget);
      expect(find.text('次のカスプまで'), findsOneWidget);
      expect(find.text('在室している感受点'), findsOneWidget);
    });
  });

  group('アスペクトタブ', () {
    testWidgets('全件を出して詳細へ行ける', (tester) async {
      final container = await pumpListPage(tester, birthData: buildBirthData());
      final chart = await container.read(natalChartProvider.future);
      await openTab(tester, 'アスペクト');

      // 円のフィルタも一覧シートのフィルタも掛けない。
      expect(
        find.textContaining('${chart!.aspects.length} 件（計算した全件）'),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pumpAndSettle();
      expect(find.byType(AspectDetailSheet), findsOneWidget);
    });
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
