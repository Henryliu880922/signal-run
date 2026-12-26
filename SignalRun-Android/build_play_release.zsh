#!/usr/bin/env zsh
set -euo pipefail

PROJECT_DIR="/Users/liubinghong/AndroidStudioProjects/SignalRun-Android"
GAME_DIR="/Users/liubinghong/AndroidStudioProjects/SignalRun"
BACKUP_DIR="/Users/liubinghong/Desktop/SignalRun_KeyStore_Backup/Play"
TOOLS_DIR="$HOME/.local/share/android-tools"
BUNDLETOOL_ALL="$TOOLS_DIR/bundletool-all-1.18.3.jar"

# bundletool 1.18.3 內含的 protobuf 仍使用 sun.misc.Unsafe，新版 Java 每次執行都會警告。
# 這個 Java 選項只允許該用法，其他警告與錯誤照常顯示；舊版 Java 不認得這個選項時就不加。
if ! java -version >/dev/null 2>&1; then
  # 這台 Mac 沒有另外裝 Java 時，用 Android Studio 內附的。
  export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
  export PATH="$JAVA_HOME/bin:$PATH"
fi
BUNDLETOOL=(java)
if java --sun-misc-unsafe-memory-access=allow -version >/dev/null 2>&1; then
  BUNDLETOOL+=(--sun-misc-unsafe-memory-access=allow)
fi
BUNDLETOOL+=(-jar "$BUNDLETOOL_ALL")
cd "$PROJECT_DIR"

