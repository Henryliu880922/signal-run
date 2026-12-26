#!/usr/bin/env zsh
set -euo pipefail

PROJECT_DIR="/Users/liubinghong/AndroidStudioProjects/SignalRun"
cd "$PROJECT_DIR"

# 遊戲用 Godot 製作，測試也由 Godot 執行。先找指令，再找「應用程式」，最後用 Spotlight 找
GODOT=$(command -v godot || true)
[[ -n "$GODOT" ]] || GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
[[ -x "$GODOT" ]] || GODOT="$(mdfind "kMDItemCFBundleIdentifier == 'org.godotengine.godot'" | head -1)/Contents/MacOS/Godot"
if [[ ! -x "$GODOT" ]]; then
  echo "\033[1;31m❌ 錯誤：找不到 Godot\033[0m"
  exit 1
fi
RESULT=$(mktemp)
trap 'rm -f "$RESULT"' EXIT

echo "=== 執行單元測試 (tests/run_tests.gd) ==="
if ! "$GODOT" --headless --path . --script res://tests/run_tests.gd 2>&1 | tee "$RESULT"; then
  echo "\033[1;31m❌ 單元測試沒有通過，標示「失敗」的就是失敗的項目\033[0m"
  exit 1
fi

# 沒有執行到任何測試時 Godot 也會成功，所以另外數一次
COUNT=$(grep -c '^通過  ' "$RESULT" || true)
if [[ "$COUNT" -eq 0 ]]; then
  echo "\033[1;31m❌ 錯誤：沒有執行到任何測試\033[0m"
  exit 1
fi
echo "\033[1;32m✅ 單元測試全數通過，共 ${COUNT} 項\033[0m"
