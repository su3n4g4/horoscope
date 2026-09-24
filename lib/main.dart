import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/time_zone.dart';
import 'presentation/shell/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // tzdata の読み込みは同期。出生地タイムゾーンの解決に必須なので起動時に済ませる。
  TimeZoneService.ensureInitialized();
  runApp(const ProviderScope(child: HoroscopeApp()));
}

class HoroscopeApp extends StatelessWidget {
  const HoroscopeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ホロスコープ',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6C5CE7),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const HomeShell(),
    );
  }
}
