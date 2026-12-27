#!/usr/bin/env zsh
set -euo pipefail

PROJECT_DIR="/Users/liubinghong/AndroidStudioProjects/SignalRun-Android"
OUTPUT_DIR="/Users/liubinghong/Desktop/SignalRun_KeyStore_Backup/Play"
TOOLS_DIR="$HOME/.local/share/android-tools"
BUNDLETOOL_ALL="$TOOLS_DIR/bundletool-all-1.18.3.jar"

# bundletool 1.18.3 內含的 protobuf 仍使用 sun.misc.Unsafe，新版 Java 每次執行都會警告。
# 這個 Java 選項只允許該用法，其他警告與錯誤照常顯示；舊版 Java 不認得這個選項時就不加。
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
    fail("找不到 keystore.properties，請照 README.md 的「簽章」建立")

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

store = (proj / "app" / Path(props["storeFile"]).expanduser()).resolve()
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

RAW_AAB="app/build/outputs/bundle/release/app-release.aab"
# Godot 4.8.0 官方引擎的偵錯符號。升級 Godot 時要換成同版本的檔案
SYM_SRC="native-debug-symbols-godot-4.8.0.zip"
WORK_DIR=$(mktemp -d)
trap 'rm -rf "$WORK_DIR"' EXIT

echo "=== 2. 使用官方 bundletool build-bundle 封裝原生偵錯符號並重簽 AAB ==="
if [[ ! -f "$SYM_SRC" ]]; then
  echo "\033[1;31m❌ 錯誤：找不到原生偵錯符號 ${SYM_SRC}\033[0m"
  exit 1
fi
if [[ ! -f "$BUNDLETOOL_ALL" ]]; then
  mkdir -p "$TOOLS_DIR"
  curl -fL "https://github.com/google/bundletool/releases/download/1.18.3/bundletool-all-1.18.3.jar" -o "$BUNDLETOOL_ALL.part"
  mv "$BUNDLETOOL_ALL.part" "$BUNDLETOOL_ALL"
fi
# 從 AGP 產出的 RAW_AAB 拆分出 base.zip 與 BundleConfig.pb
python3 - "$RAW_AAB" "$WORK_DIR" <<'PY'
import sys, zipfile
from pathlib import Path

raw_aab = Path(sys.argv[1])
work = Path(sys.argv[2])

with zipfile.ZipFile(raw_aab, "r") as zin:
    with zipfile.ZipFile(work / "base.zip", "w", compression=zipfile.ZIP_DEFLATED) as zbase:
        for item in zin.infolist():
            if item.filename.startswith("base/") and not item.is_dir():
                arcname = item.filename[len("base/"):]
                zbase.writestr(arcname, zin.read(item.filename))
PY

# 1. 保留 AGP 原本寫入 RAW_AAB 的所有 BUNDLE-METADATA（包含 R8 proguard.map 去模糊化檔案）
python3 - "$RAW_AAB" "$WORK_DIR/orig_meta" <<'PY_META'
import sys, zipfile
from pathlib import Path

raw_aab = Path(sys.argv[1])
out_dir = Path(sys.argv[2])
with zipfile.ZipFile(raw_aab, "r") as zin:
    for item in zin.infolist():
        if item.filename.startswith("BUNDLE-METADATA/") and not item.is_dir():
            rel = item.filename[len("BUNDLE-METADATA/"):]
            dst = out_dir / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(zin.read(item.filename))
PY_META

META_ARGS=()
if [[ -d "$WORK_DIR/orig_meta" ]]; then
  while IFS= read -r -d '' meta_file; do
    rel_path="${meta_file#$WORK_DIR/orig_meta/}"
    META_ARGS+=(--metadata-file="${rel_path}:${meta_file}")
  done < <(find "$WORK_DIR/orig_meta" -type f -print0)
fi

