/// チャート画面の UI 状態の検証。
///
/// **画面の見た目ではなく状態の出入りを見る。** 配色や密度は実機で判断する。
/// ここで固定するのは「どの状態のときに何が出るか」と
/// 「操作しても計算データが減らないか」。
///
/// 天体位置は [SyntheticEphemerisGateway] の任意値を使う。実測値に依存
/// させないため（日付を変えても壊れない）。**占星術的な正しさはここでは見ない。**
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/analysis_panel_providers.dart';
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/export_providers.dart';
import 'package:horoscope/application/storage_providers.dart';
import 'package:horoscope/application/ephemeris_providers.dart';
import 'package:horoscope/application/overlay_providers.dart';
import 'package:horoscope/application/progression_providers.dart';
import 'package:horoscope/application/transit_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/calculation/house_calculator.dart';
import 'package:horoscope/domain/ephemeris/ephemeris_body.dart';
import 'package:horoscope/domain/model/aspect_category.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/model/chart_type.dart';
import 'package:horoscope/domain/settings/aspect_filter.dart';
import 'package:horoscope/domain/storage/ai_export_repository.dart';
import 'package:horoscope/domain/storage/public_export_saver.dart';
import 'package:horoscope/domain/settings/date_step.dart';
import 'package:horoscope/domain/export/ai_export_scope.dart';
import 'package:horoscope/domain/settings/point_display_filter.dart';
import 'package:horoscope/presentation/chart/ai_export_scope_sheet.dart';
import 'package:horoscope/presentation/chart/aspect_list_sheet.dart';
import 'package:horoscope/presentation/chart/point_labels.dart';
import 'package:horoscope/presentation/l10n/astrology_labels.dart';
import 'package:horoscope/presentation/chart/chart_page.dart';
import 'package:horoscope/presentation/chart/point_summary_sheet.dart';
import 'package:horoscope/presentation/chart/selection_bar.dart';

import '../support/synthetic_ephemeris_gateway.dart';

