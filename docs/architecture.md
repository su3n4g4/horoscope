# 技術構成

このリポジトリを初めて触る人が、**どの技術で何がどこに置かれているか**を把握するためのドキュメント。

- 占星術の定義（アスペクト角・オーブ既定値・感受点の式）は扱わない → `astrology-reference` skill
- ドメインモデルの型設計は扱わない → [domain-model.md](domain-model.md)
- **進捗・現在地は書かない** → [roadmap.md](roadmap.md) が唯一の記録。
  ここでは「構成がどうなっているか」だけを述べる

---

## 1. 五分で分かる全体像

Flutter（Dart）製の Android アプリ。サーバーを持たず、天文計算も保存もすべて端末内で行う。

```
利用者が入力した出生情報
  │
  │  ① 壁時計時刻を、出生地の IANA タイムゾーンで UTC へ
  ▼  TimeZoneService          lib/core/time_zone.dart
  │
  │  ② UTC をユリウス日へ（計算エンジンへ渡す唯一の時刻型）
  ▼  JulianDay                lib/core/julian_day.dart
  │
  │  ③ 天体位置・ハウスカスプを取得
  ▼  EphemerisGateway         lib/domain/ephemeris/           … 抽象ポート
  │   └ SwephEphemerisGateway lib/infrastructure/ephemeris/   … Swiss Ephemeris
  │
  │  ④ 感受点・在室ハウス・アスペクトを組み立てる
  ▼  *Calculator              lib/domain/calculation/
  │
  │  ⑤ 計算結果を provider に載せ、表示状態で絞り込む
  ▼  Riverpod provider        lib/application/
  │
  │  ⑥ 円と一覧に描く
  ▼  CustomPainter / Widget   lib/presentation/
```

**①〜④ は Flutter に依存しない純 Dart**（③ の実装だけが例外）。
これは趣味ではなく、後述の「開発機で実エンジンを動かせない」制約への対処でもある。

---

## 2. 前提となる制約

構成の理由はほぼここに還元できる。先に読むと以降の章が早く分かる。

| 制約 | 出どころ | 構成への影響 |
| --- | --- | --- |
| バックエンドを持たない。ログインもクラウド同期もない | 要件 | 保存は端末内の JSON ファイル。認証・通信のコードが存在しない |
| アプリも LLM も占星術の**解釈をしない** | 要件 | 出力は計算結果と計算方式のみ。解釈テキストを作る層が存在しない |
| AI API と直接連携しない | 要件 | HTTP クライアントを持たない。出力は利用者がコピーして使う |
| 天体位置の数値を推測で書かない | [CLAUDE.md](../CLAUDE.md) | 期待値の出どころを実測 fixture に限定し、テストを 2 層に分けている（→ 9 章） |
| 占星術の流派を勝手に決めない | [CLAUDE.md](../CLAUDE.md) | ハウス方式・ノード方式・Lilith 方式などを enum と設定で切り替える構造（→ 6.5） |
| 開発機（Windows）に Visual Studio の C++ ワークロードを入れない | 確定した前提 | `flutter test` から実エンジンを呼べない。テストダブル 2 種が必須（→ 9 章） |
| 表示していないという理由で計算済みデータを捨てない | [CLAUDE.md](../CLAUDE.md) | 計算 provider と表示 provider を分離（→ 7 章） |

---

## 3. 技術選定と依存パッケージ

[pubspec.yaml](../pubspec.yaml) の全依存とその理由。数が少ないのは意図的で、
個人利用のアプリに対して依存を増やさない方針。

| パッケージ | 用途 | 使う層 |
| --- | --- | --- |
| `sweph` | Swiss Ephemeris 2.10.3 の FFI バインディング。天体位置とハウスの計算そのもの | `infrastructure/ephemeris` **のみ** |
| `timezone` | IANA tzdata。端末のタイムゾーンに依存せず出生地のタイムゾーンで UTC 変換する | `core` |
| `path_provider` | 保存先と天体暦の書き出し先のディレクトリ解決 | `application` / `infrastructure` |
| `path` | パス連結（`sweph` の推移的依存だが直接使うので明示） | `infrastructure` |
| `flutter_riverpod` | 状態管理。計算状態と表示状態の分離を依存グラフで表現する | `application` / `presentation` |
| `intl` | 日時・数値の表示フォーマット | `presentation` |

