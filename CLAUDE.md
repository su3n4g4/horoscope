# ホロスコープ閲覧・分析アプリ

個人利用向けの Flutter アプリ。ネイタル／セカンダリー・プログレス／トランジットを
正確に計算し、視覚化し、AI へ渡せる形式で出力する。
**占星術的な解釈はアプリ側では行わない。**

技術構成は [docs/architecture.md](docs/architecture.md) に、算出と検証体制は
[docs/calculation-spec.md](docs/calculation-spec.md) に、開発環境と開発コマンドは
[README.md](README.md) に、開発の進め方は本ファイルに書く。

## 前提

- バックエンドを使わない。ログイン機能もクラウド同期も無い
- データは端末内にのみ保存する
- AI API との直接連携は行わない。出力はコピーして利用者が AI へ渡す
- **ホロスコープの解釈を LLM にもアプリにも行わせない**
- Android を第一対象とし、将来 iOS でも動く構成にする

## ドキュメントの地図

| ファイル | 内容 |
| --- | --- |
| [docs/roadmap.md](docs/roadmap.md) | **Phase 構成と現在地。進捗の唯一の記録** |
| [docs/decisions.md](docs/decisions.md) | 占星術・UI 上の判断と回答記録 |
| [docs/architecture.md](docs/architecture.md) | 技術構成（層・状態管理・永続化・描画・ビルド・テストの置き場） |
| [docs/domain-model.md](docs/domain-model.md) | ドメインモデル・計算責務・状態管理の設計 |
| [docs/ai-export-spec.md](docs/ai-export-spec.md) | AI 出力の JSON スキーマと日本語テキスト形式 |
| [docs/calculation-spec.md](docs/calculation-spec.md) | 算出の詳細（時刻・Swiss Ephemeris・天体・ハウス）と検証体制 |
| [docs/external-verification.md](docs/external-verification.md) | 外部ソースとの照合手順 |
| `astrology-reference` skill | アスペクト角・オーブ既定値・感受点の式 |
| `ephemeris-fixture` skill | fixture の採取手順 |

## 優先順位

この順で判断する。下位のために上位を犠牲にしない。

1. 天文計算の正確性
2. 日時・タイムゾーン処理の正確性
3. アスペクト計算の正確性
4. 深い読みを行える情報量
5. AI へ渡すデータの完全性
6. スマートフォン上での操作性
7. チャートを見ながら情報を掘り下げやすいこと
8. ドメインモデルの明瞭さ
9. テスト可能性
10. 日本語表示の分かりやすさ
11. 見た目

### 情報量と露出は別の問題

**情報量は多くてよいが、常に全情報を画面上へ露出させない。**
「必要な情報を必要なときに掘り下げられる」UI を優先する（優先順位 4 位と 7 位は対になっている）。

特に深い読みの練習をしやすくするため、次の操作を短い導線で行えるようにする。

- 天体・感受点をタップする
- 関連アスペクトだけを見る
- アスペクト詳細を開く
- メジャー／マイナー／ハーモニックを切り替える

## 絶対に守ること

### 天体位置の数値を推測で書かない

天体の黄経・ハウスカスプ・アングルの具体的な数値を、記憶や概算から書いてはいけない。
「1994年11月15日の太陽は蠍座22°くらい」といった値をテストの期待値や
fixture に書くことは、たとえ結果的に近い値でも禁止。

数値の出どころは次の 2 つだけ。

- `test/fixtures/reference_ephemeris.json`（実機プローブが出力した実測値）
- 実機プローブ実行時の Swiss Ephemeris の戻り値

検証したい値が fixture に無い場合は、値を書くのではなく
`integration_test/ephemeris_probe_test.dart` に採取対象を追加し、
fixture の更新が必要であることを報告する。

代わりに使えるのは**天文学的事実に基づく範囲検査**。
例: 太陽の黄経速度は約 1°/日、月は 11〜15.5°/日、対向ハウスは 180° 離れる、
平均交点は常に逆行する。これらは記憶ではなく物理から導ける制約なので書いてよい。

### fixture を手で書き換えない

`test/fixtures/*.json` は実機プローブの出力のみを入れる。
テストを通すために fixture の値を編集するのは、計算エラーの隠蔽と同じ。

### テストを緩めて通さない

テストが落ちたら、原因はコードにあると仮定する。
オーブや許容誤差を広げる、期待値を実測に合わせる、`skip` を付ける、
層境界テストの禁止リストから項目を外す — これらは
「なぜ緩めてよいのか」を説明して承認を得てから行う。

### 占星術の流派を勝手に決めない

複数の流派がある事項（ハウスシステム、Lilith の方式、Part of Fortune の式、
Trinovile と Trine の重複扱い、オーブ値など）について、
一つを絶対的な正解として実装しない。

設定で切り替えられる構造にし、既定値を選ぶ場合は
「選択肢・それぞれの意味・推奨案・後から変更する方法」を提示する。

### 天文学的事実と占星術的慣習を混同しない

コメントでも両者を区別して書く。
「黄経速度が負なら逆行」は天文学的事実。
「逆行天体のオーブを狭める」は占星術的慣習。

## 層の分離

```
presentation → application → domain ← infrastructure
                                ↑
                              core
```

| 層 | 禁止事項 |
| --- | --- |
| `core` / `domain` | `package:flutter`、`dart:ui`、`package:sweph` を import しない |
| `application` | ウィジェット（`material.dart` 等）と `package:sweph` を import しない |
| `presentation` | `package:sweph` を import しない |
| `infrastructure/ephemeris` | ここだけが `package:sweph` を import できる |

`domain` は `infrastructure` と `presentation` を参照しない。