# 2. 補入 2 架構原生偵錯符號 (.sym)
unzip -q "$SYM_SRC" -d "$WORK_DIR/syms"
for sym_file in "$WORK_DIR"/syms/*/*.so; do
  abi=$(basename "$(dirname "$sym_file")")
  fname=$(basename "$sym_file")
  META_ARGS+=(--metadata-file="com.android.tools.build.debugsymbols/${abi}/${fname}.sym:${sym_file}")
done

"${BUNDLETOOL[@]}" dump config --bundle="$RAW_AAB" > "$WORK_DIR/BundleConfig.json"
BUILD_CMD=("${BUNDLETOOL[@]}" build-bundle --modules="$WORK_DIR/base.zip" --output="$WORK_DIR/unsigned.aab" --config="$WORK_DIR/BundleConfig.json")
BUILD_CMD+=("${META_ARGS[@]}")
"${BUILD_CMD[@]}"

FINAL_AAB="$WORK_DIR/app-play-release-signed.aab"
cp -f "$WORK_DIR/unsigned.aab" "$FINAL_AAB"

# 密碼用環境變數交給 jarsigner，不會出現在畫面或執行中的指令裡
python3 - "$PROJECT_DIR" "$FINAL_AAB" <<'PY'
import os, subprocess, sys
from pathlib import Path

proj = Path(sys.argv[1])
props = {}
for line in (proj / "keystore.properties").read_text(encoding="utf-8").splitlines():
    if "=" in line and not line.strip().startswith("#"):
        k, v = line.split("=", 1)
        props[k.strip()] = v.strip()
store = (proj / "app" / Path(props["storeFile"]).expanduser()).resolve()
result = subprocess.run(
    ["jarsigner", "-keystore", str(store), "-storepass:env", "STORE_PASSWORD", "-keypass:env", "KEY_PASSWORD",
     "-digestalg", "SHA-256", "-sigalg", "SHA256withRSA", sys.argv[2], props["keyAlias"]],
    env={**os.environ, "STORE_PASSWORD": props["storePassword"], "KEY_PASSWORD": props["keyPassword"]},
    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
if result.returncode != 0:
    print("\033[1;31m❌ 錯誤：AAB 重簽失敗\033[0m", file=sys.stderr)
    sys.exit(1)
PY

echo "=== 3. 執行 bundletool validate、正式簽章與內嵌符號三重驗證 ==="
"${BUNDLETOOL[@]}" validate --bundle="$FINAL_AAB" >/dev/null
echo "\033[1;32m✅ bundletool validate 結構與元資料驗證通過\033[0m"

# 沒簽章的檔案 jarsigner -verify 也會回報成功，所以再比對簽章的金鑰指紋
AAB_CERT=$(keytool -J-Duser.language=en -printcert -jarfile "$FINAL_AAB" 2>&1 || true)
if ! jarsigner -verify "$FINAL_AAB" >/dev/null 2>&1 || [[ "$AAB_CERT" != *"$KEY_SHA256"* ]]; then
  echo "\033[1;31m❌ 錯誤：最終 AAB 簽章驗證失敗\033[0m"
  exit 1
fi
echo "\033[1;32m✅ AAB 正式簽章驗證通過\033[0m"

if ! unzip -l "$FINAL_AAB" | grep 'com\.android\.tools\.build\.obfuscation/proguard\.map$' >/dev/null; then
  echo "\033[1;31m❌ 錯誤：AAB 內沒有 R8 對照檔 (proguard.map)\033[0m"
  exit 1
fi
echo "\033[1;32m✅ AAB 內含 R8 對照檔\033[0m"

EMBEDDED_LIST=$(unzip -l "$FINAL_AAB" | grep 'BUNDLE-METADATA/com\.android\.tools\.build\.debugsymbols/.*\.sym$' || true)
EMBEDDED_COUNT=$(printf "%s\n" "$EMBEDDED_LIST" | grep -c '\.sym$' || true)
if [[ "$EMBEDDED_COUNT" -lt 4 ]]; then
  echo "\033[1;31m❌ 錯誤：AAB 內部僅找到 ${EMBEDDED_COUNT} 個 .sym 檔\033[0m"
  exit 1
fi
echo "\033[1;32m✅ AAB 內部原生偵錯符號驗證通過（已內嵌 ${EMBEDDED_COUNT} 個符號檔）：\033[0m"
printf "\033[0;32m%s\033[0m\n" "$EMBEDDED_LIST"

echo "=== 4. 輸出 AAB 至 ${OUTPUT_DIR}（直接取代上一版，不留備份） ==="
mkdir -p "$OUTPUT_DIR"
AAB_DST="${OUTPUT_DIR}/app-play-release-v${VERSION_NAME}.aab"
cp -f "$FINAL_AAB" "$AAB_DST"

echo "=== 5. 匯出完成：v${VERSION_NAME} (versionCode=${VERSION_CODE}) ==="
ls -lh "$AAB_DST"
echo "AAB SHA256: $(shasum -a 256 "$AAB_DST" | awk '{print $1}')"
