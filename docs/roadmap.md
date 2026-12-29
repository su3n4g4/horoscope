# 実装ロードマップ

Phase 構成と現在地。**このファイルが進捗の唯一の記録**で、他の場所に現在地を書かない。

Phase の内容は初回要件定義に基づく。Phase 0 だけは後から追加した前段階
（要件定義の Phase 1 から「構成・エンジン接続・テスト基盤」を切り出したもの）。

関連ドキュメント:

| ファイル | 内容 |
| --- | --- |
| [architecture.md](architecture.md) | 技術構成（層・状態管理・永続化・描画・ビルド・テストの置き場） |
| [domain-model.md](domain-model.md) | ドメインモデル・計算責務・状態管理の設計 |
| [ai-export-spec.md](ai-export-spec.md) | AI 出力の JSON スキーマ |
| [decisions.md](decisions.md) | 占星術・UI 上の判断と、その回答記録（**`D-01`〜`D-20` 回答済み・`D-21` 未回答**） |
| [calculation-spec.md](calculation-spec.md) | 算出の詳細（時刻・Swiss Ephemeris・天体・ハウス）と検証体制 |
| [external-verification.md](external-verification.md) | 外部ソースとの照合手順 |
| `astrology-reference` skill | アスペクト角・オーブ既定値・感受点の式（**数値の唯一の出どころ**） |

---

## 進捗

