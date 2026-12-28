# Claude Code への引き継ぎ — 円と分析パネル

## 開始方法

このリポジトリを VS Code で開き、Claude Code の新しいセッションで次を送る。

```text
/horoscope-ui
docs/ui/ui-implementation-plan.md に沿い、D-29〜D-31 で決めたネイタルの分析パネルを実装してください。
最初に CLAUDE.md の5項目を提示し、既存の作業差分を確認してください。
実装順に沿ってテストを追加し、最後に解析、テスト、実機未確認の項目を報告してください。
```

スキル名が候補に出なければ、最初の行を「.claude/skills/horoscope-ui/SKILL.md を読んでください」に置き換える。公式プラグインの有無にかかわらず作業できる。

任意で、Claude Code 内から公式プラグインをこのプロジェクトのローカル範囲に導入する。インストール先を聞かれたら local を選ぶ。既に導入済みなら再登録しない。

```text
/plugin install dart-and-flutter@anthropic-plugin-directory
```

ターミナルで claude が使える場合は以下でもよい。

```sh
claude plugin install dart-and-flutter@anthropic-plugin-directory --scope local
claude plugin list
```

再起動後に /mcp で Dart の接続を確認する。[Flutter 公式の設定方法](https://docs.flutter.dev/ai/get-started)。プラグインは開発環境用。アプリの依存関係に追加しない。

## 着手時の5項目

1. 実装方針 — [モック](ui-prototype.html) の C 案を Flutter Widget で実現する。[外観](ui-design-spec.md) と [操作](ui-interaction-spec.md) を参照。ネイタルの既存 UI の改修として扱う。新しい Phase の追加や完了条件の変更が必要なら作業前に相談する。
2. 変更対象 — lib/presentation/chart/chart_page.dart、point_summary_sheet.dart、同ディレクトリ内のパネルと表、lib/presentation/l10n/astrology_labels.dart、必要な既存 application・domain 配下の型とテスト。実際の対象は調査後に提示する。
3. 設計 — 表示状態は計算状態から分離。支配方式と集計は純粋な処理にし、計算済みの位置・在室先を使う。永続化形式、出力、天文計算は変更しない。
4. 占星術 — [D-30、D-31](../decisions.md) を適用。伝統式が初期値。区分は主要10天体＋ASC・MCを各1点。解釈は追加しない。
5. UI — D-29 の円＋拡大可能な4タブ。既存のフィルタ、一覧、設定、JSON 出力を保持。D-21 の Web 保存は対象外。

## 実装順と受け入れ条件

| 順 | 作業 | 検証 |
| --- | --- | --- |
| 1 | ChartPage のネイタル表示で既存の HoroscopeWheelPainter と選択要約を維持し、パネルを追加。拡大中だけ円を隠す | 320・360・412 dp 幅、文字拡大、縦の小さい画面でタブ、選択解除、拡大・縮小が操作できる。PointSummarySheet の既存高さ制約も維持 |
| 2 | 天体表と対角マトリクスを追加。visiblePointsProvider と visibleAspectsProvider を参照し、ChartPointRef で端点を照合。既存の showAspectDetailSheet を呼ぶ | 同一ペアを一度だけ描く。カテゴリ変更、非表示、0件、詳細を閉じたときの選択、重複候補、一覧専用フィルタの独立性を確認 |
| 3 | 12室の支配星表。各室のカスプと在室天体は既存の一覧と同じ基準を使う | 12サインの伝統式、現代式で変わる3サイン、空室、支配星の在室先、支配星から関連一覧への遷移を確認 |
| 4 | 12点の二区分・三区分・四区分を追加。集計にはフィルタ前の natalChartProvider を使う | ASC・MC 各1点、各軸合計12、非表示でも不変、複数天体のセル、欠損時の表示を確認 |
| 5 | 既存機能の回帰確認 | 未設定、DST 警告、二重円、日付移動、種別変更、一覧、JSON 出力が従来どおり。選択操作で再計算しない |

モックは表示例。10天体の三角表、簡易的なオーブ判定、初期選択、円の座標・文字サイズは本体の仕様を上書きしない。ネイタルの表示対象が多ければスクロール可能にする。端末の戻る操作、読み上げ、タップ領域も実機で確認する。

## 完了確認

既存のテストダブルと fixture を利用する。まず flutter analyze、続けて flutter test。実機で各タブ、拡大表示と復帰、支配星の切り替えを確認する。実機がなければ未確認と報告。テストや許容差を緩めず、fixture を編集しない。進捗は docs/roadmap.md だけで管理する。
