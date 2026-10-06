# ホロスコープ閲覧・分析アプリ

個人利用向けの、ネイタル／セカンダリー・プログレス／トランジットを閲覧・分析するための Flutter アプリ。
占星術的な解釈はアプリ側では行わず、正確な計算結果の提示と、AI へ渡せる形式での出力に徹する。

## 現在の状態

**Phase 0（ハーネス）完了、Phase 1 進行中。**
天文計算の土台とテスト基盤ができた状態で、占星術ドメインはまだ空。

進捗の詳細は [docs/roadmap.md](docs/roadmap.md) にある。**現在地はそこだけに記録している**ので、
Phase の状況を知りたい場合はこのファイルではなく roadmap を見ること。

## ドキュメント

| ファイル | 内容 |
| --- | --- |
| [CLAUDE.md](CLAUDE.md) | 開発の進め方・絶対に守ること・優先順位 |
| [docs/roadmap.md](docs/roadmap.md) | Phase 構成と現在地 |
| [docs/decisions.md](docs/decisions.md) | 占星術・UI 上の判断と回答記録 |
| [docs/domain-model.md](docs/domain-model.md) | ドメインモデル・計算責務・状態管理の設計 |
| [docs/ai-export-spec.md](docs/ai-export-spec.md) | AI 出力の JSON スキーマと日本語テキスト形式 |
| [docs/calculation-spec.md](docs/calculation-spec.md) | 実装済みの天文計算の技術構成 |
| [docs/external-verification.md](docs/external-verification.md) | 外部ソースとの照合手順 |

## アーキテクチャ

```
lib/
  core/            角度・ユリウス日・タイムゾーン（純 Dart、Flutter 非依存）
  domain/          占星術ドメインモデルと計算エンジンのポート（純 Dart）
    ephemeris/     EphemerisGateway（抽象）— 計算エンジンとの唯一の接点
    settings/      HouseSystem など設定用の列挙
  application/     ユースケースと Riverpod provider
  infrastructure/  外部依存の実装
    ephemeris/     SwephEphemerisGateway — package:sweph を使う唯一の場所
  presentation/    UI
    l10n/          内部 ID → 日本語表示名の対応表
    shell/         Bottom Navigation と各タブ
```

依存方向は `presentation → application → domain ← infrastructure`。
`domain` と `core` は Flutter にも計算エンジンにも依存しない。

この取り決めは口約束ではなく [`test/architecture/layer_boundaries_test.dart`](test/architecture/layer_boundaries_test.dart) で機械的に検証している。
新しいファイルが境界を破った瞬間にテストが落ちる。

### 内部 ID と表示名の分離

ドメインの enum は英語の `id` だけを持ち、日本語表示名は
[`lib/presentation/l10n/astrology_labels.dart`](lib/presentation/l10n/astrology_labels.dart) にある。
JSON 出力・保存データは常に `id` を使うため、表示言語を変えても保存データは変わらない。

## 計算エンジン

Swiss Ephemeris 2.10.3（[`sweph`](https://pub.dev/packages/sweph) パッケージ経由の FFI）。

天体暦ファイルはパッケージ同梱のものをアセットとして読み込む（西暦 1800〜2400 年）。

| ファイル | 用途 |
| --- | --- |
| `sepl_18.se1` | 主要惑星 |
| `semo_18.se1` | 月、オスキュレーティング Lilith |
| `seas_18.se1` | キロン、セレス、パラス、ジュノー、ベスタ |

読み込みに失敗すると Swiss Ephemeris は Moshier 解析近似へ黙ってフォールバックし、
**小惑星とキロンだけが計算不能**になる。この状態を検出するため、
プローブテストが小惑星の計算成功を明示的に検証している。

## テスト戦略

開発機（Windows）に Visual Studio の C++ ワークロードを入れない方針のため、
ホストの `flutter test` から Swiss Ephemeris のネイティブライブラリを呼ぶことはできない。
これは回避策ではなく**確定した前提**として、テストを 2 層に分ける。

### 1. ホスト側テスト（`flutter test`）— 高速・常時実行

計算エンジンに依存しない部分をすべて検証する。

```
flutter test
```

エンジンが必要なロジックは 2 種類のテストダブルを使う。

- [`SyntheticEphemerisGateway`](test/support/synthetic_ephemeris_gateway.dart)
  任意の黄経を指定できる。0°/360° 境界やオーブ境界を狙ってアスペクト計算や UI 状態を検証する用途。
- [`RecordedEphemerisGateway`](test/support/recorded_ephemeris_gateway.dart)
  実機で採取した実測値を再生する。fixture に無い問い合わせは**近似せず例外**にする
  （値を捏造しないための設計）。

### 2. 実機プローブ（`flutter test integration_test`）— エンジン検証と fixture 採取

Android 実機またはエミュレータを接続して実行する。

```
flutter test integration_test/ephemeris_probe_test.dart
```

これは 2 つの役割を持つ。

1. **エンジンの検証** — 天体暦ファイルが本当に読めているか、
   太陽の黄経速度が約 1°/日か、対向ハウスが 180° 離れているか等、
   天文学的事実に基づく検査を行う。
2. **fixture の生成** — 出力の `FIXTURE_BEGIN` と `FIXTURE_END` に挟まれた JSON を
   `test/fixtures/reference_ephemeris.json` に保存すると、
   以降はホスト側テストが実測値に対する回帰を検出できるようになる。

基準チャートは 1994-02-04 20:01 JST / 仙台（38n15, 140e53）に固定してある。
緯度経度は astro.com の度分表記をそのまま式（`38.0 + 15.0 / 60.0`）で保持している。
十進へ丸めた値を書くと外部ソースとの照合でわずかな差が出るため。

### 3. 外部ソースとの照合（`flutter test`）— 一度照合したら自動で再確認

天文計算の正確性は、アプリ内テストだけでは最終的に保証できない。
fixture は Swiss Ephemeris 自身の出力なので、fixture に対するテストは
「前回と同じか」しか検証できないからである。

そこで外部ソース（astro.com / JPL Horizons 等）と一度目視照合し、
その結果を [test/external/](test/external/) に転記しておく。
以後は [`external_agreement_test.dart`](test/verification/external_agreement_test.dart)
が `flutter test` のたびに自動で再照合する。

実機プローブは照合用に、サイン＋度分秒へ整形した一覧を
`COMPARISON_BEGIN` 〜 `COMPARISON_END` に出力する。

手順・JSON 書式・許容誤差の根拠は
[docs/external-verification.md](docs/external-verification.md) にまとめてある。

**転記が 0 件の間は外部照合は未実施。** その状態を `flutter test` が毎回報告する。

照合の際、以下は「計算方式の違い」であって誤差ではない点に注意。

- 視位置（apparent）か幾何学的位置か — 本アプリは Swiss Ephemeris 既定の視位置
- トロピカルかサイデリアルか — 本アプリの既定はトロピカル
- Lilith の方式（ミーン／オスキュレーティング／補間）
- ノードの方式（トゥルー／ミーン）

## 開発コマンド

```bash
flutter analyze                 # 静的解析
flutter test                    # ホスト側テスト
flutter test integration_test/  # 実機プローブ（要接続デバイス）
flutter run                     # アプリ起動
```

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
