#!/usr/bin/env bash
# PreToolUse フック: 記録済み天体暦データへの手書き書き込みを拒否する。
#
# あの場所には実機プローブが出力した Swiss Ephemeris の実測値だけを入れる。
# 手で書き換えられると、天体位置の誤りをテストで検出できなくなる。
# CLAUDE.md にも書いてあるが、文章だけでは守られないので機械的に止める。
#
# 判定は file_path フィールドだけに対して行う。
# ペイロード全体を照合すると、編集しようとしている「内容」に
# パスらしき文字列が含まれるだけで誤判定する。

set -u

payload=$(cat)

# jq が無い環境なので grep / sed で file_path を抜く。
# Windows のパスは JSON 内でバックスラッシュがエスケープされているが、
# 区切り文字に依存しない照合をする限り問題にならない。
file_path=$(printf '%s' "$payload" |
  grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' |
  head -1 |
  sed 's/.*:[[:space:]]*"//; s/"$//')

[ -z "$file_path" ] && exit 0

case "$file_path" in
*fixtures*) ;;
*) exit 0 ;;
esac

case "$file_path" in
*.json) ;;
*) exit 0 ;;
esac

cat >&2 <<'MESSAGE'
記録済み天体暦データ（test 配下の fixtures ディレクトリ）は手で編集できません。

ここには実機プローブが出力した Swiss Ephemeris の実測値だけを入れます。
テストを通すために値を書き換えることは、計算エラーの隠蔽と同じです。

更新が必要な場合:
  1. integration_test/ephemeris_probe_test.dart に採取対象を追加する
  2. 接続デバイスで実機プローブを実行する
  3. 出力された JSON をそのまま保存する

詳細は ephemeris-fixture skill を参照してください。
デバイスが無い場合は、値を書かずにその旨を報告してください。
MESSAGE
exit 2
