/// アプリの骨格。チャート／一覧／設定の 3 タブを持つ。
///
/// ネイタル・トランジット・プログレスは別機能ではなく
/// 同一のホロスコープ閲覧機能におけるチャート種別の切替なので、
/// Bottom Navigation には含めずチャート画面の内部で切り替える。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/storage_providers.dart';
import '../chart/chart_page.dart';
import '../list/list_page.dart';
import 'settings_page.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _selectedIndex = 0;

  static const List<Widget> _pages = <Widget>[
    ChartPage(),
    ListPage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    // 起動時に保存済みの出生情報と表示設定を読み戻す。
    ref.watch(restoreSavedStateProvider);
    // 表示フィルタの変更を自動保存する。保存ボタンは置かない。
    ref.watch(persistDisplaySettingsProvider);

    return Scaffold(
      // IndexedStack はタブを切り替えても各ページの状態を保持する。
      // 「表示していないから計算結果を捨てる」ことを避けるための選択。
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.donut_large_outlined),
            selectedIcon: Icon(Icons.donut_large),
            label: 'チャート',
          ),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt),
            label: '一覧',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '設定',
          ),
        ],
      ),
    );
  }
}
