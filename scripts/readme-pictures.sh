#!/bin/bash
# Redraws the pictures of the README from the app itself, with sample data. Needs ffmpeg for the GIF.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; S="$ROOT/build/screens"; OUT="$ROOT/docs/assets/readme"
"$ROOT/build/mast" --render "$S"; mkdir -p "$OUT"
sips -Z 256 "$S/icon.png" --out "$OUT/icon.png" >/dev/null
sips -Z 1000 "$S/sites.png" --out "$OUT/group.png" >/dev/null
sips -Z 1400 "$S/setup-2.png" --out "$OUT/setup.png" >/dev/null
sips -Z 1400 "$S/night.png" --out "$OUT/night.png" >/dev/null
sips -z 640 1280 "$S/social-preview.png" --out "$OUT/../social-preview.png" >/dev/null
ffmpeg -loglevel error -y -i "$S/pin.png" -vf "crop=600:870" "$OUT/pin.png"
cp "$S/menu.png" "$S/night-ticket.png" "$OUT/"
ffmpeg -loglevel error -y -i "$S/break.png" -vf "crop=1680:1120,scale=1400:-1" "$OUT/break.png"
# the tour: four screens, each fading into the next, and the last one back into the first
I=(); for f in overview blocks night break; do I+=(-loop 1 -t 3 -r 15 -i "$S/$f.png"); done; I+=(-loop 1 -t 1 -r 15 -i "$S/overview.png")
W="scale=1200:800,format=rgba"
ffmpeg -loglevel error -y "${I[@]}" -filter_complex "[0]$W[a];[1]$W[b];[2]$W[c];[3]crop=1680:1120,$W[d];[4]$W[e];
[a][b]xfade=duration=0.3:offset=2.7[x];[x][c]xfade=duration=0.3:offset=5.4[y];[y][d]xfade=duration=0.3:offset=8.1[z];[z][e]xfade=duration=0.3:offset=10.8,trim=end=11.1,split[p][q];
[p]palettegen=max_colors=96[pal];[q][pal]paletteuse=dither=none" "$OUT/tour.gif"
ls -l "$OUT" | awk 'NR>1 {print $5, $9}'
