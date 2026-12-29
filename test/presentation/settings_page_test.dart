/// 設定画面の並びと入口（D-32）。
///
/// 上から出生情報 → 表示設定 → アプリ情報（計算エンジン・ライセンス）。
/// 表示設定はチャートの「表示」と同じシート・同じ状態を開く。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/chart_providers.dart';
import 'package:horoscope/application/ephemeris_providers.dart';
import 'package:horoscope/application/storage_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/settings/display_settings.dart';
import 'package:horoscope/domain/storage/birth_data_repository.dart';
import 'package:horoscope/domain/storage/display_settings_repository.dart';
import 'package:horoscope/presentation/chart/display_filter_sheet.dart';
import 'package:horoscope/presentation/shell/settings_page.dart';

import '../support/synthetic_ephemeris_gateway.dart';

class _EmptyBirthDataRepository implements BirthDataRepository {
  @override
  Future<List<BirthData>> loadAll() async => <BirthData>[];

  @override
  Future<BirthData?> load(String id) async => null;

  @override
  Future<void> save(BirthData birthData) async {}

  @override
  Future<void> delete(String id) async {}
}

class _StubDisplaySettingsRepository implements DisplaySettingsRepository {
  @override
  Future<DisplaySettings> load() async => DisplaySettings.defaults();

  @override
  Future<void> save(DisplaySettings settings) async {}
}

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  Future<ProviderContainer> pumpSettings(
    WidgetTester tester, {
    bool failInitialization = false,
    Size size = const Size(800, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: <Override>[
        ephemerisGatewayProvider.overrideWithValue(SyntheticEphemerisGateway()),
        birthDataRepositoryProvider.overrideWith(
          (ref) async => _EmptyBirthDataRepository(),
        ),
        displaySettingsRepositoryProvider.overrideWith(
          (ref) async => _StubDisplaySettingsRepository(),
        ),
        if (failInitialization)
          ephemerisInitializationProvider.overrideWith(
            (ref) async => throw StateError('天体暦ファイルが見つからない'),
          ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('出生情報 → 表示設定 → アプリ情報（計算エンジン・ライセンス）の順', (tester) async {
    await pumpSettings(tester);

    final tops = <double>[
      for (final label in <String>[
        '出生情報',
        '表示設定',
        'アプリ情報',
        '計算エンジン',
        '同梱データとライセンス',
      ])
        tester.getTopLeft(find.text(label)).dy,
    ];
    expect(tops, orderedEquals(<double>[...tops]..sort()));
    // 正常時は失敗の案内を出さない。
    expect(find.text('計算エンジンの初期化に失敗しました'), findsNothing);
  });

  testWidgets('表示設定はチャートと同じ表示フィルタを開き、同じ状態を変える', (tester) async {
    final container = await pumpSettings(tester);
    final before = container.read(pointDisplayFilterProvider);

    await tester.tap(find.text('表示設定'));
    await tester.pumpAndSettle();
    expect(find.byType(DisplayFilterSheet), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, '主要 10 天体'));
    await tester.pumpAndSettle();
    expect(container.read(pointDisplayFilterProvider), isNot(before));
  });

  testWidgets('初期化に失敗したら先頭で案内し、詳細はアプリ情報に出す', (tester) async {
    await pumpSettings(tester, failInitialization: true);

    final banner = find.text('計算エンジンの初期化に失敗しました');
    expect(banner, findsOneWidget);
    expect(
      tester.getTopLeft(banner).dy,
      lessThan(tester.getTopLeft(find.text('出生情報')).dy),
    );
    expect(find.textContaining('天体暦ファイルが見つからない'), findsOneWidget);
  });

  testWidgets('ライセンスを設定の下部から開ける', (tester) async {
    await pumpSettings(tester);
    await tester.tap(find.text('同梱データとライセンス'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });

  testWidgets('360dp 幅・文字 2 倍でもはみ出さない', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSettings(
      tester,
      size: const Size(360, 780),
      failInitialization: true,
    );
    await tester.scrollUntilVisible(
      find.text('同梱データとライセンス'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });
}
