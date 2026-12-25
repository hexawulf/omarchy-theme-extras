#!/usr/bin/env bash
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Turn the animated wallpaper loops of Omarchy themes off or on. The still
#              wallpaper and the intro stay. Works for every theme that has a loop.
# Modified: 2026-12-25

set -euo pipefail

usage() {
  cat <<EOF
Usage: loop.sh off|on|status [--dry-run]

  off        Show the still wallpaper after the intro. Uses less power.
  on         Play the animated wallpaper again.
  status     Show the current setting

Options:
  --dry-run  Print the actions and change nothing
  -h, --help Show this help message

The setting applies to all themes and stays after a restart or a theme update.
EOF
}

die() { printf 'Error: %s\n' "$1" >&2; exit 1; }

refresh_wallpaper() {
  if command -v owe >/dev/null; then timeout 5 owe refresh >/dev/null 2>&1 || true; fi
}

# Everything runs from main, so a download that stops halfway runs nothing.
main() {
  local action="" dry_run=0
  while (( $# > 0 )); do
    case "$1" in
      off|on|status) [[ -z "$action" ]] || die "give one action only"; action="$1" ;;
      --dry-run) dry_run=1 ;;
      -h|--help) usage; exit 0 ;;
      *) die "unknown option: $1 (use off, on or status)" ;;
    esac
    shift
  done
  [[ -n "$action" ]] || { usage >&2; exit 1; }

  local hook="$HOME/.config/omarchy/hooks/theme-set.d/30-loops-off"
  # Omarchy copies the active theme to this folder. The installed theme is not changed.
  local staged="$HOME/.local/state/omarchy/current/theme/backgrounds"

  if [[ -e "$hook" ]] && ! grep -q "omarchy-loops-off-hook-v1" "$hook"; then
    die "$hook is not from this script. Move it first."
  fi

  if [[ "$action" == "status" ]]; then
    if [[ -e "$hook" ]]; then printf 'Animated wallpapers are off.\n'; else printf 'Animated wallpapers are on.\n'; fi
    exit 0
  fi

  [[ -d "$HOME/.local/state/omarchy/current" ]] || die "no active Omarchy theme found"

  if (( dry_run )); then
    if [[ "$action" == "off" ]]; then
      printf '[dry-run] Would install the hook %s\n' "$hook"
      printf '[dry-run] Would rename %s/loops to loops-off\n' "$staged"
    else
      printf '[dry-run] Would remove the hook %s\n' "$hook"
      printf '[dry-run] Would rename %s/loops-off to loops\n' "$staged"
    fi
    exit 0
  fi

  if [[ "$action" == "off" ]]; then
    mkdir -p "$(dirname "$hook")"
    cat > "$hook" <<'HOOK'
#!/usr/bin/env bash
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Omarchy theme-set hook. Hides the animated wallpaper loops of the active theme.
#              Remove it with: loop.sh on
# Modified: 2026-12-25
# Marker: omarchy-loops-off-hook-v1

set -euo pipefail

STAGED="$HOME/.local/state/omarchy/current/theme/backgrounds"
if [[ -d "$STAGED/loops" && ! -e "$STAGED/loops-off" ]]; then
  mv "$STAGED/loops" "$STAGED/loops-off"
  if command -v owe >/dev/null; then timeout 5 owe refresh >/dev/null 2>&1 || true; fi
fi
HOOK
    chmod 755 "$hook"
    bash "$hook"
    printf 'Animated wallpapers are off. The still wallpaper shows after the intro.\n'
  else
    if [[ -e "$hook" ]]; then unlink "$hook"; fi
    if [[ -d "$staged/loops-off" && ! -e "$staged/loops" ]]; then
      mv "$staged/loops-off" "$staged/loops"
      refresh_wallpaper
    fi
    printf 'Animated wallpapers are on.\n'
  fi
}

main "$@"
