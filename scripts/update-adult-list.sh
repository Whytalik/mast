#!/bin/bash
# Refreshes Resources/adult.txt from StevenBlack/hosts (porn extension, see THIRD_PARTY.md).
set -eo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp)"; trap 'rm -f "$TMP"' EXIT
curl -fsSL https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/porn-only/hosts |
  awk '$1 == "0.0.0.0" && $2 != "0.0.0.0" { print tolower($2) }' > "$TMP"
[ "$(wc -l < "$TMP")" -gt 10000 ] || { echo "The download is too short, keeping the old list."; exit 1; }
SUB="www m mobile ar az be bg bn ca cn cs cz da de dk el en es et fa fi fr gr he hi hr hu id in it ja jp ka kk ko kr lt lv ms nl no pl pt br ro rs rt ru se sk sl sr sv th tl tr ua uk us uz vi vn zh"
grep -v '^#' "$ROOT/Resources/adult-popular.txt" | while read -r d; do echo "$d"; for s in $SUB; do echo "$s.$d"; done; done >> "$TMP"
LC_ALL=C sort -u -o "$TMP" "$TMP"
N=$(wc -l < "$TMP" | tr -d ' ')
cat "$TMP" > "$ROOT/Resources/adult.txt"
echo "$N domains"
