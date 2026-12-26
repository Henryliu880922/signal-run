#!/usr/bin/env zsh
set -euo pipefail

# 把隔壁 SignalRun 和 SignalRun-Android 的最新內容複製過來，提交並推上 GitHub。
# 用法：./push_github.zsh "這次改了什麼"
# 只推送，不會強制覆蓋；金鑰、密碼檔和安裝檔不會被複製。
REPO_DIR="${0:A:h}"
SOURCE_DIR="${REPO_DIR:h}"
MESSAGE="${1:-}"
cd "$REPO_DIR"

fail() {
  echo "\033[1;31m❌ 錯誤：$1\033[0m"
  exit 1
}

[[ -n "$MESSAGE" ]] || fail '請寫這次改了什麼，例如：./push_github.zsh "調整煞車聲音"'
[[ -f "$SOURCE_DIR/SignalRun/project.godot" ]] || fail "找不到 $SOURCE_DIR/SignalRun"
[[ -f "$SOURCE_DIR/SignalRun-Android/settings.gradle.kts" ]] || fail "找不到 $SOURCE_DIR/SignalRun-Android"
BRANCH=$(git branch --show-current)
[[ "$BRANCH" == "main" ]] || fail "目前在 ${BRANCH:-沒有名稱的} 分支，請先切回 main"

echo "=== 1. 比對 GitHub 上的版本 ==="
git fetch origin main
git merge --ff-only origin/main || fail "這台電腦和 GitHub 的內容分岔了，請先合併再推"

echo "=== 2. 複製最新的遊戲檔案 ==="
EXCLUDES=(
  '*.jks' '*.keystore' keystore.properties local.properties gradle-daemon-jvm.properties
  '*.apk' '*.aab' .DS_Store .git .godot .gradle .idea .kotlin build android README.md
  /app/release /app/src/main/assets
)
for FOLDER in SignalRun SignalRun-Android; do
  rsync -a --delete "${EXCLUDES[@]/#/--exclude=}" "$SOURCE_DIR/$FOLDER/" "$REPO_DIR/$FOLDER/"
  echo "已複製 $FOLDER"
done

echo "=== 3. 這次的變更 ==="
git add -A
if git diff --cached --quiet; then
  echo "遊戲檔案沒有變更"
else
  git --no-pager diff --cached --stat
fi

echo "=== 4. 檢查有沒有不該上傳的檔案 ==="
# 連同提交後又刪掉的檔案一起看，因為歷史紀錄裡還是找得到
SECRETS=$( { git ls-files; git log --diff-filter=d --name-only --format= origin/main..HEAD } | sort -u \
  | grep -E '(\.(jks|keystore|aab|apk)|(^|/)(keystore|local)\.properties)$' || true)
[[ -z "$SECRETS" ]] || fail "裡面有金鑰、密碼或安裝檔，沒有提交也沒有推送：
$SECRETS"
echo "\033[1;32m✅ 沒有金鑰、密碼檔或安裝檔\033[0m"

echo "=== 5. 推上 GitHub ==="
if ! git diff --cached --quiet; then
  git -c user.name="Henryliu880922" \
    -c user.email="34577354+Henryliu880922@users.noreply.github.com" \
    commit -m "$MESSAGE"
fi
if [[ "$(git rev-list --count origin/main..HEAD)" -eq 0 ]]; then
  echo "\033[1;32m✅ GitHub 已經是最新的，沒有要推的提交\033[0m"
  exit 0
fi
git push origin main
echo "\033[1;32m✅ 已推上 GitHub：$(git log -1 --format='%h %s')\033[0m"