| Phase | 内容 | 状態 |
| --- | --- | --- |
| [0](#phase-0-ハーネス) | ハーネス（構成・エンジン接続・テスト基盤） | **完了** |
| [1](#phase-1-ネイタルの土台) | ネイタルの土台（ドメインモデル・主要10天体・アングル） | **完了** |
| [2](#phase-2-感受点と小惑星) | 感受点と小惑星 | **完了** |
| [3](#phase-3-アスペクト) | アスペクト | **完了** |
| [4](#phase-4-ネイタル-ui) | ネイタル UI（チャート円・タップ・フィルタ） | **完了** |
| [5](#phase-5-トランジット) | トランジット | **完了**（実機確認は未実施） |
| [6](#phase-6-セカンダリープログレス) | セカンダリー・プログレス | **完了**（実測で検証済み。画面の実機確認は未実施） |
| [7](#phase-7-一覧画面) | 一覧画面と詳細 | **完了**（実機確認は未実施） |
| [8](#phase-8-ai-出力) | AI 出力 | **完了**（ダウンロードへの保存は実機確認が必要） |
| [9](#phase-9-web-対応候補) | Web 対応（**候補。初回要件に無い**） | 未着手 |

### Phase をまたぐ未完了項目

| 項目 | 状態 | 備考 |
| --- | --- | --- |
| 基準チャートの差し替え | **完了**（2026-10-06） | 1994-02-04 20:01 JST / 仙台（38n15, 140e53）。プローブ・fixture・host 側テストすべて更新済み。natal JD = 2449387.959027778 |
| 外部ソースとの照合（swephBased） | **実施済み**（2026-10-06） | astro.com と 天体 18/20・アングル 2/3 が 1′ 以内で一致。以後 `flutter test` が毎回自動で再照合する |
| 外部照合の残り | 未照合 2 天体 + Vertex | `osculatingLilith` / `interpolatedLilith` と `vertex` は astro.com の出力に含まれていなかった。[test/external/astro_com_reference.json](../test/external/astro_com_reference.json) に行を足すだけで照合対象になる |
| 在室ハウスの外部照合 | **未実施（データは入手済み）** | astro.com のデータ書には天体ごとの「室」列があり、18 天体ぶんの在室ハウスを照合できる。`HouseCalculator` の外部検証になる。実施には [external_reference.dart](../test/support/external_reference.dart) の observation に `house` を足す必要がある（ハーネス変更） |
| 独立系統との照合（JPL Horizons 等） | **未実施** | astro.com は Swiss Ephemeris 自体を使うため、**天体暦そのものの検証にはならない**。太陽・月・冥王星だけでも裏取りする価値がある。手順は [external-verification.md](external-verification.md) |
| DST 曖昧時刻の警告表示 | **完了**（2026-10-11） | 入力画面とチャート画面の両方に出す。自動補正はせず、採ったオフセットを表示する |
| 出生地の入力の負担 | **完了**（2026-10-11） | `D-11` を (a) 手入力から (b) オフライン一覧へ変更。GeoNames（CC BY 4.0）から 2,169 件・251KB を同梱し（日本は県庁所在地と人口 20 万以上の 138 件）、日本語・英語・読み仮名で引ける。一覧に無い地点は従来どおり手入力できる。データの作り直しは [tool/build_place_dataset.dart](../tool/build_place_dataset.dart) |
| アスペクト一覧の対象天体 | **完了**（2026-10-11） | 一覧に円の非表示天体のアスペクトが混ざって読みづらかったので、既定を円の表示天体に揃えた（`D-20`）。「円に表示中の天体だけ」を切れば全件に戻る。アスペクト種別のフィルタは従来どおり円と別 |
| release ビルド | **通ることを確認**（2026-10-11） | 以前は `assembleRelease` が失敗していたが再現しなくなった（原因は未特定。NDK / CMake の取得が途中だった可能性が高い）。`app-release.apk` 54.0MB、`--split-per-abi` なら arm64-v8a 単体 20.1MB（debug は 145.2MB）。内訳は 3 ABI ぶんの `libflutter.so` + `libapp.so` で、天体暦 `*.se1` は 2.0MB。**release での実機動作と天体位置の再照合は未実施** |
| `HoroscopeChart` にアスペクトを載せる | **完了**（2026-10-10） | `aspects` / `crossChartAspects` を保持し、`NatalChartCalculator` が組み立て後に計算して詰め直す。振り分け（同一チャート内とクロスチャート）は構築時に検証する |

---

## 全 Phase 共通の完了条件

```bash
flutter analyze    # 警告ゼロ
flutter test       # 全通過
```

これは `.claude/hooks/` が機械的に強制している。加えて各 Phase 固有の完了条件を満たすこと。

---

## Phase 0: ハーネス

**完了。** 成果物:

- `lib/core/` — [angle.dart](../lib/core/angle.dart) / [julian_day.dart](../lib/core/julian_day.dart) / [time_zone.dart](../lib/core/time_zone.dart)
- [`EphemerisGateway`](../lib/domain/ephemeris/ephemeris_gateway.dart)（ポート）、[`EphemerisBody`](../lib/domain/ephemeris/ephemeris_body.dart)、[`HouseSystem`](../lib/domain/settings/house_system.dart)
- [`SwephEphemerisGateway`](../lib/infrastructure/ephemeris/sweph_ephemeris_gateway.dart)（唯一の実装）
- テストダブル 2 種 — [`SyntheticEphemerisGateway`](../test/support/synthetic_ephemeris_gateway.dart) / [`RecordedEphemerisGateway`](../test/support/recorded_ephemeris_gateway.dart)
- [層境界テスト](../test/architecture/layer_boundaries_test.dart)、[実機プローブ](../integration_test/ephemeris_probe_test.dart)、[fixture](../test/fixtures/reference_ephemeris.json)
- 外部照合の枠組み（[test/external/](../test/external/) + [external_agreement_test.dart](../test/verification/external_agreement_test.dart)）
- Bottom Navigation 3 タブとプレースホルダ画面

---

## Phase 1: ネイタルの土台

占星術ドメインモデルを起こし、ネイタルの主要 10 天体とアングルを計算できるようにする。
UI はまだ作らない。

### 先行

Phase 0

### タスク

- [x] `ZodiacSign` — サイン enum（内部 ID・黄経範囲・サイン判定）
- [x] `BirthData` — 名前・生年月日時・出生地・緯度経度・IANA タイムゾーン
- [x] `ChartType` — `natal` / `transit` / `progressed`
- [x] `ChartPointRef` — チャート種別 + 感受点 ID の参照（クロスチャート用）
- [x] `ChartPoint` 系の sealed class と `PlanetPosition` / `AnglePosition`
- [x] `HouseCusp` と `HouseCalculator`（在室ハウス判定。0°/360° 跨ぎを含む）
- [x] `HoroscopeChart`（ネイタル分のみ）
- [x] DSC / IC の導出（ASC / MC から +180°）
- [x] `NatalChartCalculator`
- [x] 上記の Unit Test

設計の詳細は [domain-model.md](domain-model.md)。

### 完了条件

- `RecordedEphemerisGateway` で基準チャートのネイタルを組み立てられる
- サイン判定が丸め前の `double` で行われている（丸めてから判定すると 1 サインずれる）
- 在室ハウス判定が 0°/360° を跨ぐハウスで正しい
- 期待されるテスト: `test/domain/zodiac_sign_test.dart` / `test/domain/house_calculator_test.dart` / `test/domain/natal_chart_calculator_test.dart`

### 要判断

[decisions.md](decisions.md) の `D-01` `D-02` `D-03` `D-18`（すべて回答済み）

---

## Phase 2: 感受点と小惑星

### 先行

Phase 1

### タスク

- [x] `LunarNodeType` / `LilithType` / `PartOfFortuneFormula` の設定 enum
- [x] `LunarNodePosition`（North / South。South は選択した North の +180°）
- [x] `LilithPosition`（Mean / Osculating の切替。使用方式を保持する）
- [x] `AnglePosition` に Vertex / Anti-Vertex を追加
- [x] `PartOfFortunePosition` と昼夜判定（使用した昼夜フラグを保持する）
- [x] `AsteroidType` と `AsteroidPosition`（Ceres / Pallas / Juno / Vesta）
- [x] Chiron
- [x] `PointCalculator`
- [x] 上記の Unit Test

### 完了条件

- Node / Lilith の方式を切り替えると結果が変わり、どちらを使ったかが保持される
- Part of Fortune の昼式・夜式・固定式がそれぞれ検証されている
- 昼夜の境界（太陽が ASC / DSC 近傍）の挙動がテストで固定されている
- 期待されるテスト: `test/domain/point_calculator_test.dart` / `test/domain/part_of_fortune_test.dart`

### 要判断

`D-04` `D-05`

---

## Phase 3: アスペクト

### 先行

Phase 2

### タスク

- [x] `AspectType` / `AspectCategory` / `AspectDefinition`
      — 定義は `AspectType` の enum 自身が持つ（別クラスを立てなかった）
- [x] メジャー 5 種・マイナー 4 種・5H 4 種・7H 3 種・9H 4 種の定義
- [x] `OrbProfile`（Natal / Transit / Progression で別プロファイル）
- [x] `Aspect` / `CrossChartAspect`
      — 1 つの `Aspect` に統合し `isCrossChart` で判別（理由は domain-model.md）
- [x] `AspectCalculator` / `CrossChartAspectCalculator`
- [x] `AspectFilter`（カテゴリ単位・個別 AspectType 単位）
- [x] 重複解決ポリシー（Trine と Trinovile が同角度）
- [x] 導出関係ペアの除外（ASC-DSC / MC-IC / NN-SN / Vertex-AntiVertex）
- [x] 上記の Unit Test

**角度とオーブ既定値は `astrology-reference` skill から取る。記憶から書かない。**
7 ハーモニックは `360.0 / 7.0` のように除算式で書き、リテラルにしない。

### 完了条件

- オーブ境界が `<=` で含まれ、境界値がテストで固定されている
- 0°/360° 跨ぎの分離角が正しい
- 同一ペアに複数アスペクトが成立したとき、候補を破棄せず保持している
- 7H の角度がリテラルでなく除算式になっている（`grep` で確認可能）
- 期待されるテスト: `test/domain/aspect_calculator_test.dart` / `test/domain/orb_profile_test.dart` / `test/domain/aspect_filter_overlap_test.dart`（フィルタと重複解決を 1 ファイルにまとめた） / `test/domain/aspect_definition_test.dart` / `test/domain/aspect_test.dart`

### 要判断

`D-06` `D-07` `D-08`

### この Phase の終わりに

**外部ソースとの照合を 1 回実施する**（まだ未実施の場合）。
ここまでで天体位置・ハウス・アスペクトが揃い、優先順位 1〜3 位の検証対象が出揃う。

---

## Phase 4: ネイタル UI

### 先行

Phase 3

### タスク

- [x] チャート画面のチャート種別切替（Segmented Control）
- [x] ホロスコープ円の描画（`CustomPainter`）— 12 サイン・12 ハウス・アングル・天体・アスペクト線
      — 記号フォントを同梱して絵文字化を解消済み。**天体が密集する領域の重なりは調整途中**
- [x] `selectedChartPoint`（表示状態。計算データを書き換えない）
      — provider と関連アスペクトの絞り込みまで。タップ操作は下の項目
- [x] 天体・感受点のタップと関連アスペクト強調、空白タップで選択解除
      — 選択外を淡くし、関連アスペクト線だけを残す。空白タップで解除
- [x] 表示フィルタ（Bottom Sheet。即時反映、保存ボタン不要）
- [x] アスペクト Bottom Sheet（カテゴリフィルタ付き）
      — 一覧のフィルタは円の線とは別の状態。既定は全カテゴリ、並びはカテゴリ順 → オーブ順（D-19）
- [x] アスペクト詳細表示
      — 種別の定義値・角度の内訳・両端の位置・同一ペアの他候補（D-06）。**解釈は出さない**
- [x] 表示設定のローカル保存
- [x] 出生情報の入力・編集画面と永続化
- [x] DST 曖昧時刻の警告表示
      — 入力画面とチャート画面の両方。**自動補正はせず**、採ったオフセットを出す
- [x] UI 状態の Widget Test
      — [chart_page_test.dart](../test/presentation/chart_page_test.dart)

**描画ロジックはドメインへ持ち込まない。** 座標計算と色は presentation 層。
ドメインモデルに `toOffset()` や `color` を持たせない。

**情報量は多くてよいが、常に全情報を画面へ露出させない。**
「必要な情報を必要なときに掘り下げられる」導線を優先する。

### 完了条件

- 表示フィルタを変えても計算結果が破棄されない（provider の分離をテストで確認）
- 選択状態の変更が計算データを変えない
- 期待されるテスト: `test/presentation/chart_selection_test.dart` / `test/presentation/display_filter_test.dart`
      — 実際の置き場は `test/application/chart_providers_test.dart` /
      `test/application/display_settings_flow_test.dart` /
      `test/application/aspect_list_test.dart`（分離は application 層の provider で検証している）
      と `test/presentation/chart_page_test.dart`（画面側の状態の出入り）

**満たした**（2026-10-11）。実機でも円・表示フィルタ・アスペクト一覧・
詳細・選択強調を確認した。

### 要判断

`D-09` `D-10` `D-11` `D-19`

### 追加: ネイタル分析パネル（D-29〜D-31）

Phase 4 の UI 改善として追加（2026-12-28）。仕様は [docs/ui/](ui/ui-implementation-plan.md)。
天文計算・JSON 出力・保存形式は変更しない。

- [x] 1. パネルの枠 — 円の下に 4 タブ、拡大中だけ円を隠す、選択要約を維持
      — 戻る操作は詳細 → パネル縮小の順。縦が足りない画面（320〜412dp × 480dp、文字 1.5〜2 倍）では
      円・要約・パネルを縦スクロールで並べる。下部の操作列は狭い幅で折り返す
- [x] 2. 天体表とアスペクトの対角マトリクス — `ChartPointRef` で照合、既存の詳細を開く
      — 同一ペアは 1 マス（重複候補は「+N」と詳細で確認）。カテゴリ切替は円の条件だけを変える
- [x] 3. 12 室の支配星表 — 伝統式／現代式、飛び先から天体を選んでアスペクトへ
      — 支配方式は保存しない表示状態。位置が無い支配星は「未取得」
- [x] 4. 二区分・三区分・四区分 — 12 点を各 1 点、フィルタ前の計算結果で集計
      — 円で非表示の天体も選べ、要約に「円では非表示」と出す
- [x] 5. 既存機能の回帰確認 — 未設定・DST 警告・二重円・日付移動・一覧・JSON 出力
      — 既存の Widget Test が全通過。選択・タブ・拡大・支配方式の操作でネイタルを再計算しないことを確認
      — テスト: [analysis_panel_test.dart](../test/presentation/analysis_panel_test.dart) /
      [chart_analysis_test.dart](../test/domain/chart_analysis_test.dart)

- [x] 6. 実機確認を受けた配置の見直し（D-29 の補足）— 要約を 2 段に固定し、パネルを引き上げシートへ。
      区分表のセルの高さをそろえ、タブを替えたら先頭から表示する

**チャート・一覧・設定の改修（D-29 の役割分担確定、D-32）** — 範囲は [ui-scope.md](ui/ui-scope.md)、見本は [C 案](ui/chart-C.html)

- [x] 7. チャートのパネルを 3 タブ（アスペクト・天体詳細・ハウス詳細）に再編。要約 2 段と 3 段シートは維持
- [x] 8. アスペクトタブを選択点の関連行とカテゴリに、天体詳細を 1 点の精密値に。円で非表示の点は詳細シートを開く
      — 円で別の点を押すとアスペクトタブへ。カテゴリのチップは横スクロールの 1 行
- [x] 9. ハウス詳細（主語付き、同室の天体を選んでもタブと位置を維持、支配星の在室先へ移動）と円の室の強調
      — 別の室へ移ったら先頭から表示。支配方式は一覧と共有（保存しない）
- [x] 10. 一覧を 4 タブ（天体の比較・アスペクトの行⇔マトリクス・12 室の折りたたみ・区分）に
      — カテゴリの絞り込みは一覧だけ。マトリクスと区分はネイタルだけ。二重円の種別のハウスは従来の詳細シート（U-04）
- [x] 11. 設定を出生情報 → 表示設定 → アプリ情報（計算エンジン・ライセンス）の順に。表示設定から表示フィルタを開く
- [x] 12. 維持 17 件の回帰確認と 360dp 幅の確認
      — 既存の Widget Test が全通過。320・360・412dp と文字拡大ではみ出さないことを確認
      — テスト: [analysis_panel_test.dart](../test/presentation/analysis_panel_test.dart) /
      [list_page_test.dart](../test/presentation/list_page_test.dart) /
      [settings_page_test.dart](../test/presentation/settings_page_test.dart)

- [x] 13. 実機確認を受けた調整（D-32 の補足）— 陰陽と区分表のセルの記号を横に並べる。一覧の室の中を
      カスプ・支配星・在室天体に分ける。一覧のアスペクトは感受点どうしを初期は隠す。表示設定をチップにまとめる。
      チャート下部を「表示」「AIへ出力」の 2 つにし、出力範囲はメニューの中へ、アスペクト一覧シートは二重円だけ

- [x] 14. 二重円への分析シート（D-32 の補足 2）— トランジット・プログレスでも 3 タブのシートと外側の点の選択。
      一覧の室の折りたたみ・ネイタル × その種別のマトリクス・その種別の区分

- [x] 15. 表示の入口と一覧の絞り込みを揃える（D-32 の補足 3）— アスペクト一覧シートの廃止。一覧の天体・アスペクトを
      既定で表示設定に合わせ、「全件」へ切り替えられる。ハウスの在室天体も同じ（チャートのハウス詳細も表示設定で絞る）

**実機は未確認**（2026-12-29 時点。7〜12 は起動と 2 タブの表示だけ確認）: 各タブ・拡大と復帰・支配方式の切替の操作感、
同室の切替・支配星への移動・一覧の室の展開と復帰、
□ △ ∠（アスペクト記号のうち同梱フォントに無い 3 字）の端末フォントでの見た目、
TalkBack の読み上げ、端末の戻る操作。マトリクスのマスは 40dp で 48dp を下回るため、
同じ操作を関連一覧（48dp の行）でも行える。

完了条件: 上の受け入れ条件（[実装計画](ui/ui-implementation-plan.md)）を満たし、
`flutter analyze` 警告ゼロ・`flutter test` 全通過。実機確認の有無は別に記録する。

---

## Phase 5: トランジット

### 先行

Phase 4

### タスク

- [x] `TransitChartCalculator`
- [x] 二重円描画（内側 Natal / 外側 Transit）
- [x] 対象日時の選択・前へ・次へ・現在日時へ戻る
- [x] 移動単位の選択（1時間 / 1日 / 1週間 / 1か月 / 1年）と前後ボタンへの反映
- [x] Natal × Transit クロスチャートアスペクト
- [x] Transit 天体タップ時のクロスアスペクト強調
- [x] 上記のテスト

クロスチャートアスペクトは `from` / `to` が**どちらのチャートに属するか**を必ず保持する。
色だけで区別せず、チャート種別をデータとして持つ。

### 完了条件

- 日時移動が移動単位に追従する
- クロスチャートアスペクトからチャート種別が失われない
- 期待されるテスト: `test/domain/cross_chart_aspect_test.dart` / `test/presentation/transit_navigation_test.dart`
      — 実際の置き場は `test/domain/transit_chart_calculator_test.dart`
      （組み立て・クロスチャートアスペクト・別人／種別の取り違えの拒否）/
      `test/domain/chart_aspects_test.dart`（同一チャート内とクロスの振り分けの検証）/
      `test/domain/date_step_test.dart`（移動単位の加算）/
      `test/application/transit_providers_test.dart`（対象日時と移動単位の状態）/
      `test/presentation/chart_page_test.dart`（日時操作と二重円の選択強調）

**満たした**（2026-10-14）。**ただし実機・release での二重円の目視確認は未実施。**

実機確認で「トランジットのハウスがひとつずれて見える」指摘があり、
**在室ハウスの番号の出どころが円の描画と食い違っていた**ことが分かった。
円のハウスは内側（ネイタル）のカスプだけを描いているのに、
番号はトランジット自身のカスプで判定していた。
`D-22` で「ネイタルのハウスで読む」と決め、在室判定をネイタルのカスプへ寄せた
（2026-10-15）。検証は `test/domain/transit_chart_calculator_test.dart` の
「在室ハウスの基準（D-22）」/ `test/domain/horoscope_chart_test.dart`
（基準の記録と検証）/ `test/presentation/chart_page_test.dart`
（要約が「ネイタルの第 N ハウス」と書く）。

### 要判断

`D-12` `D-22`

---

## Phase 6: セカンダリー・プログレス

### 先行

Phase 5

### タスク

- [x] `SecondaryProgressionCalculator` — progressed date の算出
- [x] 1 年の長さの方式（恒星年 / トロピカル年 / ユリウス年）を設定可能にする
      — `ProgressionYearLength`。`CalculationSettings` に持たせ、AI 出力にも出る
- [x] progressed date に対して改めてエンジンへ問い合わせる（近似式を使わない）
      — `ProgressedChartCalculator`。問い合わせた瞬間が progressed date と
      一致することをテストで固定してある
- [x] 二重円描画（内側 Natal / 外側 Progressed）
- [x] 対象日の操作（Transit と同じ操作体系）
      — 対象日時は種別で共有、移動単位だけ種別ごと（`D-25`、progressed は 1 年）
- [x] Progressed Date の詳細表示
      — 日付バーの下に「進行日時 …／恒星年」。対象日時とは別物なので常に出す
- [x] Natal × Progressed クロスチャートアスペクト
- [x] 上記のテスト

**Progressed Moon を近似式で処理しない。** progressed date を正確に求め、
その日時に対して Swiss Ephemeris で計算する。

### 完了条件

- progressed date が年長の方式によって変わり、使用した方式が出力に含まれる
- Progressed Moon がエンジン経由で計算されている（近似式が使われていない）
- 期待されるテスト: `test/domain/secondary_progression_test.dart`

**進捗**（2026-10-16）: progressed date の算出と年長の設定まで。
換算則は純粋な日時演算なのでエンジン不要で、
`test/domain/secondary_progression_test.dart` で検証済み（13 件）。

**進捗**（2026-10-17）: 計算側は終わり。残りは UI（二重円・日付操作・
progressed date の表示）。`D-24` で「進行天体はネイタルのハウスで読む」と
決めたので、`HoroscopeChart` は**自分自身のハウス分割を持たないチャート**を
許す形にした（`cusps` が空、`hasOwnHouses` が偽、`cuspOf` は `StateError`）。
progressed は主要 10 天体のみ・アングルなし（`D-14`）。

検証は `test/domain/secondary_progression_test.dart`（換算則 13 件）/
`test/domain/progressed_chart_calculator_test.dart`（組み立て 16 件）/
`test/domain/horoscope_chart_test.dart`（カスプを持たないチャート 6 件）。

**実機プローブ済み**（2026-10-18）。progressed date の瞬間を fixture へ追加し、
実測値での検証を `test/domain/progressed_chart_recorded_test.dart` に置いた
（9 件。月の黄経速度が実測値の範囲に収まることまで見るので、近似で
済ませていれば落ちる）。採取時の対象日時は**基準トランジットと同じ瞬間に
固定**してある（`reference.progressedTargetLocal`）。「現在」を使うと
採り直すたびに別の瞬間になり fixture が安定しない。

同じプローブで**既存の natal / transit の値も照合した。** 342 項目を
突き合わせて差は 0.0。記録は実機の Swiss Ephemeris 2.10.03 と一致している。

**AOT（profile）でも同じ結果**（2026-10-18）。`flutter drive --profile` で
同じプローブを走らせ、14 件すべて通過。照合表に出た黄経 12 件を記録と
突き合わせて不一致 0。残りは logcat が行を落として比較できていないだけで、
不一致ではない。完全な突き合わせが必要なら、プローブの出力を端末の
ファイルへ書いて `adb pull` する経路を足す。

`astrology-reference` skill と `D-13` の「年長の差は数十年で数時間・
月で 0.5°」という記述は桁が 2 つ違っていたので訂正した（2026-10-17）。
実際は 32 年の進行で 1.83 分・0.0165°。値そのものは skill の表のとおり。
**UI も完了**（2026-10-18）。トランジットと progressed は
**同じ導線**にした。円の外側の環・クロスチャートアスペクト・要約・一覧・
アスペクト詳細はすべて「重ねているチャート」として共通で扱う
（`lib/application/overlay_providers.dart`）。種別ごとに同じ provider を
2 組持つと片方だけ直す事故が起きるため。

検証は `test/presentation/chart_page_test.dart`（progressed の二重円・
進行日時の表示・移動単位・ネイタルのハウス表記・一覧の見出し・
アスペクト詳細で 6 件）。

**Phase 6 の完了条件は満たした。ただし実機・実測は未確認。**
progressed の実際の天体位置は fixture に無いため合成ゲートウェイでの
検証にとどまる（上記）。


### 要判断

`D-13` `D-14` `D-24` `D-25`

---

## Phase 7: 一覧画面

### 先行

Phase 4（Phase 5・6 と並行可能。ただし一覧にトランジット／プログレスを含めるなら後）

### タスク

- [x] 一覧画面の切替（天体 / ハウス / アスペクト）
- [x] 天体一覧（サイン・度分・ハウス・逆行表示）
- [x] 天体詳細（日本語名・サイン・度分秒・黄経・ハウス・逆行・関連アスペクト）
      — 黄緯・地心距離・黄経速度・方式（Node / Lilith / Part of Fortune の式と
      昼夜判定）も出す。円では読めない値を読む場所にする
- [x] ハウス一覧（12 カスプ）
- [x] ハウス詳細（カスプ・サイン・在室天体・在室感受点）
- [x] アスペクト詳細（理論角度・実角度・オーブ・分類・from・to）
      — Phase 4 の `AspectDetailSheet` を一覧からも開く

### 完了条件

- 逆行が明確に表示されている
- 期待されるテスト: `test/presentation/list_page_test.dart`

**満たした**（2026-10-18）。逆行は記号ではなく「逆行」の文字で出す。

一覧は**計算した全件**を並べる（円の表示フィルタもアスペクト一覧シートの
フィルタも掛けない）。絞って見るのは円の上の導線の役目で、
一覧は数値を確かめる場所。`D-15` のとおりタブは 3 つのままで、
天体タブを主要天体 / 感受点 / 小惑星のセクションで区切っている。

対象は**いま見ているチャート**（チャート画面と `selectedChartTypeProvider` を
共有）。ハウスタブは**番号の基準になっているカスプ**で並べる
（`D-22`・`D-24` によりトランジットと progressed はネイタルのカスプ）。
基準が違うときは画面にもそう書く。

### 要判断

`D-15`

---

## Phase 8: AI 出力

### 先行

Phase 3（Phase 5・6 が未了なら、その分の出力項目は後回しにできる）

### タスク

- [x] ~~日本語テキスト出力~~ — 実装したが不要と判断して削除した（`D-28`、2026-12-28）
- [x] JSON 出力
- [x] AI 出力範囲の選択（**表示フィルタとは独立した状態**）
      — シートで感受点グループ・小惑星・アスペクトのカテゴリ・個別種別・
      感受点どうしを切り替える。**保存はしない**（閉じると全件へ戻る）
- [x] クリップボードコピー
- [x] ローカル保存
      — `AiExportRepository` / `FileAiExportRepository`。保存先は他の保存物と
      同じディレクトリの下の `ai_exports/`、ファイル名は保存時刻（UTC）

スキーマは [ai-export-spec.md](ai-export-spec.md)。

Phase 6（プログレス）より先に着手した。Phase 8 の先行は Phase 3 なので
順序は飛ばしていない（Phase 6・7 はその後に完了させた）。
progressed も出力に入る（`charts` 配列と進行日時・年長）。

トップレベルは `charts` 配列（`D-23`）。クロスチャートアスペクトは
どの 1 枚にも属さないのでトップレベルへ出す。
`metadata.appVersion` は `lib/core/app_version.dart` の定数で、
`pubspec.yaml` とのずれは `test/core/app_version_test.dart` が止める。

### 完了条件

- 表示フィルタで非表示のアスペクトを AI 出力に含められる（逆も可）
- JSON キー・内部 ID に日本語が含まれない（テストで機械的に確認）
- 使用した計算方式（ハウス方式・Node・Lilith・Part of Fortune 式・年長）がすべて出力に含まれる
- 期待されるテスト: `test/application/json_export_test.dart`
      — JSON ぶんは `test/application/json_export_test.dart`（出力に入る枚数と
      表示フィルタからの独立）/ `test/domain/chart_json_encoder_test.dart`
      （スキーマと丸め）/ `test/presentation/chart_page_test.dart`
      （コピーの導線）

JSON ぶんは 3 条件すべて満たした（2026-10-15、年長だけは未実装のため null）。
**実機でのコピー動作を確認済み**（2026-10-16、debug ビルド）。
貼り付け先での中身の確認はまだなので、スキーマが実用に足るかは未検証。
**保存も満たした**（2026-10-23）。操作が 2 つ（コピー／保存）になったので、
操作列のボタンをメニューにした。

実装中に見つけた穴を直した。出力範囲から外した天体を
参照するアスペクトが残っていた（「位置が出力に無い点とのアスペクト」が
並び、受け取った側が相手の度数を知れない。`D-23` と同じ問題）。
判定は `AiExportScope.allowsAspect` に 1 つだけ置く。

保存の検証は
`test/infrastructure/file_ai_export_repository_test.dart`。
UI の配線は `test/presentation/chart_page_test.dart`（偽リポジトリで検証。
ウィジェットテストの擬似時間では `dart:io` の完了が進まないため）。

**保存先は端末のダウンロード**（`D-26`、2026-10-23）。MediaStore 経由で
書くのでファイル管理アプリから見え、権限の要求も要らない。
アプリのデータディレクトリへ置く形で作ったが、**それだと利用者が開けない**
ことが分かったので直した。書けない環境（API 28 以下・Android 以外）だけ
アプリ内へ落とし、どちらへ保存したかを画面に出す。

プラットフォーム実装が入った（`MainActivity.kt` の MethodChannel
`horoscope/downloads`）。**ホスト側テストではチャネルへ渡す内容と戻り値の
読み方までしか見られない**（`test/infrastructure/downloads_export_saver_test.dart`）。
MediaStore へ実際に書けるかは実機で確かめる。

出力はアプリの外へ出るので**他のアプリからも読める。** 出力には氏名・
出生日時・出生地が入る。送信も同期もしない点は変わらない。


**実機が出力したファイルを読んで直した**（2026-11-15）。端末側は個人プロファイル
（user 0）へ入れ直して確認した。`generatedAt` にオフセットが付き、
`utcDateTime` が往復の丸めを含まない値になることを
ダウンロードしたファイルで確かめた。

残っていた 1 件も直した（`D-27`、`schemaVersion` は `3`）。重ねたチャートが
**自前のカスプを `houses` と名乗っていた**ため、点の `house`（ネイタル基準、
`D-22`）と同じ番号が別のカスプを指していた。自前の分割は `ownHouses` へ分けた。

全件の出力は**ネイタルのみ 7.5 万文字 / トランジットを重ねて 27 万文字**
（fixture の基準チャートで実測。クロスチャートアスペクトが 348 件になるのが主因）。
そのままでは AI 側で読み落とされるため、出力範囲の選択を先に入れた（2026-10-16）。
範囲シートには**いまの出力サイズ**を出して、絞った効果が見えるようにしている。

### 要判断

`D-16` `D-17` `D-23` `D-26` `D-27` `D-28`

---

## Phase 9: Web 対応（候補）

**初回要件に含まれていない追加 Phase。** 着手するかどうかは未決で、
Phase 8 までの完了条件には影響しない。

2026-10-11 に実装の調査だけ行った結果をここに残す。コードは一切変更していない。

### 先行

Phase 8（Web 固有の作業に入る前に、Android 上で機能が揃っていること）

### 調査済みの前提

- `sweph: ^3.2.1` は Web をサポートする。非 Web は FFI、Web は
  `universal_ffi` 経由の WASM（パッケージ同梱の `assets/sweph.wasm`、484KB）。
  パッケージの `pubspec.yaml` に `web: pluginClass: Sweph` の宣言がある
- Web では `epheFilesPath` と `swe_set_ephe_path` が無効。天体暦は
  `Sweph.init(epheAssets:)` でメモリへ載せるのが唯一の供給経路。
  [sweph_ephemeris_gateway.dart](../lib/infrastructure/ephemeris/sweph_ephemeris_gateway.dart)
  は既にこの形で呼んでいるが、`getApplicationSupportDirectory()` が
  Web で失敗するため `kIsWeb` の分岐が必要
- `timezone` は純 Dart なので Web でも動く。地点データ・シンボルフォントも
  `rootBundle` 経由なのでそのまま使える
- `dart:io` に依存しているのは 3 ファイルのみ
  （[file_birth_data_repository.dart](../lib/infrastructure/storage/file_birth_data_repository.dart)、
  [file_display_settings_repository.dart](../lib/infrastructure/storage/file_display_settings_repository.dart)、
  [storage_providers.dart](../lib/application/storage_providers.dart)）。
  永続化はポート（`BirthDataRepository` / `DisplaySettingsRepository`）に
  なっていて JSON 変換も mapper に分離済みなので、実装を 1 つ足して
  provider で差し替えられる
- 初回ロード量の見積り: 天体暦 `*.se1` 2.0MB + `sweph.wasm` 484KB +
  `places.json` 251KB + シンボルフォント 145KB + CanvasKit ≒ 5MB

### タスク

- [ ] `D-21`（Web でのデータ保存方式と前提の扱い）の回答を得る
- [ ] 一般公開する場合、Swiss Ephemeris（AGPL-3.0）の条件を確認する
      （`D-21` の注記。手元で `flutter run -d chrome` するだけなら不要）
- [ ] `flutter create --platforms=web .` で `web/` を生成する
- [ ] `SwephEphemerisGateway` の初期化を `kIsWeb` で分岐する（`epheFilesPath` を渡さない）
- [ ] Web 用の永続化実装を足し、`storageDirectoryProvider` から `Directory` 依存を外す
- [ ] 層境界テストの `_forbiddenImports` に `core` / `domain` / `application` の
      `dart:io` 禁止を足す（Web で壊れる import を機械的に止める）
- [ ] Chrome 上で天体位置を `reference_ephemeris.json` と照合する
- [ ] 広い画面とマウス操作への UI 調整（現状はスマートフォン前提）

### 完了条件

- **Chrome 上の計算結果が `test/fixtures/reference_ephemeris.json` と
  Android 実機と同じ許容誤差で一致する。** sweph の CHANGELOG に
  「fixing int type to int32 for web compatibility」とあり、WASM 版は
  native と型の扱いが違う。**一致すると仮定してはいけない項目**
- 天体暦ファイルの読み込みに成功している（Moshier 近似へ落ちていない）。
  `EphemerisEngineInfo` の検証が Web でも通ること
- 出生情報・表示設定がブラウザを閉じても復元される
- `flutter analyze` 警告ゼロ、`flutter test` 全通過（ホスト側テストは Web 対応で壊れない）

### 要判断

`D-21`

### 副産物

Web で実エンジンが動くなら、`flutter drive -d chrome` + chromedriver で
**Android 実機なしに実エンジンを検証できる**経路が増える。
現在は Windows デスクトップビルドを対象外にしているため
（CLAUDE.md の「既知の環境上の制約」）、実エンジンの検証に接続デバイスが必要。
ただしこれは上の完了条件（Web の計算結果が実機と一致すること）が
確認できた後にしか成り立たない。**Web を実機の代わりの検証基盤として
先に信用してはいけない。**

---

## ループ運用

ループで回す場合の手順。**1 イテレーション = 1 タスク**（上のチェックボックス 1 個）。

### イテレーションの開始時

1. このファイルの進捗表で現在の Phase を確認する
2. 該当 Phase の節を読み、未チェックの先頭タスクを取る
3. その Phase の「要判断」を [decisions.md](decisions.md) で確認する
4. **未回答の判断がそのタスクに関わる場合、実装せず停止して報告する**
   （2026-10-11 時点で `D-01`〜`D-20` は全件回答済み。未回答は Phase 9（候補）の `D-21` だけ。
   新しい判断が必要になったら `D-22` 以降として追記し、回答を得るまで停止する）
5. 数値・角度・式が必要なら `astrology-reference` skill を読む

### イテレーションの終了時

1. `flutter analyze` 警告ゼロ、`flutter test` 全通過（フックが強制する）
2. このファイルのチェックボックスを更新する
3. Phase の全タスクが完了したら、完了条件を確認して進捗表の状態を更新する

### 停止して人に聞くこと

ループが自分で決めてはいけないもの。

- **占星術の流派が分かれる事項** — [decisions.md](decisions.md) に未回答として残っているもの全部
- **オーブ・許容誤差を広げる必要が生じたとき** — 緩めずに停止する
- **fixture に無い値が必要になったとき** — 実機プローブが必要。値を書かずに報告して停止する
- **外部照合の転記** — 外部サイトの目視が必要なので人の作業
- **層境界テストの禁止リストを外す必要が生じたとき**
- **Phase の順序を飛ばす判断**
- **Phase 9（候補）へ着手する判断** — 初回要件に無い追加 Phase なので、
  Phase 8 が終わってもループの中で始めない

### 進捗の更新以外でこのファイルを書き換えないこと

Phase の内容・完了条件・タスクの増減は設計変更なので、ループの中で勝手に行わない。
要件の読み替えが必要になったら停止して報告する。
