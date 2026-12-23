#!/bin/bash
# Refreshes Resources/adult.txt: the most visited adult sites of StevenBlack/hosts (see THIRD_PARTY.md), about 5,000 names.
# Short on purpose: the hosts file of Windows slows every lookup down from about 10,000.
set -eo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; SITES=480
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
curl -fsSL https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/porn-only/hosts |
  awk '$1 == "0.0.0.0" && $2 != "0.0.0.0" { print tolower($2) }' > "$T/all"
[ "$(wc -l < "$T/all")" -gt 10000 ] || { echo "The download is too short, keeping the old list."; exit 1; }
curl -fsSL https://tranco-list.eu/top-1m.csv.zip -o "$T/rank.zip"; unzip -qo "$T/rank.zip" -d "$T"
[ "$(wc -l < "$T/top-1m.csv")" -gt 500000 ] || { echo "The ranking is too short, keeping the old list."; exit 1; }
grep -v '^#' "$ROOT/Resources/adult-popular.txt" > "$T/popular"
# On the list upstream, but not adult sites, or only advertising
cat > "$T/skip" <<'S'
1337x.to
4chan.org
booth.pm
chomikuj.pl
ekstrabladet.dk
exoclick.com
eyny.com
fastpic.ru
hotpic.cc
imagetwist.com
imagevenue.com
juicyads.com
kinopoisk.ru
melonbooks.co.jp
pixhost.to
popcash.net
postimage.org
radikal.ru
refinery29.com
rutor.info
trafficjunky.com
trafficjunky.net
tsyndicate.com
yandex.by
S
tr -d '\r' < "$T/top-1m.csv" | cut -d, -f2 |
  awk -v n="$SITES" 'FILENAME == ARGV[1] { ok[$0]; next } FILENAME != "-" { no[$0]; next } $0 in ok && !($0 in no) && k < n { print; k++ }' "$T/all" "$T/popular" "$T/skip" - > "$T/sites"
SUB="www m mobile ar az be bg bn ca cn cs cz da de dk el en es et fa fi fr gr he hi hr hu id in it ja jp ka kk ko kr lt lv ms nl no pl pt br ro rs rt ru se sk sl sr sv th tl tr ua uk us uz vi vn zh"
{ while read -r d; do echo "$d"; for s in $SUB; do echo "$s.$d"; done; done < "$T/popular"
  while read -r d; do echo "$d"; echo "www.$d"; echo "m.$d"; done < "$T/sites"; } | LC_ALL=C sort -u > "$T/new"
cat "$T/new" > "$ROOT/Resources/adult.txt"
echo "$(wc -l < "$T/new" | tr -d ' ') names, $(cat "$T/popular" "$T/sites" | wc -l | tr -d ' ') sites"
