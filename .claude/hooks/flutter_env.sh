# フックから flutter を呼ぶための共通処理。各フックが source する。
#
# WSL から Windows 側の Flutter SDK（/mnt/c/... に置いたもの）を使っている場合、
# PATH 上の `flutter` は CRLF 改行の bash スクリプトなので WSL の bash では起動できない
# （`/usr/bin/env: 'bash\r': No such file or directory`）。
# その場合だけ cmd.exe 経由で Windows の flutter.bat を呼ぶ。
# Windows の Git Bash・macOS・Linux ネイティブの SDK では従来どおり `flutter` を直接呼ぶ。
#
# cmd.exe はカレントディレクトリが /mnt/<drive>/ 配下のときだけ Windows パスへ
# 変換して引き継ぐ。呼び出し前にプロジェクトへ cd しておくこと。

_flutter_via_windows=0

if grep -qi microsoft /proc/version 2>/dev/null; then
  _flutter_path=$(command -v flutter 2>/dev/null || true)
  case "$_flutter_path" in
  /mnt/[a-z]/*)
    if command -v cmd.exe >/dev/null 2>&1; then
      _flutter_via_windows=1
    fi
    ;;
  esac
fi

run_flutter() {
  if [ "$_flutter_via_windows" -eq 1 ]; then
    # 引数はフック内の固定値だけなので、そのまま連結してよい。
    cmd.exe /c flutter "$@"
  else
    flutter "$@"
  fi
}
