#!/usr/bin/env bash
set -euo pipefail

CONF=${1:-release}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
if [[ -d /Applications/Xcode-beta.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode-beta.app/Contents/Developer}
fi

APP_NAME=${APP_NAME:-TokenGraph}
BUNDLE_ID=${BUNDLE_ID:-br.menon.tokengraph}
MACOS_MIN_VERSION=${MACOS_MIN_VERSION:-14.0}
MENU_BAR_APP=${MENU_BAR_APP:-0}
SIGNING_MODE=${SIGNING_MODE:-}
APP_IDENTITY=${APP_IDENTITY:-}

read_version_env() {
  local file=$1 line key value
  local saw_marketing=0 saw_build=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line%$'\r'}
    [[ "$line" =~ ^[[:space:]]*$ || "$line" =~ ^[[:space:]]*# ]] && continue
    [[ "$line" == *=* ]] || { echo "Invalid version.env line" >&2; return 1; }
    key=${line%%=*}
    value=${line#*=}
    case "$key" in
      MARKETING_VERSION)
        [[ "$value" =~ ^[0-9]+(\.[0-9]+){1,3}([+-][0-9A-Za-z.-]+)?$ ]] || {
          echo "Invalid MARKETING_VERSION in version.env" >&2; return 1;
        }
        MARKETING_VERSION=$value
        saw_marketing=1
        ;;
      BUILD_NUMBER)
        [[ "$value" =~ ^[0-9]+$ ]] || {
          echo "Invalid BUILD_NUMBER in version.env" >&2; return 1;
        }
        BUILD_NUMBER=$value
        saw_build=1
        ;;
      *) echo "Unknown key in version.env: $key" >&2; return 1 ;;
    esac
  done < "$file"
  (( saw_marketing == 1 && saw_build == 1 )) || {
    echo "version.env must define MARKETING_VERSION and BUILD_NUMBER" >&2
    return 1
  }
}

if [[ -f "$ROOT/version.env" ]]; then
  read_version_env "$ROOT/version.env"
else
  MARKETING_VERSION=${MARKETING_VERSION:-0.1.0}
  BUILD_NUMBER=${BUILD_NUMBER:-1}
fi

