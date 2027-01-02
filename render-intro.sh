#!/usr/bin/env bash
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Render a zoom intro video from a wallpaper with FFmpeg. The clip starts slightly
#              closer and ends on the exact wallpaper, so Omarchy hands over without a jump.
# Modified: 2027-01-02

set -euo pipefail

usage() {
  cat <<'EOF'
Usage: render-intro.sh THEME [options]
       render-intro.sh --input IMAGE --out FILE.mp4 [options]

Themes with a zoom intro: azure-automaton, azure-desert, cinnabar-court, duskberth,
                          forgotten-bride, frost-echo, halflight, hearthstride,
                          heron-pointer, jade-encore, lotus-standby, mercury-sentry,
                          night-broth, oppacrypt, oxide-siren, redshift-reverie,
                          solitary-vigil, starkeep, umber-ebb
A theme name writes to its installed backgrounds/intros/ folder, where Omarchy plays it.

Options:
  --input IMAGE     Wallpaper to read
  --out FILE        Video to write
  --res WxH         Resolution (default: 2560x1440)
  --fps N           Frame rate (default: 60)
  --duration SEC    Length in seconds (default: 5)
  --zoom FACTOR     Zoom at the start, above 1 and up to 2 (default: 1.12, or set by the theme)
  --focus X,Y       Point to zoom out from, 0 to 1 (default: 0.5,0.5, or set by the theme)
  --crf N           H.264 quality, lower is better and larger (default: 17, or set by the theme)
  --preview FILE    Also write a small looping WebP
  --dry-run         Print the FFmpeg command and change nothing
  -h, --help        Show this help message
EOF
}

die() { printf 'Error: %s\n' "$1" >&2; exit 1; }

THEME="" INPUT="" OUT="" RES="2560x1440" FPS="60" DURATION="5" ZOOM=""
FOCUS="" CRF="" PREVIEW="" DRY_RUN=0
while (( $# > 0 )); do
  case "$1" in
    --input|--out|--res|--fps|--duration|--zoom|--focus|--crf|--preview)
      [[ $# -ge 2 ]] || die "$1 needs a value"
      case "$1" in
        --input) INPUT="$2" ;; --out) OUT="$2" ;; --res) RES="$2" ;; --fps) FPS="$2" ;;
        --duration) DURATION="$2" ;; --zoom) ZOOM="$2" ;; --focus) FOCUS="$2" ;;
        --crf) CRF="$2" ;; --preview) PREVIEW="$2" ;;
      esac
      shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *) [[ -z "$THEME" ]] || die "give one theme only"; THEME="$1"; shift ;;
  esac
done

if [[ -n "$THEME" ]]; then
  case "$THEME" in
    azure-automaton) : "${FOCUS:=0.58,0.54}" "${CRF:=21}" ;;
    azure-desert) : "${FOCUS:=0.74,0.68}" "${CRF:=19}" ;;
    cinnabar-court) : "${FOCUS:=0.71,0.52}" ;;
    duskberth) : "${FOCUS:=0.58,0.56}" "${CRF:=21}" ;;
    forgotten-bride) : "${FOCUS:=0.68,0.28}" ;;
    frost-echo) : "${FOCUS:=0.66,0.58}" ;;
    halflight) : "${FOCUS:=0.78,0.55}" ;;
    hearthstride) : "${FOCUS:=0.47,0.60}" "${CRF:=21}" ;;
    heron-pointer) : "${FOCUS:=0.64,0.36}" ;;
    jade-encore) : "${FOCUS:=0.71,0.38}" ;;
    lotus-standby) : "${FOCUS:=0.62,0.66}" ;;
    mercury-sentry) : "${FOCUS:=0.73,0.44}" ;;
    night-broth) : "${FOCUS:=0.80,0.70}" "${ZOOM:=1.08}" "${CRF:=19}" ;;
    oppacrypt) : "${FOCUS:=0.69,0.50}" ;;
    oxide-siren) : "${FOCUS:=0.66,0.48}" ;;
    redshift-reverie) : "${FOCUS:=0.785,0.600}" ;;
    solitary-vigil) : "${FOCUS:=0.26,0.62}" ;;
    starkeep) : "${FOCUS:=0.78,0.20}" ;;
    umber-ebb) : "${FOCUS:=0.66,0.70}" "${CRF:=19}" ;;
    *) die "no zoom intro for \"$THEME\". Use --input and --out for another wallpaper." ;;
  esac
  DIR="$HOME/.config/omarchy/themes/$THEME/backgrounds"
  if [[ -z "$INPUT" && -f "$DIR/01-$THEME.jpg" ]]; then
    INPUT="$DIR/01-$THEME.jpg"
  elif [[ -z "$INPUT" && -f "$DIR/01-$THEME.png" ]]; then
    INPUT="$DIR/01-$THEME.png"
  fi
  : "${INPUT:=$DIR/01-$THEME.jpeg}" "${OUT:=$DIR/intros/01-$THEME.mp4}"
