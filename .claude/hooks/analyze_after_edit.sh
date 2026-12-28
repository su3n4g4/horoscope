#!/usr/bin/env bash
# PostToolUse フック: Dart ファイルが編集されたときだけ flutter analyze を走らせる。
#
# CLAUDE.md の「警告ゼロを維持する」は文章上のお願いにすぎない。
# このフックはそれを機械的に強制する。問題があれば exit 2 で
# 標準エラーの内容が Claude へ差し戻され、修正されるまで先へ進めない。

set -u

payload=$(cat)

# 判定は file_path フィールドだけに対して行う。
# ペイロード全体を照合すると、Markdown 本文に拡張子が出てくるだけで
# 無駄に analyze が走る。
file_path=$(printf '%s' "$payload" |
  grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' |
  head -1 |
  sed 's/.*:[[:space:]]*"//; s/"$//')

case "$file_path" in
*.dart) ;;
*) exit 0 ;;
esac

project_dir="${CLAUDE_PROJECT_DIR:-$PWD}"
cd "$project_dir" 2>/dev/null || exit 0

# shellcheck source=flutter_env.sh
. "$project_dir/.claude/hooks/flutter_env.sh"

# --no-pub で依存解決を省いて高速化する。
output=$(run_flutter analyze --no-pub 2>&1)

if printf '%s' "$output" | grep -q "No issues found"; then
  exit 0
fi

printf 'flutter analyze で問題が検出されました。修正してください。\n\n%s\n' \
  "$(printf '%s' "$output" | tr -d '\r')" >&2
exit 2
