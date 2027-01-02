#!/usr/bin/env bash
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Install or remove the Ghostty theme of a 0xWulf Omarchy theme, with a
#              theme-set hook that selects it when you switch themes.
# Modified: 2027-01-02

set -euo pipefail

THEMES="azure-automaton azure-desert cinnabar-court duskberth forgotten-bride frost-echo halflight hearthstride heron-pointer jade-encore kiri-kage lotus-standby mercury-sentry mochen mumen night-broth oppacrypt oxide-siren redshift-reverie sekigan solitary-vigil starkeep sumika umber-ebb"

usage() {
  cat <<EOF
Usage: ghostty-theme.sh install|uninstall THEME [options]

Themes: $THEMES

Options:
  --source DIR  Read the theme file from DIR (default: the installed theme, then GitHub)
  --dry-run     Print the actions and change nothing
  -h, --help    Show this help message
EOF
}

die() { printf 'Error: %s\n' "$1" >&2; exit 1; }

ACTION="" SLUG="" SOURCE="" DRY_RUN=0
while (( $# > 0 )); do
  case "$1" in
    install|uninstall) ACTION="$1"; shift ;;
    --source) [[ $# -ge 2 ]] || die "--source needs a folder"; SOURCE="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *) [[ -z "$SLUG" ]] || die "give one theme only"; SLUG="$1"; shift ;;
  esac
done

[[ -n "$ACTION" && -n "$SLUG" ]] || { usage >&2; exit 1; }
[[ " $THEMES " == *" $SLUG "* ]] || die "unknown theme: $SLUG (choose from: $THEMES)"

# File name of the Ghostty theme in extras/ghostty/ of the theme repository.
case "$SLUG" in
  azure-desert) NAME="Azure Desert" ;;
  kiri-kage) NAME="Kirikage" ;;
  mochen) NAME="Mochen" ;;
  mumen) NAME="Mumen" ;;
  redshift-reverie) NAME="Redshift Reverie" ;;
  sumika) NAME="Sumika" ;;
  *) NAME="$SLUG" ;;
esac
case "$SLUG" in
  azure-automaton|frost-echo) REPO="omarchy-$SLUG" ;;
  *) REPO="omarchy-$SLUG-theme" ;;
esac

RAW="https://raw.githubusercontent.com/hexawulf/$REPO/main/extras/ghostty/${NAME// /%20}"
LOCAL="$HOME/.config/omarchy/themes/$SLUG/extras/ghostty"
DEST="$HOME/.config/ghostty/themes/$NAME"
CONFIG="$HOME/.config/ghostty/config"
HOOK_FILE="$HOME/.config/omarchy/hooks/theme-set.d/20-ghostty-theme"
LINK="$HOME/.local/state/omarchy/current-ghostty-theme.conf"
BACKUP_DIR="$HOME/.local/state/omarchy-theme-extras/backups/$(date +%Y%m%d-%H%M%S)"
MARK="omarchy-ghostty-theme-hook-v1"
BEGIN="  # >>> $SLUG"
END="  # <<< $SLUG"

say() {
  if (( DRY_RUN )); then printf '[dry-run] %s\n' "$1"; else printf '%s\n' "$1"; fi
}

# Back up a file, then write the new content through it, so a symlink stays a symlink.
replace_content() {
  mkdir -p "$BACKUP_DIR"
  cp -L "$1" "$BACKUP_DIR/"
  printf '%s\n' "$2" > "$1"
}

# none: no hook. ours: the hook below. entry: another hook that already knows this theme.
# list: another hook with a theme list that can take an entry.
if [[ ! -f "$HOOK_FILE" ]]; then
  KIND="none"
elif grep -q "$MARK" "$HOOK_FILE"; then
  KIND="ours"
elif grep -qE "^[[:space:]]*$SLUG\)" "$HOOK_FILE"; then
  KIND="entry"
elif grep -qF "case \"\$THEME_SLUG\" in" "$HOOK_FILE" && grep -q "THEMES_DIR=" "$HOOK_FILE"; then
  KIND="list"
else
  KIND="unknown"
fi

if [[ "$ACTION" == "uninstall" ]]; then
  say "Remove $DEST"
  if (( ! DRY_RUN )) && [[ -f "$DEST" ]]; then unlink "$DEST"; fi
  if [[ "$KIND" == "entry" ]]; then
    if grep -qxF "$BEGIN" "$HOOK_FILE"; then
      say "Remove the $SLUG entry from $HOOK_FILE"
      if (( ! DRY_RUN )); then
        replace_content "$HOOK_FILE" \
          "$(awk -v b="$BEGIN" -v e="$END" '$0 == b { skip = 1 } !skip { print } $0 == e { skip = 0 }' "$HOOK_FILE")"
      fi
    else
      say "Keep $HOOK_FILE. This script did not add its $SLUG entry."
    fi
  fi
  # The hook stays for your other Ghostty themes. Run it to select the right colors again.
  if (( ! DRY_RUN )) && [[ "$KIND" != "unknown" && -x "$HOOK_FILE" ]]; then "$HOOK_FILE"; fi
  exit 0