fi
[[ -n "$INPUT" && -n "$OUT" ]] || { usage >&2; exit 1; }
: "${FOCUS:=0.5,0.5}" "${ZOOM:=1.12}" "${CRF:=17}"

NUM='[0-9]+([.][0-9]+)?'
[[ -f "$INPUT" ]] || die "wallpaper not found: $INPUT"
[[ "$RES" =~ ^([1-9][0-9]{2,4})x([1-9][0-9]{2,4})$ ]] || die "invalid --res: $RES"
W="${BASH_REMATCH[1]}" H="${BASH_REMATCH[2]}"
(( W % 2 == 0 && H % 2 == 0 )) || die "--res needs even numbers"
[[ "$FPS" =~ ^[1-9][0-9]{0,2}$ ]] || die "invalid --fps: $FPS"
[[ "$CRF" =~ ^[0-9]{1,2}$ ]] || die "invalid --crf: $CRF"
[[ "$DURATION" =~ ^$NUM$ && "$ZOOM" =~ ^$NUM$ ]] || die "--duration and --zoom need numbers"
[[ "$FOCUS" =~ ^(0([.][0-9]+)?|1([.]0+)?),(0([.][0-9]+)?|1([.]0+)?)$ ]] || die "invalid --focus: $FOCUS"
awk -v z="$ZOOM" -v d="$DURATION" 'BEGIN { exit !(z > 1 && z <= 2 && d >= 0.5 && d <= 30) }' ||
  die "--zoom must be above 1 and up to 2, --duration from 0.5 to 30"
command -v ffmpeg >/dev/null || die "ffmpeg is not installed"

FRAMES="$(awk -v d="$DURATION" -v f="$FPS" 'BEGIN { print int(d * f + 0.5) }')"
DELTA="$(awk -v z="$ZOOM" 'BEGIN { printf "%.6f", z - 1 }')"
# zoompan moves in whole input pixels. A 3x larger canvas hides those steps.
SW=$(( W * 3 )) SH=$(( H * 3 ))
VF="scale=${SW}:${SH}:force_original_aspect_ratio=increase:flags=lanczos,crop=${SW}:${SH}"
VF+=",zoompan=z='1+${DELTA}*pow(1-on/$(( FRAMES - 1 ))\,3)'"
VF+=":x='(iw-iw/zoom)*${FOCUS%,*}':y='(ih-ih/zoom)*${FOCUS#*,}':d=${FRAMES}:s=${W}x${H}:fps=${FPS}"
VF+=",scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=yuv420p,setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709:range=tv"

# Write next to the target first, so a failed render never replaces a working intro.
PART="${OUT%.mp4}.part.mp4"
CMD=(ffmpeg -y -hide_banner -loglevel error -stats -i "$INPUT" -vf "$VF" -frames:v "$FRAMES"
  -an -c:v libx264 -preset medium -crf "$CRF" -pix_fmt yuv420p
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -movflags +faststart "$PART")

if (( DRY_RUN )); then
  printf '[dry-run] Would write %s\n[dry-run]' "$OUT"
  printf ' %q' "${CMD[@]}"
  printf '\n'
  exit 0
fi

mkdir -p "$(dirname "$OUT")"
trap '[[ ! -f "$PART" ]] || unlink "$PART"' EXIT
"${CMD[@]}"
mv "$PART" "$OUT"
printf 'Wrote %s\n' "$OUT"

if [[ -n "$PREVIEW" ]]; then
  mkdir -p "$(dirname "$PREVIEW")"
  ffmpeg -y -hide_banner -loglevel error -i "$OUT" \
    -vf "fps=16,scale=768:-2:flags=lanczos,tpad=stop_mode=clone:stop_duration=0.8" \
    -c:v libwebp -lossless 0 -compression_level 5 -q:v 65 -loop 0 "$PREVIEW"
  printf 'Wrote %s\n' "$PREVIEW"
fi
