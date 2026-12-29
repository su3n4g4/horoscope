# ホロスコープ閲覧・分析アプリ

個人利用向けの、ネイタル／セカンダリー・プログレス／トランジットを閲覧・分析するための Flutter アプリ。
占星術的な解釈はアプリ側では行わず、正確な計算結果の提示と、AI へ渡せる形式での出力に徹する。

## ドキュメント

**進捗・現在地は [docs/roadmap.md](docs/roadmap.md) にのみ記録している。**
Phase の状況を知りたい場合はこのファイルではなく roadmap を見ること。

| ファイル | 内容 |
| --- | --- |
| [CLAUDE.md](CLAUDE.md) | 開発の進め方・絶対に守ること・優先順位 |
| [docs/roadmap.md](docs/roadmap.md) | Phase 構成と現在地 |
| [docs/decisions.md](docs/decisions.md) | 占星術・UI 上の判断と回答記録 |
| [docs/architecture.md](docs/architecture.md) | 技術構成（層・状態管理・永続化・描画・ビルド・テストの置き場） |
| [docs/domain-model.md](docs/domain-model.md) | ドメインモデル・計算責務・状態管理の設計 |
| [docs/calculation-spec.md](docs/calculation-spec.md) | 算出の詳細（時刻・Swiss Ephemeris・天体・ハウス）と検証体制 |
| [docs/ai-export-spec.md](docs/ai-export-spec.md) | AI 出力の JSON スキーマ |
| [docs/external-verification.md](docs/external-verification.md) | 外部ソースとの照合手順 |

このファイルは入口で、**開発環境を動かすための情報**だけを置く。
設計の説明は上の表のドキュメントにある。

## 構成

```
lib/
  core/            角度・ユリウス日・タイムゾーン（純 Dart、Flutter 非依存）
  domain/          占星術ドメインモデルと計算エンジンのポート（純 Dart）
  application/     ユースケースと Riverpod provider
  infrastructure/  外部依存の実装（package:sweph はここだけ）
  presentation/    UI と日本語表示名
```

依存方向は `presentation → application → domain ← infrastructure`。
`domain` と `core` は Flutter にも計算エンジンにも依存しない。
この取り決めは [`test/architecture/layer_boundaries_test.dart`](test/architecture/layer_boundaries_test.dart)
で機械的に検証していて、境界を破った瞬間にテストが落ちる。

詳しい層構成・状態管理・永続化・描画は [docs/architecture.md](docs/architecture.md)。

## 計算エンジン

Swiss Ephemeris 2.10.3（[`sweph`](https://pub.dev/packages/sweph) パッケージ経由の FFI）。
天体暦ファイルはパッケージ同梱のものをアセットとして読む（西暦 1800〜2400 年）。

エンジンの素性（元データ・計算範囲・計算モード・ライセンス）と算出の仕組みは
[docs/calculation-spec.md](docs/calculation-spec.md)。

## 開発コマンドとテスト

```bash
flutter analyze                                        # 静的解析（警告ゼロを維持する）
flutter test                                           # ホスト側テスト（数秒）
flutter test integration_test/ephemeris_probe_test.dart # 実機プローブ（要接続デバイス）
flutter run --device-user 0                            # アプリ起動（個人用プロファイルにだけ入れる）
```

**仕事用プロファイルのある端末では `--device-user 0` を付ける。** 付けないと
`adb install` が端末のすべてのユーザーに入れるため、仕事用プロファイルにも
アプリが入る（2026-12-28 に実機で発生）。0 は個人用（端末の持ち主）のユーザー番号。
番号は `adb shell pm list users` で確かめられる。既に入ってしまった場合は
`adb shell pm uninstall --user <仕事用の番号> com.example.horoscope` で仕事用からだけ消せる
（個人用のデータは残る）。

ホストの `flutter test` から Swiss Ephemeris は呼べない（Windows デスクトップビルドを
対象外にしているため）。これは回避策ではなく**確定した前提**で、テストが 2 層に分かれている。

- テストの置き場 → [docs/architecture.md の 9 章](docs/architecture.md#9-テストの置き場)
- 何をもって正しいとするか → [docs/calculation-spec.md の 9 章](docs/calculation-spec.md#9-検証体制)
- fixture の採取 → `ephemeris-fixture` skill
- 外部ソースとの照合 → [docs/external-verification.md](docs/external-verification.md)

## 前提環境

`sweph` は Swiss Ephemeris の C ソースを実際にコンパイルする FFI プラグインなので、
Android ビルドには **NDK と CMake** が必要。

```bash
sdkmanager "ndk;28.2.13676358" "cmake;3.22.1"
```

Gradle の自動インストールに任せてはいけない。
ダウンロードに失敗しても延々とリトライし続ける（実測で 7 時間以上）。

### NDK のダウンロードが失敗する場合

`sdkmanager` はレジューム非対応のため、接続が切れると毎回ゼロからやり直す。
NDK は約 750MB あるので、回線によっては永久に完了しない。

その場合は直接取得して配置する。

```bash
SDK="$LOCALAPPDATA/Android/Sdk"
curl -L -C - --retry 5 --retry-all-errors \
  -o ndk.zip https://dl.google.com/android/repository/android-ndk-r28c-windows.zip
unzip -q ndk.zip
mv android-ndk-r28c "$SDK/ndk/28.2.13676358"
```

`-C -` がレジューム指定。展開後の `source.properties` の `Pkg.Revision` が
Gradle の要求バージョンと一致していることを確認する。

### Windows デスクトップビルドは対象外

本プロジェクトでは Visual Studio の「C++ によるデスクトップ開発」ワークロードを
導入しない方針。そのため `flutter test` から実エンジンは呼べず、
天文計算の検証は常に実機プローブ経由で行う。