開発用は `flutter_test` / `integration_test` / `flutter_lints` のみ。
Dart SDK は `^3.10.7`。`version: 0.1.0+1` は AI 出力の `metadata.appVersion` に載る。

### なぜ Swiss Ephemeris なのか

精度（優先順位 1 位）のため。`sweph` は Swiss Ephemeris の C ソースを実際にコンパイルする
FFI プラグインなので、ビルド環境に NDK と CMake が必要になる（→ 10 章）。
この重さを受け入れた代わりに、天体暦ファイルに基づく高精度計算が使える。

スイスの Astrodienst AG が開発しているライブラリで、本体の元データは NASA JPL の
惑星暦 DE431。エンジン自体の仕様（元データ・計算範囲・3 つの計算モード・精度の公称値）は
[calculation-spec.md の 3.1](calculation-spec.md#31-swiss-ephemeris-とは何か) にまとめてある。

### Swiss Ephemeris のライセンスは AGPL-3.0

`sweph` パッケージの LICENSE は **AGPL-3.0**。Swiss Ephemeris 本体も Astrodienst が
AGPL と有償のプロフェッショナルライセンスの二択で提供している。

AGPL は**ネットワーク経由で使わせる場合にもソース開示義務が及ぶ**設計のライセンスである。

- 現在の前提（個人の端末で動かし、配布しない）では義務が発生しない
- **Web 版を一般公開する場合は条件の確認が必要**になる。
  Phase 9（候補）の `D-21` に注記してある

同梱データのライセンス（GeoNames の CC BY 4.0、Noto Sans Symbols の SIL OFL）は
12 章の「記号フォントを同梱している」にある。これらは表示義務があるので
`LicenseRegistry` へ登録してライセンス画面に出している。

### なぜ Riverpod なのか

採用理由と却下した選択肢（`provider` / BLoC）は
[domain-model.md の「4. 状態管理」](domain-model.md#4-状態管理) に記録してある。
要点は「表示状態を変えても計算結果が再計算されない関係を、依存グラフとして書ける」こと。

---

## 4. 層構成と依存規則

```
presentation → application → domain ← infrastructure
                                ↑
                              core
```

```
lib/
  core/              角度・ユリウス日・タイムゾーン。純 Dart の基盤
  domain/
    model/           BirthData, HoroscopeChart, ChartPoint 系, Aspect 系, ZodiacSign …
    settings/        HouseSystem, LunarNodeType, LilithType, OrbProfile, 各種フィルタ
    calculation/     Calculator 群（感受点・ハウス・アスペクト・チャート組み立て）
    ephemeris/       EphemerisGateway（計算エンジンへの抽象ポート）
    storage/         永続化のポート（BirthDataRepository / DisplaySettingsRepository）
  application/       Riverpod provider。ユースケースの配線
  infrastructure/
    ephemeris/       SwephEphemerisGateway — package:sweph を使う唯一の場所
    storage/         JSON ファイルによる永続化の実装
  presentation/
    l10n/            内部 ID → 日本語表示名の対応表
    chart/           ホロスコープ円の描画・座標計算・記号・配色
    settings/        出生情報の入力フォーム
    shell/           Bottom Navigation と各タブ
```

### 依存規則は機械的に検証されている

[test/architecture/layer_boundaries_test.dart](../test/architecture/layer_boundaries_test.dart)
が `lib/` 配下の全 `.dart` の import 文を走査し、違反があれば `flutter test` が落ちる。
レビューの口約束ではないので、**規則を破った瞬間に分かる**。

| 層 | 禁止 import |
| --- | --- |
| `core` / `domain` | `package:flutter/`, `dart:ui`, `package:sweph/` |
| `application` | `material.dart` / `cupertino.dart` / `widgets.dart`, `package:sweph/` |
| `presentation` | `package:sweph/` |
| `domain` | 加えて `infrastructure/` と `presentation/` への相対 import も禁止 |

`package:sweph` を import してよいのは `lib/infrastructure/ephemeris` 配下だけ、という
別のテストも併走している。**`lib/` に新しい第 1 階層ディレクトリを足したら、
このテストの `_forbiddenImports` も更新する。**

### なぜここまでやるか

開発機で実エンジンを動かせないため、ドメインのロジックは「エンジン抜きでテストできる」
状態を保つ必要がある。`domain` に `package:sweph` が 1 本でも混じると、
ホスト側テストが一斉に動かなくなる。層境界は好みの問題ではなくテスト戦略の前提条件。

---

## 5. 起動から画面が出るまで

[lib/main.dart](../lib/main.dart) から順に追うとこうなる。

1. `WidgetsFlutterBinding.ensureInitialized()`
2. `TimeZoneService.ensureInitialized()` — tzdata の読み込み。**同期**。
   出生地タイムゾーンの解決に必須なので起動時に済ませる
3. `ProviderScope` で Riverpod のコンテナを張り、`MaterialApp`（Material 3・ダーク）を起動
4. [`HomeShell`](../lib/presentation/shell/home_shell.dart) が
   チャート／一覧／設定の 3 タブを `IndexedStack` で持つ。
   `IndexedStack` はタブを切り替えてもページの状態を保持する。
   「表示していないから捨てる」を避けるための選択
5. `HomeShell` が `restoreSavedStateProvider` を watch し、
   保存済みの出生情報と表示設定を provider へ読み戻す（→ 8 章）
6. チャート画面が `natalChartProvider` を watch し、
   `AsyncValue` の loading / error / data をそのまま UI に出す。
   出生情報が未設定なら `null` が返り、エラーではなく案内を表示する

ネイタル／トランジット／プログレスは**別機能ではなくチャート種別の切替**として扱うので、
Bottom Navigation には出さず、チャート画面の内部で切り替える。

### 計算エンジンの初期化タイミングに注意

`SwephEphemerisGateway.initialize()` を呼ぶのは
[`ephemerisInitializationProvider`](../lib/application/ephemeris_providers.dart) だけ。
現状この provider を watch しているのは設定タブの診断カード
（[placeholder_pages.dart](../lib/presentation/shell/placeholder_pages.dart)）であり、
`natalChartProvider` は初期化の完了を待っていない。
`position()` / `houses()` は未初期化なら `EphemerisException` を投げるため、
エンジン呼び出し前の初期化保証は起動経路の配線に依存している。

---

## 6. 基盤と計算エンジン接続

### 6.1 時刻（`lib/core/`）

- `TimeZoneService.resolve(zoneId, localWallClock)` が壁時計時刻を UTC にする。
  端末のローカルタイムゾーンや固定オフセットは**使わない**。
  1948〜1951 年の日本の夏時間のような歴史的オフセットも tzdata が解決する
- 結果の `ResolvedInstant` は UTC・オフセット・略称に加えて `isAmbiguous` を持つ。
  DST 切替で「存在しない時刻」「2 回存在する時刻」になる場合の警告用。自動補正はしない
- `JulianDay` は UT 基準のユリウス日の値オブジェクト。
  **計算エンジンへ渡す時刻は必ずこの型を経由し、`DateTime` を直接渡さない**

### 6.2 角度（[lib/core/angle.dart](../lib/core/angle.dart)）

占星術の意味を持たない純粋な数学関数だけを置く。
`normalizeDegrees` / `normalizeSignedDegrees` / `separationDegrees` /
`signedDifferenceDegrees` と、表示専用の `Dms`。

0°/360° 境界は倍精度の丸めで壊れやすいので、正規化関数が明示的にガードしている。
**サイン判定やアスペクト判定は丸める前の `double` で行う**（丸めてから判定すると 1 サインずれる）。

### 6.3 エンジンへのポート（`EphemerisGateway`）

[lib/domain/ephemeris/ephemeris_gateway.dart](../lib/domain/ephemeris/ephemeris_gateway.dart)
がドメイン側で定義する抽象インターフェース。`initialize` / `engineInfo` /
`position` / `positions` / `houses` だけを公開し、Swiss Ephemeris 固有の型・定数・例外は
一切漏らさない。失敗時の例外は `EphemerisException` に統一し、原因を `cause` に保持する。

これがあるおかげで、テストはエンジンをテストダブルへ差し替えられる（→ 9 章）。

### 6.4 唯一の実装（`SwephEphemerisGateway`）

[lib/infrastructure/ephemeris/sweph_ephemeris_gateway.dart](../lib/infrastructure/ephemeris/sweph_ephemeris_gateway.dart)。
`HeavenlyBody` / `Hsys` / `SwephFlag` といった sweph の型はこのファイルの外に出ない。

押さえておくべき実装上の事情が 3 つある。

1. **天体暦ファイルは一度ファイルシステムへ書き出す。**
   `sweph` はアセットから読んだ `.se1` を書き出してから Swiss Ephemeris に読ませる。
   既定の書き出し先は相対パスで、Android ではプロセスのカレントディレクトリが
   読み取り専用の `/` になり失敗するため、`getApplicationSupportDirectory()` 配下を明示する
2. **`swe_houses_ex` の `cusps` は 1 始まり**（`cusps[0]` は未使用）。
   `EphemerisHouses.cusps` に詰め替えるとき 0 始まりへシフトする。
   `ascmc` の添字（ASC=0, MC=1, ARMC=2, Vertex=3, Equatorial ASC=4）は
   Swiss Ephemeris の定義に基づく固定値
3. **読み込み失敗は黙って劣化する。**
   天体暦ファイルが読めないと Swiss Ephemeris は Moshier 解析近似へ自動フォールバックし、
   主要天体はそれらしい値を返し続けるが**小惑星とキロンだけが計算不能**になる。
   これを見逃さないため、実機プローブが小惑星の計算成功を明示的に検証している

使う天体暦ファイルはパッケージ同梱のもの（西暦 1800〜2400 年）。
`sepl_18.se1`（主要惑星）/ `semo_18.se1`（月・オスキュレーティング Lilith）/
`seas_18.se1`（キロンと小惑星）/ `seleapsec.txt`。

### 6.5 流派が分かれる事項は enum と設定で切り替える

ハウス方式・ノード方式（ミーン／トゥルー）・Lilith 方式・Part of Fortune の式・
アスペクト重複の扱いなどは、どれか一つを正解として固定せず
`lib/domain/settings/` の enum と `CalculationSettings` で切り替える。
既定値はあるが、構造としては常に選択可能。

**計算方式を変えると結果の数値が変わる**ので、AI 出力には方式を必ず同梱する
（[ai-export-spec.md](ai-export-spec.md)）。

### 6.6 ドメインの計算（`lib/domain/calculation/`）

| クラス | 責務 |
| --- | --- |
| `HouseCalculator` | エンジンのカスプ配列を `HouseCusp` へ移し替え、在室ハウスを判定する |
| `PointCalculator` | 設定から問い合わせ先を決め、導出点（DSC・IC・South Node・Anti-Vertex・Part of Fortune）を算出する |
| `AspectCalculator` | 同一チャート内／チャート間のアスペクト |
| `AspectOverlapResolver` | 同一ペアに複数成立した種別を「主」と「候補」にまとめる |
| `NatalChartCalculator` | 時刻解決からエンジン問い合わせ、`HoroscopeChart` の組み立てまで |

この層の設計原則で、コードを読む前に知っておくと混乱しないもの。

- **在室ハウス判定を素朴な大小比較で書かない。** 0°/360° をまたぐハウスが必ず存在するため、
  カスプからの「進行方向の距離」で判定する
- **成立した候補を捨てない。** 120° は Trine でもあり Trinovile でもある。
  どれを主として見せるかは重複解決ポリシーの仕事で、計算段階では落とさない
- **既定で表示しないものも計算する。** 感受点どうしのアスペクトを省くのはフィルタの役目
- **エンジン固有の型・定数・例外をこの層に出さない。** `EphemerisGateway` が境界

---

## 7. 状態管理

[lib/application/chart_providers.dart](../lib/application/chart_providers.dart) の構成が
そのままこのプロジェクトの中心的な制約を表している。

```
入力（出生情報・計算設定）
  └─ natalChartProvider          … 計算結果。ここだけがエンジンを呼ぶ
       ├─ visiblePointsProvider  … 表示フィルタを掛けたビュー
       └─ visibleAspectsProvider … アスペクトフィルタを掛けたビュー
            └─ selectedPointAspectsProvider … 選択中の点に関係するものだけ

表示状態（チャート種別・表示フィルタ・アスペクトフィルタ・選択中の点）
  └─ 上のビューだけが依存する。natalChartProvider からは依存されない
```

**`natalChartProvider` は表示系の provider を一切 watch しない。**
だから表示フィルタを変えても再計算されず、計算結果が破棄されることもない。
`ref.watch` の向きがそのまま「何を変えたら何が再計算されるか」になっているので、
provider を足すときはこの向きを壊さないこと。

`selectedChartPointProvider` は**表示制御にのみ**使い、計算データを書き換えない。

分離すべき状態の一覧（8 分類）と「変更時に再計算するか」の表は
[domain-model.md の「分離する状態」](domain-model.md#分離する状態8-分類) にある。
**表示フィルタと AI 出力設定は別の状態**で、円にメジャーだけ出していても
AI 出力にはマイナーを含められる必要がある。

---

## 8. 永続化

バックエンドを持たないので、保存は端末内の JSON ファイル。

| ポート（`domain/storage/`） | 実装（`infrastructure/storage/`） | ファイル |
| --- | --- | --- |
| `BirthDataRepository` | `FileBirthDataRepository` | `birth_data.json` |
| `DisplaySettingsRepository` | `FileDisplaySettingsRepository` | `display_settings.json` |

設計上の要点。

- **保存先ディレクトリは外から渡す。** repository 自体は `path_provider` に依存しないので、
  テストでは一時ディレクトリを渡せる。`getApplicationSupportDirectory()` を呼ぶのは
  [storage_providers.dart](../lib/application/storage_providers.dart) だけ
- **JSON 変換はドメインに持ち込まない。** `BirthDataMapper` が担う。
  保存形式は AI 出力形式とは**別物**で、保存には入力した値だけを残す。
  UTC やユリウス日のような導出値は読み込み後に計算し直す
- **出生時刻はオフセットを付けずに保存する**（`1994-02-04T20:01:00`）。
  壁時計時刻であることが保存形式の一部。読み込んだ値が `isUtc` なら例外にする
- **`schemaVersion` を持つ。** 現在はどちらも `1`
- **書き込みは一時ファイル経由で `rename`。** 途中で落ちても元のファイルを壊さない
- **壊れたときの扱いを 2 つで意図的に違えている。**
  表示設定は読めなければ既定値へ落として起動を続ける（表示設定が読めないことは
  アプリが使えない理由にならない）。出生情報は例外にする（黙って既定値にすると
  入力した出生情報が消えたように見える）
- **知らない内部 ID は黙って捨てる。** 将来 ID が増えた版で保存したファイルを
  古い版が読んでも、読める範囲で動く
- 出生情報は MVP では 1 件しか見せないが、**構造は最初からリスト**

表示設定は「毎回保存ボタンを押させない」要件なので、
`listenAndPersistDisplaySettings` が変更のたびに書き込む。保存に失敗しても表示は続ける。

---

## 9. テストの 2 層構成と外部照合

**ここが最も説明を要する部分。** 開発機で実エンジンが動かないことへの対処である。

### 9.1 ホスト側テスト（`flutter test`）— 数秒・常時実行

エンジンに依存しない部分をすべて検証する。エンジンが必要なロジックは
[test/support/](../test/support/) のテストダブル 2 種を使う。

| ダブル | 性質 | 用途 |
| --- | --- | --- |
| `SyntheticEphemerisGateway` | 任意の黄経を指定できる | 0°/360° 境界やオーブ境界を狙う |
| `RecordedEphemerisGateway` | 実機で採取した実測値を再生する。**fixture に無い問い合わせは近似せず例外** | 実測値に対する回帰検出 |

後者が例外を投げるのは設計である。値を捏造しないため。

### 9.2 実機プローブ（`flutter test integration_test/ephemeris_probe_test.dart`）

Android 実機かエミュレータの接続が必要。役割は 2 つ。

1. **エンジンの検証** — 天体暦が本当に読めているか、太陽の黄経速度が約 1°/日か、
   対向ハウスが 180° 離れているか等、**天文学的事実に基づく範囲検査**
2. **fixture の採取** — 出力の `FIXTURE_BEGIN` 〜 `FIXTURE_END` を
   [test/fixtures/reference_ephemeris.json](../test/fixtures/reference_ephemeris.json) に保存する。
   手順は `ephemeris-fixture` skill

**`test/fixtures/*.json` を手で書き換えてはいけない。** 実機プローブの出力のみを入れる。
テストを通すために編集するのは計算エラーの隠蔽と同じ。

### 9.3 外部ソースとの照合（`flutter test`）

1 と 2 だけでは**天体暦そのものの正しさを保証できない**。
fixture はエンジン自身の出力なので、初回採取時の誤りはそのまま固定される。
そこで外部ソース（astro.com / JPL Horizons 等）と一度目視照合し、
結果を [test/external/](../test/external/) に転記しておく。以後は
[external_agreement_test.dart](../test/verification/external_agreement_test.dart)
が毎回自動で再照合する。手順は [external-verification.md](external-verification.md)。

照合の際、以下は「計算方式の違い」であって誤差ではない。

- 視位置（apparent）か幾何学的位置か
- トロピカルかサイデリアルか
- Lilith の方式（ミーン／オスキュレーティング／補間）
- ノードの方式（トゥルー／ミーン）

照合の実施状況は [roadmap.md](roadmap.md) の「Phase をまたぐ未完了項目」にある。

### 9.4 期待値の種類で検証手段が変わる

| 期待値の種類 | 検証手段 | 例 |
| --- | --- | --- |
| 定義から導出できる | 手計算・別実装での検算 | ユリウス日、サイン境界、アスペクト角 |
| 権威あるデータへの問い合わせ | ソースの版を記録して照合 | タイムゾーン（IANA tzdata） |
| 純粋数学 | テストの実行そのもの | 角度の正規化、分離角 |
| **エンジンの出力** | **外部ソースとの照合が必須** | 天体の黄経、ハウスカスプ |

---

## 10. ビルドとプラットフォーム

### 対象

Android を第一対象とし、将来 iOS でも動く構成にする。
`ios/` は存在するが、プラットフォーム固有コードは書いていない。

### Android ビルドには NDK と CMake が必要

`sweph` が Swiss Ephemeris の C ソースを実際にコンパイルするため。

```bash
sdkmanager "ndk;28.2.13676358" "cmake;3.22.1"
```

**Gradle の自動インストールに任せてはいけない。** ダウンロードに失敗しても
延々とリトライし続ける（実測で 7 時間以上）。`sdkmanager` はレジューム非対応なので、
回線が不安定なら直接取得して配置する。手順は [README.md](../README.md)。

### Windows デスクトップビルドは対象外

Visual Studio の「C++ によるデスクトップ開発」ワークロードを導入しない方針。
**一時的な回避策ではなく確定した前提**で、9 章のテスト 2 層構成はこれに由来する。

### 検証コマンド

```bash
flutter analyze    # 警告ゼロを維持する
flutter test       # ホスト側テスト（数秒）
```

---

## 11. 内部 ID と表示名

- ドメインの enum は**英語の `id` 文字列だけ**を持つ。
  JSON キー・保存データ・内部 ID はすべて英語で固定
- 日本語表示名は
  [lib/presentation/l10n/astrology_labels.dart](../lib/presentation/l10n/astrology_labels.dart)
  にのみ置く。ドメインや application に日本語の表示文字列を書かない
- 表示言語を変えても保存データと AI 出力は変わらない
- UI に出る文字列は日本語。**ログ・例外メッセージは日本語でよい**（開発者が読むため）

---

## 12. 描画

ホロスコープ円は `CustomPainter` で描く。関係ファイルは `lib/presentation/chart/`。

| ファイル | 役割 |
| --- | --- |
| `chart_geometry.dart` | 黄経 → 画面角度の写像、円の各層の半径 |
| `horoscope_wheel_painter.dart` | 円・サイン・ハウス・感受点・アスペクト線の描画と配色 |
| `chart_symbols.dart` | Unicode の占星術記号と、記号が出ない端末向けの短い日本語表記 |
| `assets/fonts/` | 記号を単色で描くための同梱フォント（下記） |
| `point_labels.dart` | 感受点 → 日本語表示名の振り分け |
| `point_summary_sheet.dart` | 選択中の感受点のサイン・度数・ハウスと関連アスペクト |

**座標計算と色は presentation 層に置く。ドメインモデルに `toOffset()` や `color` を持たせない。**

画面上の向きは西洋占星術の慣習に合わせ、ASC を左（9 時方向）、黄経が増える向きを
反時計回りにする。Flutter のキャンバスは y が下向きで角度が時計回りに増えるため、
`chart_geometry.dart` が角度を減らす向きに写している。

配色・情報密度・半径配分は実機で見てから調整する前提の素案値。

### 記号フォントを同梱している

♈〜♓（12 サイン）と ♀ ♂ は Unicode の既定が**絵文字表示**のため、端末のフォントに
任せると色付きのバッジになり、単色の ☿ ♄ ♃ と混ざる。Android の実機で確認した。
iOS でも同じ符号位置なので同様になる。

対処として **Noto Sans Symbols**（SIL OFL、145KB）を `assets/fonts/` に同梱し、
`chart_symbols.dart` の `symbolFontFamily` で明示的に当てている。
異体字セレクタ U+FE0E と、端末フォント名を並べた `fontFamilyFallback` は
どちらも効かなかった。

太陽 ☉・⊗（Part of Fortune）・℞（逆行）は同梱フォントに無いが、どれも絵文字表示が
既定ではない符号位置なので端末の既定フォントが単色で描く。この 3 字のために
Noto Sans Symbols 2（656KB）を積むのは割に合わないので外してある。

**アセットの宣言が外れると黙って絵文字へ戻る。** 実機を見るまで気づけないので、
[symbol_font_test.dart](../test/presentation/symbol_font_test.dart) が
フォントの存在・`pubspec.yaml` の宣言・cmap に必要な字形があることを検査する。
SIL OFL は再配布時にライセンス全文の添付を求めるので `OFL.txt` も同梱し、
その存在も検査している。

### 情報量と露出は別の問題

情報量は多くてよいが、常に全情報を画面へ露出させない。
「必要な情報を必要なときに掘り下げられる」導線を優先する。
天体をタップする → 関連アスペクトだけを見る → 詳細を開く、を短い手数で行えるようにする。

---

## 13. 自動で走るフック

[.claude/settings.json](../.claude/settings.json) で強制されている。忘れても機械的に止まる。

| タイミング | 内容 |
| --- | --- |
| Dart ファイルの編集後 | `flutter analyze` が走り、問題があれば差し戻される |
| 応答を終える前 | `flutter test` が走り、失敗があれば差し戻される |
| 記録済み天体暦データへの書き込み前 | 拒否される |

Markdown や JSON の編集では analyze は走らない。

**フックが落ちたときの対処は「テストや解析を緩める」ではなく「原因を直す」。**
オーブや許容誤差を広げる、期待値を実測に合わせる、`skip` を付ける、
層境界テストの禁止リストから項目を外す — これらは理由を説明して承認を得てから行う。

---

## 14. どこに何が書いてあるか

| 知りたいこと | 読む場所 |
| --- | --- |
| 現在地・次にやること | [roadmap.md](roadmap.md) **（進捗の唯一の記録）** |
| 開発の進め方・絶対に守ること | [CLAUDE.md](../CLAUDE.md) |
| 占星術・UI 上の判断の経緯 | [decisions.md](decisions.md) |
| ドメインモデルの型と計算責務 | [domain-model.md](domain-model.md) |
| 天文計算まわりの詳細 | [calculation-spec.md](calculation-spec.md) |
| AI 出力の JSON スキーマと日本語テキスト形式 | [ai-export-spec.md](ai-export-spec.md) |
| 外部照合の手順 | [external-verification.md](external-verification.md) |
| アスペクト角・オーブ既定値・感受点の式 | `astrology-reference` skill **（数値の唯一の出どころ）** |
| fixture の採取手順 | `ephemeris-fixture` skill |
| ビルド環境のつまずき | [README.md](../README.md) |
