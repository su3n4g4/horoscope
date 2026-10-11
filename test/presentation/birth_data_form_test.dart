/// 出生情報フォームの初期値の検証。
///
/// **入力欄は `initState` で provider の値を 1 度だけ写し取る。** 保存済みの
/// 出生情報を読み戻す前に組むと空を写してしまい、保存してあるのに
/// 「未設定」に見える。`HomeShell` は `IndexedStack` で起動時に設定タブまで
/// 組むので、待たない実装では必ずこの順序になる。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horoscope/application/storage_providers.dart';
import 'package:horoscope/core/time_zone.dart';
import 'package:horoscope/domain/model/birth_data.dart';
import 'package:horoscope/domain/settings/display_settings.dart';
import 'package:horoscope/domain/storage/birth_data_repository.dart';
import 'package:horoscope/domain/storage/display_settings_repository.dart';
import 'package:horoscope/presentation/settings/birth_data_form.dart';

/// 保存済み 1 件を返すだけの置き換え。
///
/// [gate] を渡すと、それが完了するまで読み込みを終えない
/// （読み戻し中の画面を検証するため）。
class _StubBirthDataRepository implements BirthDataRepository {
  _StubBirthDataRepository({this.stored, this.gate, this.failOnLoad = false});

  final BirthData? stored;
  final Future<void>? gate;
  final bool failOnLoad;

  @override
  Future<List<BirthData>> loadAll() async {
    if (gate != null) await gate;
    if (failOnLoad) throw StorageException('読めない');
    final stored = this.stored;
    return stored == null ? <BirthData>[] : <BirthData>[stored];
  }

  @override
  Future<BirthData?> load(String id) async => stored;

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

BirthData _savedBirthData() => BirthData(
      id: 'self',
      name: '保存済みの名前',
      localWallClock: DateTime(1980, 7, 9, 5, 30),
      timeZoneId: 'Asia/Tokyo',
      placeName: '保存済みの地名',
      latitude: 35.0,
      longitude: 139.0,
    );

void main() {
  setUpAll(TimeZoneService.ensureInitialized);

  Future<void> pumpForm(
    WidgetTester tester,
    BirthDataRepository repository,
  ) async {
    final container = ProviderContainer(
      overrides: <Override>[
        birthDataRepositoryProvider.overrideWith((ref) async => repository),
        displaySettingsRepositoryProvider.overrideWith(
          (ref) async => _StubDisplaySettingsRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: BirthDataForm()),
          ),
        ),
      ),
    );
  }

  testWidgets('保存済みの出生情報が入力欄に入る', (tester) async {
    await pumpForm(
      tester,
      _StubBirthDataRepository(stored: _savedBirthData()),
    );
    await tester.pumpAndSettle();

    expect(find.text('保存済みの名前'), findsOneWidget);
    expect(find.text('保存済みの地名'), findsOneWidget);
    expect(find.text('35.0'), findsOneWidget);
    expect(find.text('139.0'), findsOneWidget);
    // 日付・時刻はボタンのラベルに出る。
    expect(find.text('1980年7月9日'), findsOneWidget);
  });

  testWidgets('読み戻しが終わるまで入力欄を組まない', (tester) async {
    final gate = Completer<void>();
    await pumpForm(
      tester,
      _StubBirthDataRepository(stored: _savedBirthData(), gate: gate.future),
    );

    // この時点で入力欄を組むと、空の状態を写し取ってしまう。
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('名前'), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('名前'), findsOneWidget);
    expect(find.text('保存済みの名前'), findsOneWidget);
  });

  testWidgets('読み戻しに失敗しても入力はできる', (tester) async {
    await pumpForm(tester, _StubBirthDataRepository(failOnLoad: true));
    await tester.pumpAndSettle();

    // 編集できないほうが困る。読めなかったことだけ添えて入力欄を出す。
    expect(find.textContaining('読み込めませんでした'), findsOneWidget);
    expect(find.text('名前'), findsOneWidget);
  });

  testWidgets('保存が無ければ空のまま出る', (tester) async {
    await pumpForm(tester, _StubBirthDataRepository());
    await tester.pumpAndSettle();

    expect(find.text('名前'), findsOneWidget);
    expect(find.text('保存済みの名前'), findsNothing);
  });
}
