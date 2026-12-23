#!/usr/bin/env bash
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Play an intro video once on the wallpaper layer, to test a new render.
#              Omarchy plays installed intros by itself and does not need this script.
# Modified: 2026-12-23

set -euo pipefail

usage() { printf 'Usage: play-intro.sh VIDEO.mp4 [--dry-run]\n'; }

VIDEO="" DRY_RUN=0
while (( $# > 0 )); do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) printf 'Error: unknown option: %s\n' "$1" >&2; exit 1 ;;
    *) VIDEO="$1"; shift ;;
  esac
done
[[ -n "$VIDEO" ]] || { usage >&2; exit 1; }
[[ -f "$VIDEO" ]] || { printf 'Error: video not found: %s\n' "$VIDEO" >&2; exit 1; }

if command -v owe >/dev/null && timeout 2 owe status >/dev/null 2>&1; then
  CMD=(owe intro --start first-frame "$VIDEO")
elif command -v mpvpaper >/dev/null && command -v ffprobe >/dev/null; then
  SECONDS_LONG="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$VIDEO")"
  CMD=(timeout "$(awk -v d="$SECONDS_LONG" 'BEGIN { printf "%.2f", d + 0.25 }')"
    mpvpaper -o "no-audio no-loop" ALL "$VIDEO")
else
  printf 'Error: this needs the Omarchy wallpaper engine (owe), or mpvpaper and ffprobe.\n' >&2
  exit 1
fi

if (( DRY_RUN )); then
  printf '[dry-run]'
  printf ' %q' "${CMD[@]}"
  printf '\n'
  exit 0
fi

STATUS=0
"${CMD[@]}" || STATUS=$?
# timeout ends mpvpaper with 124 after the clip, which is the normal end.
[[ "${CMD[0]}" == "timeout" && "$STATUS" -eq 124 ]] && STATUS=0
exit "$STATUS"