/// 全天体に別々の黄経を割り当てたゲートウェイ。
///
/// 値そのものに意味は無い。重ならないように散らしてあるだけ。
SyntheticEphemerisGateway buildGateway() {
  final bodies = EphemerisBody.values;
  return SyntheticEphemerisGateway(
    longitudes: <EphemerisBody, double>{
      for (var index = 0; index < bodies.length; index++)
        bodies[index]: (index * 360.0 / bodies.length) % 360.0,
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

/// DST の切替にかかる出生時刻。
///
/// 米国東部の 2026-03-08 02:30 は存在しない（02:00 → 03:00）。
/// tzdata に基づく事実で、占星術上の判断ではない。
BirthData buildAmbiguousBirthData() => BirthData(
  id: 'self',
  name: 'テスト',
  localWallClock: DateTime(2026, 3, 8, 2, 30),
  timeZoneId: 'America/New_York',
  placeName: 'New York',
  latitude: 40.7,
  longitude: -74.0,
);

/// テスト中の「現在日時」。日付が変わっても結果が動かないように固定する。
///
/// 2026-10-14T00:30Z は JST では同日 09:30。
final DateTime fixedNow = DateTime.utc(2026, 10, 14, 0, 30);

/// ダウンロードへの保存の偽物。
///
/// [supported] を false にすると「この端末では保存できない」を再現する。
class RecordingPublicExportSaver implements PublicExportSaver {
  RecordingPublicExportSaver({this.supported = true});

  final bool supported;
  final List<(String, AiExportFormat)> saved = <(String, AiExportFormat)>[];

  @override
  Future<SavedPublicExport?> save({
    required String contents,
    required AiExportFormat format,
    required DateTime at,
  }) async {
    if (!supported) return null;
    saved.add((contents, format));
    return SavedPublicExport(
      fileName: 'horoscope-ダウンロード.${format.extension}',
      location: 'content://media/external/downloads/1',
      sizeInBytes: contents.length,
    );
  }
}

/// 保存の配線だけを見るための偽リポジトリ。
///
/// **実ファイルは書かない。** ウィジェットテストの擬似時間では
/// `dart:io` の完了が進まないため、ここで IO を走らせると検証できない。
/// 実ファイルの挙動は `test/infrastructure/file_ai_export_repository_test.dart`。
class RecordingAiExportRepository implements AiExportRepository {
  final List<(String, AiExportFormat)> saved = <(String, AiExportFormat)>[];
  final Map<String, String> _contents = <String, String>{};

  @override
  Future<SavedAiExport> save({
    required String contents,
    required AiExportFormat format,
    required DateTime at,
  }) async {
    saved.add((contents, format));
    final fileName = 'horoscope-${saved.length}.${format.extension}';
    _contents[fileName] = contents;
    return SavedAiExport(
      path: 'memory/$fileName',
      fileName: fileName,
      format: format,
      savedAt: at.toUtc(),
      sizeInBytes: contents.length,
    );
  }

  @override
  Future<List<SavedAiExport>> list() async => <SavedAiExport>[
    for (var index = saved.length; index >= 1; index--)
      SavedAiExport(
        path: 'memory/horoscope-$index.${saved[index - 1].$2.extension}',
        fileName: 'horoscope-$index.${saved[index - 1].$2.extension}',
        format: saved[index - 1].$2,
        savedAt: DateTime.utc(2026, 10, 23),
        sizeInBytes: saved[index - 1].$1.length,
      ),
  ];

  @override
  Future<String> read(SavedAiExport export) async =>
      _contents[export.fileName] ?? (throw StateError('無い'));

  @override
  Future<void> delete(SavedAiExport export) async {
    _contents.remove(export.fileName);
  }
}

/// 操作列の「アスペクト」ボタン（一覧の Bottom Sheet を開く）。
///
/// ネイタル表示では分析パネルにも同じ名前のタブがあるので、ボタンに限定する。
Finder aspectListButton() => find.ancestor(
  of: find.text('アスペクト'),
  matching: find.byWidgetPredicate((widget) => widget is TextButton),
);

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  /// チャート画面を 1 枚立てる。[birthData] が null なら未設定の状態。
  ///
  /// 時計は固定する。「現在へ戻る」の検証には現在日時が動かないことが要る。
  Future<ProviderContainer> pumpChartPage(
    WidgetTester tester, {
    BirthData? birthData,
    AiExportRepository? exportRepository,
    PublicExportSaver? publicSaver,
  }) async {
    final container = ProviderContainer(
      overrides: <Override>[
        ephemerisGatewayProvider.overrideWithValue(buildGateway()),
        clockProvider.overrideWithValue(() => fixedNow),
        // 保存のテストでは IO を走らせない（擬似時間では完了しない）。
        if (exportRepository != null)
          aiExportRepositoryProvider.overrideWith(
            (ref) async => exportRepository,
          ),
        if (publicSaver != null)
          publicExportSaverProvider.overrideWithValue(publicSaver),
      ],
    );
    addTearDown(container.dispose);

    if (birthData != null) {
      container.read(birthDataProvider.notifier).state = birthData;
    }

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ChartPage()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  group('出生情報の有無', () {
    testWidgets('未設定なら入力を促す', (tester) async {
      await pumpChartPage(tester);
      expect(find.textContaining('出生情報が未設定です'), findsOneWidget);
    });

    testWidgets('設定済みなら円が描かれる', (tester) async {
      await pumpChartPage(tester, birthData: buildBirthData());
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.textContaining('出生情報が未設定です'), findsNothing);
    });
  });

  group('DST 曖昧時刻の警告', () {
    testWidgets('切替にかかる時刻では警告が出る', (tester) async {
      await pumpChartPage(tester, birthData: buildAmbiguousBirthData());
      expect(find.textContaining('UTC が一意に定まりません'), findsOneWidget);
    });

    testWidgets('通常の時刻では出ない', (tester) async {
      await pumpChartPage(tester, birthData: buildBirthData());
      expect(find.textContaining('UTC が一意に定まりません'), findsNothing);
    });

    testWidgets('出生情報が未設定なら出ない', (tester) async {
      await pumpChartPage(tester);
      expect(find.textContaining('UTC が一意に定まりません'), findsNothing);
    });
  });

  group('チャート種別の切替', () {
    testWidgets('トランジットを選ぶと二重円になる', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      expect(container.read(selectedChartTypeProvider), ChartType.transit);
      // 対象日時を基準地点のローカル時刻で出す（端末 TZ ではない）。
      expect(find.textContaining('JST'), findsOneWidget);

      final transit = await container.read(transitChartProvider.future);
      expect(transit, isNotNull);
      expect(transit!.chartType, ChartType.transit);
      expect(container.read(visibleOverlayPointsProvider), isNotEmpty);
      expect(find.textContaining('実装します'), findsNothing);
    });

    testWidgets('プログレスを選ぶと二重円になる', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('プログレス'));
      await tester.pumpAndSettle();

      final progressed = await container.read(progressedChartProvider.future);
      expect(progressed, isNotNull);
      // 外側の環に progressed の天体が載る。
      expect(container.read(visibleOverlayPointsProvider), isNotEmpty);
      expect(container.read(overlayChartTypeProvider), ChartType.progressed);
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('プログレスでは進行日時を出す', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('プログレス'));
      await tester.pumpAndSettle();
      await container.read(progressedChartProvider.future);
      await tester.pumpAndSettle();

      // **対象日時とは別物なので必ず出す。**
      expect(find.textContaining('進行日時'), findsOneWidget);
      // 使った年長の方式も書く（D-13）。
      expect(find.textContaining('恒星年'), findsOneWidget);
    });

    testWidgets('プログレスの移動単位は 1 年から始まる', (tester) async {
      // 1 日単位では進行が約 4 分しか動かず、操作が効かないように見える。
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('プログレス'));
      await tester.pumpAndSettle();

      expect(
        container.read(dateStepProvider(ChartType.progressed)),
        DateStep.year,
      );
      expect(container.read(dateStepProvider(ChartType.transit)), DateStep.day);
      expect(find.byTooltip('1年次へ'), findsOneWidget);
    });

    testWidgets('プログレスの天体を選ぶとネイタルのハウスで書く（D-24）', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('プログレス'));
      await tester.pumpAndSettle();

      final natal = await container.read(natalChartProvider.future);
      final progressed = await container.read(progressedChartProvider.future);
      final sun = progressed!.planetOf(EphemerisBody.sun)!;
      container.read(selectedChartPointProvider.notifier).state = sun.refIn(
        ChartType.progressed,
      );
      await tester.pumpAndSettle();

      final house = const HouseCalculator().houseOf(
        sun.longitude,
        natal!.cusps,
      );
      expect(find.textContaining('ネイタルの第$houseハウス'), findsOneWidget);
      // 相手はネイタル側。
      expect(find.textContaining('ネイタルとのアスペクト'), findsOneWidget);
    });

    testWidgets('トランジットへ切り替えてもネイタルは計算し直さない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final before = await container.read(natalChartProvider.future);

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      expect(await container.read(natalChartProvider.future), same(before));
    });

    testWidgets('二重円ではクロスチャートアスペクトを線にする', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      // 円に引く線はクロスチャートぶん。ネイタルどうしの線は出さない。
      expect(container.read(visibleCrossChartAspectsProvider), isNotEmpty);
      expect(
        container
            .read(visibleCrossChartAspectsProvider)
            .every(
              (aspect) =>
                  aspect.from.chartType == ChartType.natal &&
                  aspect.to.chartType == ChartType.transit,
            ),
        isTrue,
      );
    });

    testWidgets('対象日時を基準地点のローカル時刻で出す', (tester) async {
      await pumpChartPage(tester, birthData: buildBirthData());

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      // 00:30Z は Asia/Tokyo では同日 09:30。端末 TZ では換算しない。
      expect(find.text('2026年10月14日 09:30 JST'), findsOneWidget);
    });

    testWidgets('トランジットの天体を選ぶと外側のチャートの要約が出る', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      final transit = await container.read(transitChartProvider.future);
      final sun = transit!.planetOf(EphemerisBody.sun)!;
      container.read(selectedChartPointProvider.notifier).state = sun.refIn(
        ChartType.transit,
      );
      await tester.pumpAndSettle();

      // 相手はネイタル側なので、見出しもそう書く。
      // 「関連アスペクト」（ネイタル内）はトランジットの点には出さない。
      expect(find.textContaining('ネイタルとのアスペクト'), findsOneWidget);
      expect(find.text('関連アスペクト'), findsNothing);
      expect(find.text('関連アスペクトなし'), findsNothing);
    });

    testWidgets('トランジットの天体の要約はネイタルのハウスで書く（D-22）', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      final natal = await container.read(natalChartProvider.future);
      final transit = await container.read(transitChartProvider.future);
      final sun = transit!.planetOf(EphemerisBody.sun)!;
      container.read(selectedChartPointProvider.notifier).state = sun.refIn(
        ChartType.transit,
      );
      await tester.pumpAndSettle();

      // 円に描いてあるハウスはネイタルのものなので、番号もそれに揃える。
      // どちらのハウスかを書かないと、トランジット自身のハウスと読み違える。
      final house = const HouseCalculator().houseOf(
        sun.longitude,
        natal!.cusps,
      );
      expect(sun.house, house);
      expect(find.textContaining('ネイタルの第$houseハウス'), findsOneWidget);
    });

    testWidgets('ネイタルの天体の要約にはチャート名を付けない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final natal = await container.read(natalChartProvider.future);
      final sun = natal!.planetOf(EphemerisBody.sun)!;
      container.read(selectedChartPointProvider.notifier).state = sun.refIn(
        ChartType.natal,
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('第${sun.house}ハウス'), findsOneWidget);
      expect(find.textContaining('ネイタルの第'), findsNothing);
    });
  });

  group('種別をまたぐ選択状態', () {
    testWidgets('種別を切り替えると選択が解除される', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();
      expect(find.byTooltip('選択を解除'), findsOneWidget);

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      // 参照は種別ごとなので持ち越せない。
      expect(container.read(selectedChartPointProvider), isNull);
      // 計算結果は捨てない。
      expect(
        (await container.read(natalChartProvider.future))!.points,
        isNotEmpty,
      );
    });

    testWidgets('種別の食い違う選択では要約を出さない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final chart = await container.read(natalChartProvider.future);

      // ネイタル表示のままトランジットの参照を差し込む（異常系）。
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.transit);
      await tester.pumpAndSettle();

      // ネイタルの度数をトランジットの選択として出さない。
      expect(find.byTooltip('選択を解除'), findsNothing);
    });

    testWidgets('同一チャートの関連アスペクトにクロスチャートを混ぜない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      expect(container.read(visibleCrossChartAspectsProvider), isNotEmpty);

      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();

      // 見出しを分けて出すので、同一チャートぶんには混ざらない。
      expect(
        container
            .read(selectedPointAspectsProvider)
            .every((aspect) => !aspect.isCrossChart),
        isTrue,
      );
      expect(
        container
            .read(selectedPointCrossChartAspectsProvider)
            .every((aspect) => aspect.isCrossChart),
        isTrue,
      );
    });
  });

  group('アスペクト一覧のトランジット', () {
    testWidgets('ネイタル表示では出さない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(aspectListButton());
      await tester.pumpAndSettle();

      // トランジットはトランジット表示で見るもの。切替も出さない。
      expect(container.read(listedCrossChartAspectsProvider), isEmpty);
      expect(find.textContaining('トランジットとのアスペクト'), findsNothing);
    });

    testWidgets('トランジット表示では既定で並ぶ', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      await tester.tap(aspectListButton());
      await tester.pumpAndSettle();

      // 既定で含める。
      expect(container.read(aspectListIncludeOverlayProvider), isTrue);
      expect(container.read(listedCrossChartAspectsProvider), isNotEmpty);
      expect(find.textContaining('トランジットとのアスペクト'), findsWidgets);

      // 件数はネイタルぶんとトランジットぶんの合計。
      final listed =
          container.read(listedAspectsProvider).length +
          container.read(listedCrossChartAspectsProvider).length;
      final total =
          (await container.read(natalChartProvider.future))!.aspects.length +
          container.read(crossChartAspectsProvider).length;
      expect(find.text('$listed / $total 件'), findsOneWidget);
    });

    testWidgets('切るとネイタルぶんだけになる', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      await tester.tap(aspectListButton());
      await tester.pumpAndSettle();
      final withTransit = container.read(listedCrossChartAspectsProvider);
      expect(withTransit, isNotEmpty);

      await tester.tap(find.text('トランジットとのアスペクト').last);
      await tester.pumpAndSettle();

      expect(container.read(aspectListIncludeOverlayProvider), isFalse);
      expect(container.read(listedCrossChartAspectsProvider), isEmpty);
      // ネイタルぶんは減らない。
      expect(container.read(listedAspectsProvider), isNotEmpty);
    });

    testWidgets('一覧のカテゴリ絞り込みはトランジットぶんにも効く', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      await tester.tap(aspectListButton());
      await tester.pumpAndSettle();

      container
          .read(aspectListFilterProvider.notifier)
          .state = AspectFilter.defaults().withCategories(<AspectCategory>[
        AspectCategory.major,
      ]);
      await tester.pumpAndSettle();

      expect(
        container
            .read(listedCrossChartAspectsProvider)
            .every((aspect) => aspect.category == AspectCategory.major),
        isTrue,
      );
    });

    testWidgets('トランジットぶんもカテゴリ順・オーブ順に並ぶ（D-19）', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      await tester.tap(aspectListButton());
      await tester.pumpAndSettle();

      final listed = container.read(listedCrossChartAspectsProvider);
      final priorities = listed
          .map((aspect) => aspect.category.priority)
          .toList();
      expect(priorities, orderedEquals(<int>[...priorities]..sort()));
    });
  });

  group('トランジットとのアスペクト', () {
    testWidgets('トランジット表示でネイタルの天体を選ぶと出る', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final chart = await container.read(natalChartProvider.future);

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();

      expect(
        container.read(selectedPointCrossChartAspectsProvider),
        isNotEmpty,
      );
      // どの日時のトランジットかを見出しに出す。
      expect(find.textContaining('トランジットとのアスペクト'), findsOneWidget);
      expect(find.textContaining('2026年10月14日 09:30 JST'), findsWidgets);
    });

    testWidgets('ネイタル表示では出さない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final chart = await container.read(natalChartProvider.future);

      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();

      // ネイタルを見ているときはトランジットを混ぜない。
      expect(container.read(selectedPointCrossChartAspectsProvider), isEmpty);
      expect(find.textContaining('トランジットとのアスペクト'), findsNothing);
      // ネイタル内のアスペクトは分析シートのアスペクトタブに出る（D-29 の補足）。
      expect(container.read(selectedPointAspectsProvider), isNotEmpty);
      await tester.tap(
        find.byKey(const ValueKey<String>('analysis-tab-アスペクト')),
      );
      await tester.pumpAndSettle();
      expect(container.read(analysisTabProvider), AnalysisTab.aspects);
    });

    testWidgets('アスペクトが多くても要約は円の領域を圧迫しない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      // 関連アスペクトの一覧つきの要約は二重円で使う（ネイタルは 1 行の要約）。
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();

      // 全カテゴリ・全感受点にして関連アスペクトを最大まで増やす。
      container.read(pointDisplayFilterProvider.notifier).state =
          PointDisplayFilter.all();
      container.read(aspectFilterProvider.notifier).state =
          AspectFilter.defaults().withSensitivePointPairs(true);
      await tester.pumpAndSettle();

      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();

      // 件数が増えても高さは上限で止まる（はみ出すとテストが例外を拾う）。
      expect(
        container.read(selectedPointAspectsProvider).length,
        greaterThan(5),
      );
      final box = tester.getRect(find.byType(PointSummarySheet));
      expect(box.height, lessThanOrEqualTo(PointSummarySheet.maxHeight));
      // 円も残っている。
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('対象日時を動かすと相手も変わる', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      final chart = await container.read(natalChartProvider.future);
      container.read(selectedChartPointProvider.notifier).state = chart!
          .planetOf(EphemerisBody.sun)!
          .refIn(ChartType.natal);
      await tester.pumpAndSettle();

      final before = container.read(selectedPointCrossChartAspectsProvider);
      expect(before, isNotEmpty);

      container.read(targetDateTimeProvider.notifier).next(ChartType.transit);
      await tester.pumpAndSettle();

      // 同じ天体でも別の瞬間の配置に対するアスペクトになる。
      expect(
        container.read(transitChartProvider).valueOrNull?.targetDateTime,
        isNot(fixedNow),
      );
    });

    testWidgets('選択を外すと出さない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      expect(container.read(selectedPointCrossChartAspectsProvider), isEmpty);
      expect(find.textContaining('トランジットとのアスペクト'), findsNothing);
    });
  });

  testWidgets('プログレス表示では見出しもプログレスになる', (tester) async {
    final container = await pumpChartPage(tester, birthData: buildBirthData());

    await tester.tap(find.text('プログレス'));
    await tester.pumpAndSettle();
    await container.read(progressedChartProvider.future);
    await tester.pumpAndSettle();

    await tester.tap(aspectListButton());
    await tester.pumpAndSettle();

    // 見出しとトグルが「トランジット」固定だと、どちらの配置を
    // 見ているのか読み違える。
    expect(find.textContaining('プログレスとのアスペクト'), findsWidgets);
    expect(find.textContaining('トランジットとのアスペクト'), findsNothing);
    expect(container.read(listedCrossChartAspectsProvider), isNotEmpty);
  });

  testWidgets('プログレスのアスペクト詳細は進行天体の位置を出す', (tester) async {
    final container = await pumpChartPage(tester, birthData: buildBirthData());

    await tester.tap(find.text('プログレス'));
    await tester.pumpAndSettle();
    final progressed = await container.read(progressedChartProvider.future);
    await tester.pumpAndSettle();

    await tester.tap(aspectListButton());
    await tester.pumpAndSettle();

    // 行を文字で特定する（一覧は遅延生成なので最後の行が目的の行とは限らない）。
    final natal = await container.read(natalChartProvider.future);
    final cross = container.read(listedCrossChartAspectsProvider).first;
    final title =
        '${labelOfChartPoint(natal!.pointById(cross.from.pointId)!)}'
        '　${labelOfAspectType(cross.type)}　'
        'T ${labelOfChartPoint(progressed!.pointById(cross.to.pointId)!)}';

    final row = find.widgetWithText(ListTile, title);
    await tester.scrollUntilVisible(
      row,
      300,
      scrollable: find
          .descendant(
            of: find.byType(AspectListSheet),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.tap(row);
    await tester.pumpAndSettle();

    // 相手を progressed 側から引けていれば度数が出る（引けないと「—」）。
    final point = progressed.pointById(cross.to.pointId)!;
    expect(find.textContaining(labelOfZodiacSign(point.sign)), findsWidgets);
    expect(find.text('—'), findsNothing);
  });

  group('対象日時の操作', () {
    /// トランジット表示にしてから操作する。
    Future<ProviderContainer> pumpTransit(WidgetTester tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('次へ・前へで移動単位 1 つぶん動く', (tester) async {
      final container = await pumpTransit(tester);

      await tester.tap(find.byTooltip('1日次へ'));
      await tester.pumpAndSettle();
      expect(
        container.read(targetDateTimeProvider),
        fixedNow.add(const Duration(days: 1)),
      );

      await tester.tap(find.byTooltip('1日前へ'));
      await tester.pumpAndSettle();
      expect(container.read(targetDateTimeProvider), fixedNow);
    });

    testWidgets('移動単位を変えると移動幅とボタンの説明が変わる', (tester) async {
      final container = await pumpTransit(tester);

      await tester.tap(find.text('1日'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1時間').last);
      await tester.pumpAndSettle();

      expect(
        container.read(dateStepProvider(ChartType.transit)),
        DateStep.hour,
      );
      // 単位を変えただけでは対象日時は動かない。
      expect(container.read(targetDateTimeProvider), fixedNow);

      await tester.tap(find.byTooltip('1時間次へ'));
      await tester.pumpAndSettle();
      expect(
        container.read(targetDateTimeProvider),
        fixedNow.add(const Duration(hours: 1)),
      );
    });

    testWidgets('現在へ戻せる', (tester) async {
      final container = await pumpTransit(tester);

      await tester.tap(find.byTooltip('1日次へ'));
      await tester.pumpAndSettle();
      expect(container.read(targetDateTimeProvider), isNot(fixedNow));

      await tester.tap(find.text('現在へ'));
      await tester.pumpAndSettle();
      expect(container.read(targetDateTimeProvider), fixedNow);
    });

    testWidgets('日付を動かすとトランジットだけ作り直され、ネイタルは残る', (tester) async {
      final container = await pumpTransit(tester);
      final natalBefore = await container.read(natalChartProvider.future);
      final transitBefore = await container.read(transitChartProvider.future);

      await tester.tap(find.byTooltip('1日次へ'));
      await tester.pumpAndSettle();

      final transitAfter = await container.read(transitChartProvider.future);
      expect(
        transitAfter!.targetDateTime,
        isNot(transitBefore!.targetDateTime),
      );
      expect(
        await container.read(natalChartProvider.future),
        same(natalBefore),
      );
    });

    testWidgets('ネイタル表示では日付操作を出さない', (tester) async {
      await pumpChartPage(tester, birthData: buildBirthData());

      expect(find.text('現在へ'), findsNothing);
      expect(find.byTooltip('1日次へ'), findsNothing);
    });
  });

  group('選択状態', () {
    testWidgets('選ぶと要約が出て、閉じると消える', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final chart = await container.read(natalChartProvider.future);
      final sun = chart!.planetOf(EphemerisBody.sun)!;

      container.read(selectedChartPointProvider.notifier).state = sun.refIn(
        ChartType.natal,
      );
      await tester.pumpAndSettle();
      // ネイタルは 1 行の要約（分析シートの最上段）。
      expect(find.byType(SelectionBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SelectionBar),
          matching: find.textContaining('太陽'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('選択を解除'));
      await tester.pumpAndSettle();

      expect(container.read(selectedChartPointProvider), isNull);
      // 選択を外しても計算データは残る。
      expect(
        (await container.read(natalChartProvider.future))!.points,
        isNotEmpty,
      );
    });
  });

  group('AI へコピー', () {
    /// クリップボードへ渡された中身を受け取る。
    List<String> interceptClipboard(WidgetTester tester) {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return copied;
    }

    /// 出力メニューを開いて項目を選ぶ。
    ///
    /// 操作が 2 つ（コピー／保存）あるのでメニューになっている。
    Future<void> chooseExport(WidgetTester tester, String item) async {
      await tester.tap(find.text('AIへ出力'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    testWidgets('出生情報が未設定ならコピーの導線を出さない', (tester) async {
      // 円が無い状態では操作列ごと出ない。空の JSON を渡せる導線を
      // 残しておかない。
      await pumpChartPage(tester);
      expect(find.text('AIへ出力'), findsNothing);
    });

    testWidgets('押すと JSON がクリップボードへ入る', (tester) async {
      final copied = interceptClipboard(tester);
      await pumpChartPage(tester, birthData: buildBirthData());

      await chooseExport(tester, 'JSON をコピー');

      expect(copied, hasLength(1));
      final decoded = jsonDecode(copied.single) as Map<String, dynamic>;
      expect(decoded['charts'], hasLength(1));
      expect((decoded['charts'] as List<dynamic>).single, isA<Map>());
      // 入ったことだけ伝える。中身は出さない。
      expect(find.textContaining('JSON をコピーしました'), findsOneWidget);
    });

    testWidgets('トランジット表示では 2 枚ぶんが入る', (tester) async {
      final copied = interceptClipboard(tester);
      await pumpChartPage(tester, birthData: buildBirthData());

      await tester.tap(find.text('トランジット'));
      await tester.pumpAndSettle();
      await chooseExport(tester, 'JSON をコピー');

      final decoded = jsonDecode(copied.single) as Map<String, dynamic>;
      expect(decoded['charts'], hasLength(2));
      expect(decoded['crossChartAspects'], isNotEmpty);
    });

    testWidgets('ダウンロードへ保存する', (tester) async {
      final saver = RecordingPublicExportSaver();
      await pumpChartPage(
        tester,
        birthData: buildBirthData(),
        publicSaver: saver,
      );

      await chooseExport(tester, 'JSON を端末に保存');

      // **まずダウンロードへ書く。** アプリ内だとファイル管理アプリから
      // 見えず、取り出すのに adb が要る。
      expect(saver.saved, hasLength(1));
      final (contents, format) = saver.saved.single;
      expect(format, AiExportFormat.json);
      expect(jsonDecode(contents), isA<Map<String, dynamic>>());
      expect(find.textContaining('ダウンロードに保存しました'), findsOneWidget);
    });

    testWidgets('ダウンロードへ保存できない端末ではアプリ内へ落とす', (tester) async {
      final saver = RecordingPublicExportSaver(supported: false);
      final repository = RecordingAiExportRepository();
      await pumpChartPage(
        tester,
        birthData: buildBirthData(),
        exportRepository: repository,
        publicSaver: saver,
      );

      await chooseExport(tester, 'JSON を端末に保存');

      // 保存そのものを諦めない。どこへ保存したかも伝える。
      expect(saver.saved, isEmpty);
      expect(repository.saved, hasLength(1));
      expect(find.textContaining('アプリ内に保存しました'), findsOneWidget);
      expect(find.textContaining('ダウンロードへ保存できません'), findsOneWidget);
    });
    testWidgets('円から外した天体も出力に入る', (tester) async {
      final copied = interceptClipboard(tester);
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      // 円の表示を絞っても出力は減らない（表示フィルタと別の状態）。
      container.read(pointDisplayFilterProvider.notifier).state =
          const PointDisplayFilter(enabledGroups: <ChartPointGroup>{});
      await tester.pumpAndSettle();

      await chooseExport(tester, 'JSON をコピー');

      final decoded = jsonDecode(copied.single) as Map<String, dynamic>;
      final chart = (decoded['charts'] as List<dynamic>).single as Map;
      expect(chart['planets'], hasLength(10));
      expect(chart['lilith'], isNotNull);
    });
  });

  group('AI 出力の範囲', () {
    testWidgets('開くと円の表示とは別だと分かる', (tester) async {
      await pumpChartPage(tester, birthData: buildBirthData());

      await tester.tap(find.byTooltip('AI 出力の範囲'));
      await tester.pumpAndSettle();

      expect(find.text('AI 出力の範囲'), findsWidgets);
      expect(find.textContaining('円の表示とは別の設定です'), findsOneWidget);
    });

    testWidgets('いまの出力サイズが出る', (tester) async {
      await pumpChartPage(tester, birthData: buildBirthData());

      await tester.tap(find.byTooltip('AI 出力の範囲'));
      await tester.pumpAndSettle();

      // 絞った効果が分かるように文字数を出す。
      expect(find.textContaining('いまの出力'), findsOneWidget);
    });

    testWidgets('絞ると出力サイズの表示が減る', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.byTooltip('AI 出力の範囲'));
      await tester.pumpAndSettle();
      final before = container.read(aiExportJsonBuilderProvider)()!.length;

      // 件数に最も効くのはここ。シートの下の方にあるので送り出す。
      final sensitivePairs = find.descendant(
        of: find.byType(AiExportScopeSheet),
        matching: find.widgetWithText(SwitchListTile, '感受点どうしのアスペクト'),
      );
      await tester.scrollUntilVisible(
        sensitivePairs,
        300,
        scrollable: find
            .descendant(
              of: find.byType(AiExportScopeSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(sensitivePairs);
      await tester.pumpAndSettle();

      final after = container.read(aiExportJsonBuilderProvider)()!.length;
      expect(after, lessThan(before));
      expect(
        container
            .read(aiExportScopeProvider)
            .aspects
            .includeSensitivePointPairs,
        isFalse,
      );
    });

    testWidgets('範囲を絞っても円の表示は変わらない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final visibleBefore = container.read(visiblePointsProvider).length;
      final aspectsBefore = container.read(visibleAspectsProvider).length;

      await tester.tap(find.byTooltip('AI 出力の範囲'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, '主要 10 天体'));
      await tester.pumpAndSettle();

      // 出力だけが減る。円は触らない（docs/ai-export-spec.md の原則）。
      expect(container.read(visiblePointsProvider), hasLength(visibleBefore));
      expect(container.read(visibleAspectsProvider), hasLength(aspectsBefore));
      expect(
        container
            .read(aiExportScopeProvider)
            .points
            .allowsGroup(ChartPointGroup.majorPlanets),
        isFalse,
      );
    });

    testWidgets('円の表示を絞っても出力範囲は変わらない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(find.text('表示'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, '主要 10 天体'));
      await tester.pumpAndSettle();

      // 逆向きも独立している。
      expect(
        container
            .read(aiExportScopeProvider)
            .points
            .allowsGroup(ChartPointGroup.majorPlanets),
        isTrue,
      );
    });

    testWidgets('全件に戻せる', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      container.read(aiExportScopeProvider.notifier).state = AiExportScope(
        points: PointDisplayFilter.defaults(),
        aspects: AspectFilter.defaults(),
      );

      await tester.tap(find.byTooltip('AI 出力の範囲'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全件に戻す'));
      await tester.pumpAndSettle();

      expect(container.read(aiExportScopeProvider), AiExportScope.all());
    });
  });

  group('表示フィルタの Bottom Sheet', () {
    testWidgets('切り替えると即時に反映され、計算結果は減らない', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );
      final before = container.read(visiblePointsProvider).length;
      final calculated = (await container.read(
        natalChartProvider.future,
      ))!.points.length;

      await tester.tap(find.text('表示'));
      await tester.pumpAndSettle();

      // 既定で円に出ていないグループを足す。
      await tester.tap(find.text('キロン'));
      await tester.pumpAndSettle();

      expect(
        container
            .read(pointDisplayFilterProvider)
            .allowsGroup(ChartPointGroup.chiron),
        isTrue,
      );
      expect(container.read(visiblePointsProvider).length, greaterThan(before));
      expect(
        (await container.read(natalChartProvider.future))!.points.length,
        calculated,
      );
    });
  });

  group('アスペクト一覧の Bottom Sheet', () {
    testWidgets('開くと件数と行が出る', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(aspectListButton());
      await tester.pumpAndSettle();

      // ネイタル表示なのでネイタルぶんだけ。
      final listed = container.read(listedAspectsProvider).length;
      final total = (await container.read(
        natalChartProvider.future,
      ))!.aspects.length;
      expect(find.text('$listed / $total 件'), findsOneWidget);
    });

    testWidgets('「円に表示中の天体だけ」を切ると件数が増える（D-20）', (tester) async {
      final container = await pumpChartPage(
        tester,
        birthData: buildBirthData(),
      );

      await tester.tap(aspectListButton());
      await tester.pumpAndSettle();

      final onlyVisible = container.read(listedAspectsProvider).length;
      final visiblePoints = container.read(visiblePointsProvider);

      await tester.tap(find.text('円に表示中の天体だけ'));
      await tester.pumpAndSettle();

      expect(
        container.read(listedAspectsProvider).length,
        greaterThan(onlyVisible),
      );
      // 一覧の絞り込みは円に影響しない。
      expect(container.read(visiblePointsProvider), visiblePoints);
    });
  });
}
