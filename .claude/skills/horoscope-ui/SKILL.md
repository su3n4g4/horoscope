---
name: horoscope-ui
description: ホロスコープのチャート円と分析パネルの実装・修正・レビューに使用する。天体選択、アスペクト表、支配星の在室先、区分表の連動を検証する。
---

# チャート UI の作業手順

1. リポジトリ直下の CLAUDE.md、AGENTS.md（存在する場合）、docs/roadmap.md、docs/decisions.md を読み、git status --short で他の変更を確認する。
2. docs/ui/ui-implementation-plan.md、ui-design-spec.md、ui-interaction-spec.md と同じディレクトリの ui-prototype.html を確認する。モックは操作・外観の見本。HTML をアプリに埋め込まない。数値、配置座標、計算処理を Dart に転記しない。
3. 実装方針、対象ファイル、設計判断、占星術の判断、UI の判断を示す。未回答の判断に依存する作業、Phase の追加・変更はプロジェクトの規則に従い止める。Web 対応は本作業の対象外。
4. 円の座標と当たり判定には既存の描画処理を使う。参照は ChartPointRef で照合し、選択・開閉で計算結果、出力、保存設定を変更しない。日本語ラベル、記号、フォントは既存の定義を再利用する。解釈は出さない。
5. 対象の回帰テストを追加し、flutter analyze → flutter test の順で実行する。失敗を隠さず、未確認の実機項目と区別して伝える。MCP が使える場合は接続した開発端末でレイアウトも確認する。進捗は docs/roadmap.md にのみ記録する。