fi

[[ "$KIND" != "unknown" ]] ||
  die "$HOOK_FILE has an unknown format. Copy the theme file by hand and set \"theme = $NAME\" in Ghostty."
if [[ -z "$SOURCE" && -f "$LOCAL/$NAME" ]]; then SOURCE="$LOCAL"; fi
[[ -z "$SOURCE" || -f "$SOURCE/$NAME" ]] || die "missing file: $SOURCE/$NAME"

say "Copy \"$NAME\" from ${SOURCE:-$RAW} to $DEST"
case "$KIND" in
  none|ours) say "Install the hook $HOOK_FILE" ;;
  list) say "Add a $SLUG entry to $HOOK_FILE (backup in $BACKUP_DIR)" ;;
  entry) say "Keep $HOOK_FILE. It already has a $SLUG entry." ;;
esac
ADD_INCLUDE=0
if ! grep -qsF "current-ghostty-theme.conf" "$CONFIG"; then
  ADD_INCLUDE=1
  say "Add a config-file line to $CONFIG (backup in $BACKUP_DIR)"
fi
if (( DRY_RUN )); then exit 0; fi

STAGE="$(mktemp -d)"
trap 'find "$STAGE" -mindepth 1 -delete; rmdir "$STAGE"' EXIT
if [[ -n "$SOURCE" ]]; then
  cp "$SOURCE/$NAME" "$STAGE/theme"
else
  curl -fsSL --max-time 30 "$RAW" -o "$STAGE/theme" || die "could not download $RAW"
fi

mkdir -p "$(dirname "$DEST")" "$(dirname "$HOOK_FILE")" "$(dirname "$LINK")"
install -m 644 "$STAGE/theme" "$DEST"

if [[ "$KIND" == "none" || "$KIND" == "ours" ]]; then
  cat > "$STAGE/hook" <<'EOF'
#!/usr/bin/env bash
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Omarchy theme-set hook. Points Ghostty at the file in ~/.config/ghostty/themes
#              that has the name of the active theme, or at the colors that Omarchy generates.
# Modified: 2026-12-24
# Marker: omarchy-ghostty-theme-hook-v1

set -euo pipefail

# "Redshift Reverie" and redshift-reverie are the same name here. So are Kirikage and kiri-kage.
plain() { local s="${1,,}"; s="${s// /}"; printf '%s' "${s//-/}"; }

STATE="$HOME/.local/state/omarchy"
THEME="${1:-}"
if [[ -z "$THEME" && -f "$STATE/current/theme.name" ]]; then THEME="$(<"$STATE/current/theme.name")"; fi

TARGET="$STATE/current/theme/ghostty.conf"
for file in "$HOME/.config/ghostty/themes"/*; do
  if [[ -f "$file" && "$(plain "${file##*/}")" == "$(plain "$THEME")" ]]; then TARGET="$file"; break; fi
done
ln -sfn "$TARGET" "$STATE/current-ghostty-theme.conf"

# Reload open Ghostty windows.
if command -v omarchy-restart-terminal >/dev/null; then
  omarchy-restart-terminal || true
else
  pkill -SIGUSR2 -x ghostty || true
fi
EOF
  install -m 755 "$STAGE/hook" "$HOOK_FILE"
elif [[ "$KIND" == "list" ]]; then
  replace_content "$HOOK_FILE" "$(awk -v b="$BEGIN" -v e="$END" -v s="$SLUG" -v n="$NAME" '
    { print }
    !done && index($0, "case \"$THEME_SLUG\" in") {
      print b; print "  " s ")"; print "    TARGET=\"$THEMES_DIR/" n "\""; print "    ;;"; print e; done = 1
    }' "$HOOK_FILE")"
fi

if (( ADD_INCLUDE )); then
  if [[ -f "$CONFIG" ]]; then mkdir -p "$BACKUP_DIR"; cp -L "$CONFIG" "$BACKUP_DIR/"; fi
  printf '\n# Colors of the active Omarchy theme (20-ghostty-theme hook)\nconfig-file = ?"~/.local/state/omarchy/current-ghostty-theme.conf"\n' >> "$CONFIG"
fi

"$HOOK_FILE"
printf 'Installed the %s Ghostty theme. Ghostty uses it while the theme is active.\n' "$SLUG"