read -r -a ARCH_LIST <<< "${ARCHES:-}"
if [[ ${#ARCH_LIST[@]} -eq 0 ]]; then
  # Pacote de distribuicao roda em Apple Silicon e Intel; ARCHES="$(uname -m)" gera so o nativo.
  ARCH_LIST=(arm64 x86_64)
fi

for ARCH in "${ARCH_LIST[@]}"; do
  # Build sempre limpo: projeto pequeno, e reaproveitar saida ja empacotou
  # binario velho.
  rm -rf ".build/package-$ARCH"
  swift build --scratch-path ".build/package-$ARCH" -c "$CONF" --arch "$ARCH"
done

APP="$ROOT/${APP_NAME}.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

# Convert Icon.icon to Icon.icns if present (requires iconutil).
ICON_SOURCE="$ROOT/Icon.icon"
ICON_TARGET="$ROOT/Icon.icns"
if [[ -f "$ICON_SOURCE" ]]; then
  iconutil --convert icns --output "$ICON_TARGET" "$ICON_SOURCE"
fi

LSUI_VALUE="false"
if [[ "$MENU_BAR_APP" == "1" ]]; then
  LSUI_VALUE="true"
fi


cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${MARKETING_VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key><string>${MACOS_MIN_VERSION}</string>
    <key>LSUIElement</key><${LSUI_VALUE}/>
    <key>CFBundleIconFile</key><string>Icon</string>
</dict>
</plist>
PLIST

build_product_path() {
  local name="$1"
  local arch="$2"
  # O proprio SwiftPM diz onde o binario sai: o caminho muda com o sistema de
  # build, e um caminho fixo copiava um binario velho de outro sistema.
  local bin_dir
  bin_dir=$(swift build --scratch-path ".build/package-$arch" -c "$CONF" --arch "$arch" --show-bin-path)
  echo "$bin_dir/$name"
}

verify_binary_arches() {
  local binary="$1"; shift
  local expected=("$@")
  local actual
  actual=$(lipo -archs "$binary")
  local actual_count expected_count
  actual_count=$(wc -w <<<"$actual" | tr -d ' ')
  expected_count=${#expected[@]}
  if [[ "$actual_count" -ne "$expected_count" ]]; then
    echo "ERROR: $binary arch mismatch (expected: ${expected[*]}, actual: ${actual})" >&2
    exit 1
  fi
  for arch in "${expected[@]}"; do
    if [[ "$actual" != *"$arch"* ]]; then
      echo "ERROR: $binary missing arch $arch (have: ${actual})" >&2
      exit 1
    fi
  done
}

install_binary() {
  local name="$1"
  local dest="$2"
  local binaries=()
  for arch in "${ARCH_LIST[@]}"; do
    local src
    src=$(build_product_path "$name" "$arch")
    if [[ ! -f "$src" ]]; then
      echo "ERROR: Missing ${name} build for ${arch} at ${src}" >&2
      exit 1
    fi
    binaries+=("$src")
  done
  if [[ ${#ARCH_LIST[@]} -gt 1 ]]; then
    lipo -create "${binaries[@]}" -output "$dest"
  else
    cp "${binaries[0]}" "$dest"
  fi
  chmod +x "$dest"
  verify_binary_arches "$dest" "${ARCH_LIST[@]}"
}

install_binary "$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"

# Binario de distribuicao sem simbolos de depuracao: a tabela de depuracao trazia
# os caminhos de compilacao desta maquina (/Users/<usuario>/...). Sai tambem o
# rpath do toolchain do Xcode: todas as bibliotecas vem do sistema.
APP_BINARY="$APP/Contents/MacOS/$APP_NAME"
strip -S -x "$APP_BINARY"
while IFS= read -r rpath; do
  install_name_tool -delete_rpath "$rpath" "$APP_BINARY"
done < <(otool -l "$APP_BINARY" | awk '$1 == "path" {print $2}' | grep '\.xctoolchain/' | sort -u)

# Bundle app resources (if any).
APP_RESOURCES_DIR="$ROOT/Sources/$APP_NAME/Resources"
if [[ -d "$APP_RESOURCES_DIR" ]]; then
  cp -R "$APP_RESOURCES_DIR/." "$APP/Contents/Resources/"
fi

# SwiftPM resource bundles are emitted next to the built binary.
PREFERRED_BUILD_DIR="$(dirname "$(build_product_path "$APP_NAME" "${ARCH_LIST[0]}")")"
shopt -s nullglob
SWIFTPM_BUNDLES=("${PREFERRED_BUILD_DIR}/${APP_NAME}_"*.bundle)
shopt -u nullglob
if [[ ${#SWIFTPM_BUNDLES[@]} -gt 0 ]]; then
  for bundle in "${SWIFTPM_BUNDLES[@]}"; do
    cp -R "$bundle" "$APP/Contents/Resources/"
    # Sem dados da maquina de build (SDK, Xcode, sistema) e com o identificador do app.
    plist="$APP/Contents/Resources/$(basename "$bundle")/Contents/Info.plist"
    if [[ -f "$plist" ]]; then
      for key in $(plutil -p "$plist" | grep -oE '"(DT[A-Za-z]+|BuildMachineOSBuild)"' | tr -d '"'); do
        /usr/libexec/PlistBuddy -c "Delete :$key" "$plist"
      done
      plutil -replace CFBundleIdentifier -string "${BUNDLE_ID}.resources" "$plist"
    fi
  done
fi

# Embed frameworks if any exist in the build folder.
FRAMEWORK_DIRS=("$PREFERRED_BUILD_DIR")
for dir in "${FRAMEWORK_DIRS[@]}"; do
  if compgen -G "${dir}/*.framework" >/dev/null; then
    cp -R "${dir}/"*.framework "$APP/Contents/Frameworks/"
    chmod -R a+rX "$APP/Contents/Frameworks"
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/$APP_NAME"
    break
  fi
done

if [[ -f "$ICON_TARGET" ]]; then
  cp "$ICON_TARGET" "$APP/Contents/Resources/Icon.icns"
fi

# Nada da maquina de build no pacote: caminho do home, toolchain do Xcode ou
# credencial de conteudo (C2PA, que marca imagem gerada por IA) reprovam.
# grep sem -q le a saida inteira: com -q ele sai no primeiro achado, o produtor leva SIGPIPE e, com
# pipefail, o pipeline falha e a reprovacao nao acontece.
if strings -a "$APP_BINARY" | grep -F "$HOME" >/dev/null; then
  echo "ERROR: binario contem caminho de $HOME; empacotamento reprovado." >&2
  exit 1
fi
if otool -l "$APP_BINARY" | grep '\.xctoolchain/' >/dev/null; then
  echo "ERROR: binario ainda aponta para o toolchain do Xcode; empacotamento reprovado." >&2
  exit 1
fi
if grep -rlaE 'c2pa|caBX' "$APP/Contents/Resources" >/dev/null 2>&1; then
  echo "ERROR: recurso com metadados C2PA em $APP/Contents/Resources; empacotamento reprovado." >&2
  exit 1
fi
# Sem dados de uso: o app cria o banco vazio na primeira abertura. Banco, copia, historico de
# sessao ou preferencias dentro do pacote reprovam.
DADOS=$(find "$APP" \( -iname '*.sqlite*' -o -iname '*.db' -o -iname '*-wal' -o -iname '*-shm' \
  -o -iname '*.vscdb' -o -iname '*.jsonl' -o -iname '*.lzfse' -o -iname 'settings.json*' \
  -o -iname 'erros.json' -o -iname 'deteccao.json' -o -iname '*usage-cache*' \) -print)
if [[ -n "$DADOS" ]]; then
  echo "ERROR: dados de uso dentro do pacote; empacotamento reprovado:" >&2
  echo "$DADOS" >&2
  exit 1
fi

# Ensure contents are writable before stripping attributes and signing.
chmod -R u+w "$APP"

# Strip extended attributes to prevent AppleDouble files that break code sealing.
xattr -cr "$APP"
find "$APP" -name '._*' -delete

ENTITLEMENTS_DIR="$ROOT/.build/entitlements"
DEFAULT_ENTITLEMENTS="$ENTITLEMENTS_DIR/${APP_NAME}.entitlements"
mkdir -p "$ENTITLEMENTS_DIR"

APP_ENTITLEMENTS=${APP_ENTITLEMENTS:-$DEFAULT_ENTITLEMENTS}
if [[ ! -f "$APP_ENTITLEMENTS" ]]; then
  cat > "$APP_ENTITLEMENTS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <!-- Add entitlements here if needed. -->
</dict>
</plist>
PLIST
fi

if [[ "$SIGNING_MODE" == "adhoc" || -z "$APP_IDENTITY" ]]; then
  CODESIGN_ARGS=(--force --sign "-")
else
  CODESIGN_ARGS=(--force --timestamp --options runtime --sign "$APP_IDENTITY")
fi

# Sign embedded frameworks and their nested binaries before the app bundle.
sign_frameworks() {
  local fw
  for fw in "$APP/Contents/Frameworks/"*.framework; do
    if [[ ! -d "$fw" ]]; then
      continue
    fi
    while IFS= read -r -d '' bin; do
      codesign "${CODESIGN_ARGS[@]}" "$bin"
    done < <(find "$fw" -type f -perm -111 -print0)
    codesign "${CODESIGN_ARGS[@]}" "$fw"
  done
}
sign_frameworks

codesign "${CODESIGN_ARGS[@]}" \
  --entitlements "$APP_ENTITLEMENTS" \
  "$APP"

echo "Created $APP"

# Artefatos de distribuicao: zip do app, dmg com atalho para Applications e o
# zip do dmg. Desligue com MAKE_ARCHIVES=0 quando so o bundle interessar.
if [[ "${MAKE_ARCHIVES:-1}" == "1" ]]; then
  ARCHIVE_BASE="${APP_NAME}-${MARKETING_VERSION}"
  ZIP_PATH="$ROOT/${ARCHIVE_BASE}.zip"
  DMG_PATH="$ROOT/${ARCHIVE_BASE}.dmg"
  DMG_ZIP_PATH="$ROOT/${ARCHIVE_BASE}.dmg.zip"
  rm -f "$ZIP_PATH" "$DMG_PATH" "$DMG_ZIP_PATH"

  # Arquivos sem dono, grupo, atributos estendidos nem hora do build: datas fixas e zip -X.
  normalizar() { find "$1" -exec touch -h -t 202601010000 {} +; }
  zip_anonimo() { (cd "$(dirname "$1")" && zip -q -X -r -y "$2" "$(basename "$1")"); }
  normalizar "$APP"
  zip_anonimo "$APP" "$ZIP_PATH"

  STAGE=$(mktemp -d)
  trap 'rm -rf "$STAGE"' EXIT
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  # O DMG leva so o app e o atalho: nenhum banco ou outro arquivo ao lado.
  if [[ $(ls -A "$STAGE" | sort | tr '\n' '|') != $(printf '%s\n' Applications "${APP_NAME}.app" | sort | tr '\n' '|') ]]; then
    echo "ERROR: conteudo inesperado no DMG: $(ls -A "$STAGE" | tr '\n' ' ')" >&2
    exit 1
  fi
  normalizar "$STAGE"
  hdiutil create -volname "${APP_NAME} ${MARKETING_VERSION}" -srcfolder "$STAGE" \
    -ov -format UDZO "$DMG_PATH" >/dev/null
  xattr -c "$DMG_PATH"
  touch -t 202601010000 "$DMG_PATH"
  rm -rf "$STAGE"
  trap - EXIT

  zip_anonimo "$DMG_PATH" "$DMG_ZIP_PATH"

  echo "Created $ZIP_PATH"
  echo "Created $DMG_PATH"
  echo "Created $DMG_ZIP_PATH"
fi

# Verificacao de abertura: um app que nao abre nao esta entregue. Copia o
# bundle para um diretorio temporario, abre, confirma que continua vivo e que
# nenhum relatorio de falha novo apareceu. SMOKE_TEST=0 desliga.
if [[ "${SMOKE_TEST:-1}" == "1" ]]; then
  SMOKE_DIR=$(mktemp -d)
  SMOKE_APP="$SMOKE_DIR/$APP_NAME.app"
  cp -R "$APP" "$SMOKE_APP"
  REPORTS="$HOME/Library/Logs/DiagnosticReports"
  before=0
  [[ -d "$REPORTS" ]] && before=$(ls "$REPORTS" | grep -ci "$APP_NAME" || true)
  open -n "$SMOKE_APP"
  sleep "${SMOKE_SECONDS:-12}"
  pid=$(pgrep -f "$SMOKE_APP/Contents/MacOS/$APP_NAME" | head -1 || true)
  after=0
  [[ -d "$REPORTS" ]] && after=$(ls "$REPORTS" | grep -ci "$APP_NAME" || true)
  if [[ -z "$pid" ]]; then
    echo "ERROR: $APP_NAME nao permaneceu aberto; empacotamento reprovado." >&2
    rm -rf "$SMOKE_DIR"
    exit 1
  fi
  if [[ "$after" -gt "$before" ]]; then
    echo "ERROR: novo relatorio de falha em $REPORTS; empacotamento reprovado." >&2
    kill "$pid" 2>/dev/null || true
    rm -rf "$SMOKE_DIR"
    exit 1
  fi
  kill "$pid" 2>/dev/null || true
  rm -rf "$SMOKE_DIR"
  echo "Smoke test: $APP_NAME abriu e permaneceu vivo por ${SMOKE_SECONDS:-12}s"
fi
