/// `flutter drive` 用のドライバ。
///
/// **profile / release モードで実機プローブを動かすためだけに要る。**
/// `flutter test integration_test/...` は debug モード（JIT）でしか動かず、
/// 「AOT でも同じ値が出るか」を確かめられない。
///
/// 使い方（profile は release と同じ AOT コンパイル）:
///   flutter drive --profile \
///     --driver=test_driver/integration_test.dart \
///     --target=integration_test/ephemeris_probe_test.dart
library;

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
