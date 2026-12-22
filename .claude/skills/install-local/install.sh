#!/bin/bash
# Installs build/ through the system password dialog and compares the result.
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"; SUP="/Library/Application Support/Mast"
[ -d "$ROOT/build/Mast.app" ] || { echo "Run ./scripts/build.sh first"; exit 1; }
T="$(mktemp -d)"; T="$(cd "$T" && pwd -P)"; trap 'rm -rf "$T"' EXIT   # the process behind the dialog may not read the Desktop
mkdir "$T/build"; cp -R "$ROOT/build/Mast.app" "$ROOT/build/blockd" "$T/build/"; cp -R "$ROOT/Resources" "$ROOT/scripts" "$T/"
cp "$SUP/blocks.json" "$T/before.json" 2>/dev/null
osascript -e "do shell script \"/bin/bash '$T/scripts/install.sh' 2>&1\" with prompt \"Mast: install the new version\" with administrator privileges" || exit 1
sleep 3; F=0
ok() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; F=1; fi; }
ok "daemon is the new one" 'cmp -s "$ROOT/build/blockd" "$SUP/blockd"'
ok "settings kept" '[ ! -f "$T/before.json" ] || cmp -s "$T/before.json" "$SUP/blocks.json"'
ok "daemon runs" 'pgrep -f "$SUP/blockd" >/dev/null'
ok "app runs" 'pgrep -f /Applications/Mast.app/Contents/MacOS/mast >/dev/null'
exit $F