# 版號記在 app/build.gradle.kts
VERSION_NAME=$(python3 -c '
import re
t = open("app/build.gradle.kts", encoding="utf-8").read()
print(re.search(r"\bversionName\s*=\s*\"([^\"]+)\"", t).group(1))
')

VERSION_CODE=$(python3 -c '
import re
t = open("app/build.gradle.kts", encoding="utf-8").read()
print(re.search(r"\bversionCode\s*=\s*(\d+)", t).group(1))
')

MIN_SDK=$(python3 -c '
import re
t = open("app/build.gradle.kts", encoding="utf-8").read()
print(re.search(r"\bminSdk\s*=\s*(\d+)", t).group(1))
')

# 遊戲本身的版本要和這裡的 versionName 一樣，不一樣代表遊戲內容還沒重新匯出或版本沒改到。
GAME_VERSION=$(python3 - "$GAME_DIR/project.godot" <<'PY'
import re, sys
print(re.search(r'config/version="([^"]+)"', open(sys.argv[1], encoding="utf-8").read()).group(1))
PY
)
if [[ "$GAME_VERSION" != "$VERSION_NAME" ]]; then
  echo "\033[1;31m❌ 錯誤：遊戲版本是 ${GAME_VERSION}，app/build.gradle.kts 寫的是 ${VERSION_NAME}\033[0m"
  exit 1
fi

echo "=== 0. 檢查簽章設定 (keystore.properties) ==="
# 成功時只輸出金鑰的 SHA-256 指紋，步驟 2 用它確認 AAB 是同一把金鑰簽的。密碼不會顯示。
KEY_SHA256=$(python3 - "$PROJECT_DIR" <<'PY'
import os, re, subprocess, sys
from pathlib import Path

proj = Path(sys.argv[1])

def fail(message):
    print(f"\033[1;31m❌ 錯誤：{message}\033[0m", file=sys.stderr)
    sys.exit(1)

config = proj / "keystore.properties"
if not config.exists():
    fail("找不到 keystore.properties，請照 README.md 的「簽章」設定")

props = {}
for line in config.read_text(encoding="utf-8").splitlines():
    if "=" in line and not line.strip().startswith("#"):
        k, v = line.split("=", 1)
        props[k.strip()] = v.strip()

empty = [k for k in ("storeFile", "keyAlias", "storePassword", "keyPassword") if not props.get(k)]
if empty:
    fail(f"keystore.properties 還沒填：{'、'.join(empty)}。請填在 = 後面並存檔，再執行一次")
for k in ("storePassword", "keyPassword"):
    if not props[k].isascii():
        fail(f"{k} 含有中文或全形字元，簽章只接受半形英文、數字和符號")

store = (proj / "app" / Path(props["storeFile"])).resolve()
if not store.is_file():
    fail(f"找不到金鑰檔 {store}，請修改 keystore.properties 的 storeFile")

result = subprocess.run(
    ["keytool", "-J-Duser.language=en", "-list", "-v", "-keystore", str(store),
     "-alias", props["keyAlias"], "-storepass:env", "STORE_PASSWORD"],
    env={**os.environ, "STORE_PASSWORD": props["storePassword"]},
    stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace")
output = result.stdout + result.stderr
if result.returncode != 0:
    if "password was incorrect" in output:
        fail("storePassword 不對，打不開金鑰檔")
    if "does not exist" in output:
        fail(f"金鑰檔裡沒有 Alias「{props['keyAlias']}」，請修改 keystore.properties 的 keyAlias")
    fail(f"金鑰檔讀取失敗：{output.strip()}")
print(re.search(r"SHA256:\s*([0-9A-F:]+)", output).group(1))
PY
)
echo "\033[1;32m✅ 簽章設定檢查通過\033[0m"

echo "=== 1. 開始打包 Google Play Release: v${VERSION_NAME} (versionCode=${VERSION_CODE}, minSdk=${MIN_SDK}) ==="
if ! ./gradlew :app:bundleRelease --rerun-tasks; then
  echo "\033[1;31m❌ 錯誤：打包失敗，原因在上面的訊息\033[0m"
  echo "如果停在 signReleaseBundle，請檢查 keystore.properties 的 keyPassword"
  exit 1
fi

# 原生程式庫只有 Godot 引擎，官方沒有附偵錯符號，所以不內嵌，直接使用 Gradle 簽好的 AAB
FINAL_AAB="app/build/outputs/bundle/release/app-release.aab"

echo "=== 2. 執行 bundletool validate 與正式簽章驗證 ==="
if [[ ! -f "$BUNDLETOOL_ALL" ]]; then
  mkdir -p "$TOOLS_DIR"
  curl -fL "https://github.com/google/bundletool/releases/download/1.18.3/bundletool-all-1.18.3.jar" -o "$BUNDLETOOL_ALL.part"
  mv "$BUNDLETOOL_ALL.part" "$BUNDLETOOL_ALL"
fi
"${BUNDLETOOL[@]}" validate --bundle="$FINAL_AAB" >/dev/null
echo "\033[1;32m✅ bundletool validate 結構與元資料驗證通過\033[0m"

# 沒簽章的檔案 jarsigner -verify 也會回報成功，所以再比對簽章的金鑰指紋
AAB_CERT=$(keytool -J-Duser.language=en -printcert -jarfile "$FINAL_AAB" 2>&1 || true)
if ! jarsigner -verify "$FINAL_AAB" >/dev/null 2>&1 || [[ "$AAB_CERT" != *"$KEY_SHA256"* ]]; then
  echo "\033[1;31m❌ 錯誤：最終 AAB 簽章驗證失敗\033[0m"
  exit 1
fi
echo "\033[1;32m✅ AAB 正式簽章驗證通過\033[0m"

# 遊戲內容和兩種手機處理器的引擎都要在裡面
AAB_FILES=$(unzip -l "$FINAL_AAB")
for needed in base/assets/project.binary base/lib/arm64-v8a/libgodot_android.so base/lib/armeabi-v7a/libgodot_android.so; do
  if [[ "$AAB_FILES" != *"$needed"* ]]; then
    echo "\033[1;31m❌ 錯誤：AAB 內沒有 ${needed}\033[0m"
    exit 1
  fi
done
echo "\033[1;32m✅ AAB 內含遊戲內容和引擎\033[0m"

echo "=== 3. 備份產物至 ${BACKUP_DIR} ==="
mkdir -p "$BACKUP_DIR"
AAB_DST="${BACKUP_DIR}/app-play-release-v${VERSION_NAME}.aab"
cp -f "$FINAL_AAB" "$AAB_DST"

echo "=== 4. 備份完成與檔案資訊 ==="
ls -lh "$AAB_DST"
echo "AAB SHA256: $(shasum -a 256 "$AAB_DST" | awk '{print $1}')"
echo "提醒：每次上傳到 Google Play，app/build.gradle.kts 的 versionCode 都要比上次大。這次是 ${VERSION_CODE}"
