#!/usr/bin/env bash
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Install or remove the Fastfetch layout of a 0xWulf Omarchy theme, with a
#              theme-set hook that switches the layout when you switch themes.
# Modified: 2027-01-02

set -euo pipefail

THEMES="azure-automaton azure-desert cinnabar-court duskberth forgotten-bride frost-echo halflight hearthstride heron-pointer jade-encore kiri-kage lotus-standby mercury-sentry mochen mumen night-broth oppacrypt oxide-siren redshift-reverie sekigan solitary-vigil starkeep sumika umber-ebb"

usage() {
  cat <<EOF
Usage: fastfetch-theme.sh install|uninstall THEME [options]

Themes: $THEMES

Options:
  --compact     Use the small layout, for laptops and small terminals (61 columns, 18 rows)
  --light       Kiri-kage only: use the layout for its light Ghostty theme
  --source DIR  Read the layout files from DIR (default: the installed theme, then GitHub)
  --dry-run     Print the actions and change nothing
  -h, --help    Show this help message
EOF
}

die() { printf 'Error: %s\n' "$1" >&2; exit 1; }

ACTION="" SLUG="" SOURCE="" COMPACT="" LIGHT=0 DRY_RUN=0
while (( $# > 0 )); do
  case "$1" in
    install|uninstall) ACTION="$1"; shift ;;
    --compact) COMPACT="-compact"; shift ;;
    --light) LIGHT=1; shift ;;
    --source) [[ $# -ge 2 ]] || die "--source needs a folder"; SOURCE="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *) [[ -z "$SLUG" ]] || die "give one theme only"; SLUG="$1"; shift ;;
  esac
done

[[ -n "$ACTION" && -n "$SLUG" ]] || { usage >&2; exit 1; }
[[ " $THEMES " == *" $SLUG "* ]] || die "unknown theme: $SLUG (choose from: $THEMES)"

FF_DIR="$HOME/.config/fastfetch"
FF_CONFIG="$FF_DIR/config.jsonc"
FF_DEFAULT="$FF_DIR/default.jsonc"
DEST="$FF_DIR/themes/$SLUG"
HOOK_DIR="$HOME/.config/omarchy/hooks/theme-set.d"
HOOK_FILE="$HOOK_DIR/25-fastfetch-theme"

FILES=("config$COMPACT.jsonc" "logo$COMPACT.txt")
[[ "$SLUG" == "kiri-kage" ]] && FILES+=("config$COMPACT-dark.jsonc" "logo$COMPACT-dark.txt")

if [[ "$ACTION" == "uninstall" ]]; then
  if (( DRY_RUN )); then
    printf '[dry-run] Would remove the layout files in %s\n' "$DEST"
    printf '[dry-run] Would restore %s if %s is active\n' "$FF_DEFAULT" "$SLUG"
    exit 0
  fi
  if [[ -L "$FF_CONFIG" && "$(readlink "$FF_CONFIG")" == "$DEST/"* ]]; then
    if [[ -f "$FF_DEFAULT" ]]; then
      ln -sfn "$FF_DEFAULT" "$FF_CONFIG"
    else
      unlink "$FF_CONFIG"
    fi
  fi
  for f in {config,logo}{,-compact}{,-dark}.{jsonc,txt}; do
    if [[ -f "$DEST/$f" ]]; then unlink "$DEST/$f"; fi
  done
  if [[ -d "$DEST" ]]; then rmdir --ignore-fail-on-non-empty "$DEST"; fi
  # The hook is shared. Remove it only when no theme layout is left.
  if [[ -f "$HOOK_FILE" && -z "$(find "$FF_DIR/themes" -mindepth 1 -maxdepth 1 -type d 2>/dev/null)" ]]; then
    unlink "$HOOK_FILE"
  fi
  printf 'Removed the %s Fastfetch layout.\n' "$SLUG"
  exit 0
fi

case "$SLUG" in
  azure-automaton|frost-echo) REPO="omarchy-$SLUG" ;;
  *) REPO="omarchy-$SLUG-theme" ;;
