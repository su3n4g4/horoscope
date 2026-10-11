import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/time_zone.dart';
import 'presentation/shell/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // tzdata の読み込みは同期。出生地タイムゾーンの解決に必須なので起動時に済ませる。
  TimeZoneService.ensureInitialized();
  _registerBundledLicenses();
  runApp(const ProviderScope(child: HoroscopeApp()));
}

/// 同梱データ・フォントのライセンスをライセンス画面へ載せる。
///
/// パッケージの依存は Flutter が自動で集めるが、`assets/` に直接置いたものは
/// 自分で登録しないと出ない。GeoNames は CC BY 4.0 なので表示義務がある。
void _registerBundledLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const <String>['GeoNames 地点データ'],
      await rootBundle.loadString('assets/places/LICENSE.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      const <String>['Noto Sans Symbols'],
      await rootBundle.loadString('assets/fonts/OFL.txt'),
    );
  });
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