この制約は [`test/architecture/layer_boundaries_test.dart`](test/architecture/layer_boundaries_test.dart)
で機械的に検証している。新しい層やディレクトリを追加したら、
このテストの `_forbiddenImports` も併せて更新する。

### 描画ロジックをドメインへ持ち込まない

`CustomPainter` のための座標計算や色は presentation 層に置く。
ドメインモデルに `toOffset()` や `color` を持たせない。

### 表示状態と計算状態を分離する

**「画面に表示されていない」という理由で計算済みデータを破棄しない。**
表示フィルタ、アスペクトフィルタ、選択中の天体、AI 出力設定は
すべて計算結果とは別の状態として持つ。

選択状態（`selectedChartPoint` 等）は表示制御にのみ使い、
計算データを書き換えない。

## 内部 ID と表示名

ドメインの enum は英語の `id` 文字列だけを持つ。
JSON キー・保存データ・内部 ID はすべて英語で固定する。

日本語表示名は [`lib/presentation/l10n/astrology_labels.dart`](lib/presentation/l10n/astrology_labels.dart)
にのみ置く。ドメインや application に日本語の表示文字列を書かない。

UI に出る文字列は日本語。ただしログ・例外メッセージは日本語でよい（利用者向けではないが、
開発者が読むため）。

## 時刻の扱い

- 出生時刻は「壁時計時刻」として扱い、`TimeZoneService.resolve()` で UTC 化する
- `DateTime.now()` の端末ローカル時刻や固定オフセットで済ませない
- 計算エンジンへ渡す時刻は必ず `JulianDay` 型を経由する（`DateTime` を直接渡さない）
- タイムゾーンは IANA ID（`Asia/Tokyo` 等）で保持する

## 検証コマンド

変更後は必ずこの順で通す。

```bash
flutter analyze    # 警告ゼロを維持する
flutter test       # ホスト側テスト（数秒）
```

`flutter test` では **Swiss Ephemeris は動かない**（Windows にネイティブライブラリが無い）。
エンジンが必要なテストは `test/support/` の 2 つのテストダブルを使う。

実エンジンの検証は接続デバイスが必要。

```bash
flutter test integration_test/ephemeris_probe_test.dart
```

fixture の採取・更新手順は `ephemeris-fixture` skill を参照。

## Phase の進め方

[docs/roadmap.md](docs/roadmap.md) の Phase 構成に沿って段階的に実装する。いきなり全機能を書かない。

各 Phase の開始時に、実装前に次の 5 点を簡潔に提示する。

1. 実装方針
2. 変更対象ファイル
3. 設計上の判断
4. 占星術上の仕様判断が必要な点
5. UI 上の判断が必要な点

4 と 5 は [docs/decisions.md](docs/decisions.md) に Phase ごとに列挙してある。
未回答のものがあれば、そこで止めて回答を求める。

Phase の完了条件は「`flutter analyze` 警告ゼロ」かつ「`flutter test` 全通過」に加えて、
roadmap の各 Phase に書いた固有の完了条件を満たすこと。
実データの検証が必要な項目が残る場合は、何が未検証かを明示する。

### 進捗の記録場所は 1 つ

現在地は [docs/roadmap.md](docs/roadmap.md) の進捗表とチェックボックスにのみ書く。
README やソースのコメントに現在地を書かない（二重管理になり、実際に食い違った）。

## ループで回すとき

無人で連続実行する場合の規律。詳細は
[docs/roadmap.md の「ループ運用」](docs/roadmap.md#ループ運用)。

**1 イテレーション = roadmap のチェックボックス 1 個。**

イテレーションの開始時に、roadmap で現在の Phase と次のタスクを確認し、
そのタスクに関わる判断が [docs/decisions.md](docs/decisions.md) で
`状態: 未回答` なら**実装せず停止して報告する**。

ループの中で勝手に決めてはいけないもの。

| 事項 | 代わりにすること |
| --- | --- |
| 占星術の流派が分かれる判断 | decisions.md の未回答を報告して停止 |
| オーブ・許容誤差を広げる | 緩めずに停止して理由を説明 |
| fixture に無い値が必要 | 実機プローブが要る。値を書かずに報告して停止 |
| 外部照合の転記 | 外部サイトの目視が必要なので人の作業 |
| 層境界テストの禁止リストを外す | 停止して承認を求める |
| Phase の順序を飛ばす | 停止して確認する |
| roadmap の Phase 内容・完了条件の変更 | 設計変更なので停止して報告（進捗の更新だけは行う） |

## 占星術の定義データ

アスペクトの正確な角度、感受点の計算式、サインの境界などは
`astrology-reference` skill に集約してある。記憶から書かずにそれを参照する。

## 自動実行されるフック

`.claude/settings.json` で次が強制されている。忘れても機械的に止まる。

| タイミング | 内容 |
| --- | --- |
| Dart ファイルの編集後 | `flutter analyze` が走り、問題があれば差し戻される |
| 応答を終える前 | `flutter test` が走り、失敗があれば差し戻される |
| 記録済み天体暦データへの書き込み前 | 拒否される |

Markdown や JSON の編集では analyze は走らない（0.2 秒で抜ける）。

フックが落ちたときの対処は「テストや解析を緩める」ではなく「原因を直す」。
どうしても緩める必要がある場合は理由を説明して承認を得る。

## 既知の環境上の制約

- **Windows デスクトップビルドは対象外**（Visual Studio の C++ ワークロードを
  導入しない方針）。このため `flutter test` から実エンジンを呼べず、
  テストを 2 層に分けている。これは一時的な回避策ではなく確定した前提。
- Android ビルドには NDK と CMake が必要（`sweph` が C ソースをコンパイルするため）。
  NDK のダウンロードが失敗する場合の回避策は README を参照。
