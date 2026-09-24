/// 天文計算エンジンの提供と初期化状態を管理する provider 群。
///
/// 状態管理に Riverpod を採用した理由:
///  - 「計算済みデータ」と「表示状態」を別 provider に分けると、
///    表示フィルタを変えても計算結果が破棄されない構造を自然に表現できる。
///  - 依存グラフが `ref.watch` に現れるため、
///    「対象日時が変わったらトランジットだけ再計算」を宣言的に書ける。
///  - provider をテストで差し替えられるので、実機なしで UI 状態を検証できる。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/ephemeris/ephemeris_gateway.dart';
import '../infrastructure/ephemeris/sweph_ephemeris_gateway.dart';

/// 天文計算エンジンのポート。
///
/// テストでは `overrideWithValue` でテストダブルへ差し替える。
final ephemerisGatewayProvider = Provider<EphemerisGateway>(
  (ref) => SwephEphemerisGateway(),
);

/// エンジンの初期化。アプリ起動時に一度だけ走る。
final ephemerisInitializationProvider = FutureProvider<EphemerisEngineInfo>(
  (ref) async {
    final gateway = ref.watch(ephemerisGatewayProvider);
    await gateway.initialize();
    return gateway.engineInfo;
  },
);
