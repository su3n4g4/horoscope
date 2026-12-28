#!/usr/bin/env bash
# Stop フック: 応答を終える前にホスト側テストを走らせる。
#
# 「テストを流したつもりで流していなかった」「落ちたまま報告した」を防ぐ。
# 落ちていれば exit 2 で差し戻され、修正するまで終われない。
#
# Swiss Ephemeris は動かないので、ここで回るのは
# エンジン非依存のテストとテストダブルを使うテストだけ（数秒）。

set -u

payload=$(cat)

# 無限ループ防止。このフックが原因で再開された場合は再実行しない。
case "$payload" in
*'"stop_hook_active":true'*) exit 0 ;;
esac

project_dir="${CLAUDE_PROJECT_DIR:-$PWD}"
cd "$project_dir" 2>/dev/null || exit 0

# Dart ファイルが 1 つも無い段階では何もしない。
if [ ! -d lib ]; then
  exit 0
fi

# shellcheck source=flutter_env.sh
. "$project_dir/.claude/hooks/flutter_env.sh"

# compact レポータは進捗を復帰文字で上書きするため、失敗内容が 1 行に潰れて読めない。
# failures-only は落ちたテストだけを行単位で出す。
output=$(run_flutter test --reporter failures-only 2>&1)
status=$?

if [ "$status" -eq 0 ]; then
  exit 0
fi

printf 'flutter test が失敗しています。テストを緩めるのではなく原因を直してください。\n\n%s\n' \
  "$(printf '%s' "$output" | tr -d '\r' | tail -60)" >&2
exit 2
