#!/usr/bin/env bash
# Downloads a proof run's videos and cuts them into labelled frame strips for review here.
# Usage: filmstrip.sh <run-id> <out-dir> [clip ...]
set -euo pipefail

R=vaperboy/ledger
RUN=${1:?run id}
OUT=${2:?out dir}
shift 2
ONLY=("$@")

ID=$(gh api "repos/$R/actions/runs/$RUN/artifacts" --jq '.artifacts[] | select(.name=="filmstrips") | .id')
if [ -z "$ID" ]; then
  echo "no filmstrips artifact in run $RUN" >&2
  exit 1
fi

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$OUT"
gh api "repos/$R/actions/artifacts/$ID/zip" > "$W/film.zip"
unzip -q "$W/film.zip" -d "$W/film"

written=()
while read -r M WIN S FPS _; do
  FPS=${FPS:-12}
  case "$M" in ''|\#*) continue ;; esac
  if [ ${#ONLY[@]} -gt 0 ]; then
    keep=0
    for c in "${ONLY[@]}"; do [ "$c" = "$M" ] && keep=1; done
    [ $keep -eq 1 ] || continue
  fi
  if [ ! -f "$W/film/$M.mp4" ]; then
    echo "skip $M: no video"
    continue
  fi
  # Each sheet holds 24 frames; the label is real (unslowed) time since the start of the cut.
  ffmpeg -loglevel error -y -sseof -$((WIN + 1)) -i "$W/film/$M.mp4" \
    -vf "fps=$FPS,scale=300:-2,drawtext=fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf:text='%{eif\:n*1000/($FPS*$S)\:d} ms':x=8:y=8:fontsize=20:fontcolor=white:box=1:boxcolor=black@0.6,tile=8x3:padding=4:color=black" \
    -q:v 4 "$OUT/$M-%02d.jpg"
  for f in "$OUT/$M"-[0-9][0-9].jpg; do
    [ -e "$f" ] && written+=("$f")
  done
  if [ -f "$W/film/$M.tail.txt" ]; then
    cp "$W/film/$M.tail.txt" "$OUT/$M.log.txt"
    written+=("$OUT/$M.log.txt")
  fi
done < "$W/film/film-list.txt"

printf '%s\n' "${written[@]}"