esac
RAW="https://raw.githubusercontent.com/hexawulf/$REPO/main/extras/fastfetch"
LOCAL="$HOME/.config/omarchy/themes/$SLUG/extras/fastfetch"

# An installed theme that is not up to date can lack the compact files. Then use GitHub.
if [[ -z "$SOURCE" && -f "$LOCAL/${FILES[0]}" ]]; then SOURCE="$LOCAL"; fi
if [[ -n "$SOURCE" ]]; then
  for f in "${FILES[@]}"; do [[ -f "$SOURCE/$f" ]] || die "missing file: $SOURCE/$f"; done
fi

if (( DRY_RUN )); then
  printf '[dry-run] Would copy %s from %s to %s\n' "${FILES[*]}" "${SOURCE:-$RAW}" "$DEST"
  printf '[dry-run] Would keep your current layout as %s\n' "$FF_DEFAULT"
  printf '[dry-run] Would install the hook %s\n' "$HOOK_FILE"
  exit 0
fi

STAGE="$(mktemp -d)"
trap 'find "$STAGE" -mindepth 1 -delete; rmdir "$STAGE"' EXIT
for f in "${FILES[@]}"; do
  if [[ -n "$SOURCE" ]]; then
    cp "$SOURCE/$f" "$STAGE/$f"
  else
    curl -fsSL --max-time 30 "$RAW/$f" -o "$STAGE/$f" || die "could not download $RAW/$f"
  fi
done
# Kiri-kage is a dark theme with an optional light terminal.
ACTIVE="config$COMPACT.jsonc"
if [[ "$SLUG" == "kiri-kage" && "$LIGHT" -eq 0 ]]; then ACTIVE="config$COMPACT-dark.jsonc"; fi

mkdir -p "$DEST" "$HOOK_DIR"
if [[ -f "$FF_CONFIG" && ! -L "$FF_CONFIG" && ! -f "$FF_DEFAULT" ]]; then
  cp -a "$FF_CONFIG" "$FF_DEFAULT"
fi
for f in "${FILES[@]}"; do install -m 644 "$STAGE/$f" "$DEST/$f"; done
# The hook links config.jsonc, so the chosen layout gets that name.
if [[ "$ACTIVE" != "config.jsonc" ]]; then install -m 644 "$STAGE/$ACTIVE" "$DEST/config.jsonc"; fi

cat > "$STAGE/hook" <<'EOF'
#!/usr/bin/env bash
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Omarchy theme-set hook. Points ~/.config/fastfetch/config.jsonc at the layout
#              of the active theme, or at default.jsonc when the theme has none.
# Modified: 2026-12-23

set -euo pipefail

SLUG="${1:-}"
STATE="$HOME/.local/state/omarchy/current/theme.name"
if [[ -z "$SLUG" && -f "$STATE" ]]; then SLUG="$(<"$STATE")"; fi
SLUG="${SLUG,,}"
SLUG="${SLUG// /-}"

FF_DIR="$HOME/.config/fastfetch"
FF_CONFIG="$FF_DIR/config.jsonc"
FF_DEFAULT="$FF_DIR/default.jsonc"

# Keep a config that this hook does not manage.
if [[ -f "$FF_CONFIG" && ! -L "$FF_CONFIG" && ! -f "$FF_DEFAULT" ]]; then
  cp -a "$FF_CONFIG" "$FF_DEFAULT"
fi

if [[ -n "$SLUG" && -f "$FF_DIR/themes/$SLUG/config.jsonc" ]]; then
  ln -sfn "$FF_DIR/themes/$SLUG/config.jsonc" "$FF_CONFIG"
elif [[ -f "$FF_DEFAULT" ]]; then
  ln -sfn "$FF_DEFAULT" "$FF_CONFIG"
elif [[ -L "$FF_CONFIG" ]]; then
  # No default: go back to the built-in Fastfetch layout.
  unlink "$FF_CONFIG"
fi
EOF
install -m 755 "$STAGE/hook" "$HOOK_FILE"
"$HOOK_FILE"

printf 'Installed the %s%s Fastfetch layout in %s\n' "$SLUG" "${COMPACT:+ compact}" "$DEST"
printf 'Fastfetch uses it while the theme is active.\n'
