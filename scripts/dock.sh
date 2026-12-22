#!/bin/bash
# Rebuilds the Dock icons, with an empty spacer between groups.
# Apps that aren't installed are skipped.
set -euo pipefail

# The layout is built in a temporary file and applied in one go. A Dock that
# restarted moments ago is still saving its own state and would overwrite the
# change, so wait until it has been running for a while.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
plist="$work/dock.plist"
defaults export com.apple.dock "$plist"

dock() { dockutil --no-restart "$@" "$plist" >/dev/null; }
# Names in order; a spacer has no name and shows up as an empty line
layout() {
  local i count
  count="$(plutil -extract persistent-apps raw -o - "$1")"
  for ((i = 0; i < count; i++)); do
    plutil -extract "persistent-apps.$i.tile-data.file-label" raw -o - "$1" 2>/dev/null || echo
  done
}
wait_for_dock() {
  local _
  for _ in $(seq 30); do
    # etime looks like 00:12, or longer once the Dock has run for over a minute
    case "$(ps -o etime= -p "$(pgrep -x -u "$UID" Dock | head -1)" 2>/dev/null | tr -d ' ')" in
      '' | 00:0?) sleep 1 ;;
      *) return 0 ;;
    esac
  done
}

needs_spacer=false
group() {
  local app installed=()
  for app in "$@"; do
    [ -d "$app" ] && installed+=("$app")
  done
  [ ${#installed[@]} -gt 0 ] || return 0
  if $needs_spacer; then dock --add '' --type spacer --section apps; fi
  for app in "${installed[@]}"; do dock --add "$app"; done
  needs_spacer=true
}

dock --remove all

group "/System/Applications/Apps.app" \
      "/System/Applications/Mail.app" \
      "/Applications/Microsoft Outlook.app" \
      "/Applications/Microsoft Teams.app"
group "/Applications/Google Chrome.app" \
      "/Applications/Notion.app"
group "/System/Applications/Photos.app" \
      "/System/Applications/Calendar.app" \
      "/System/Applications/System Settings.app"
group "/Applications/Ghostty.app" \
      "/System/Applications/Utilities/Terminal.app" \
      "/Applications/Azure VPN Client.app"
group "/Applications/Spotify.app" \
      "/Applications/Granola.app"

dock --add "$HOME/Downloads" --view fan --display stack --sort dateadded --section others

for _ in 1 2 3; do
  wait_for_dock
  defaults import com.apple.dock "$plist"
  killall Dock 2>/dev/null || true
  sleep 1
  wait_for_dock
  defaults export com.apple.dock "$work/live.plist"
  [ "$(layout "$work/live.plist")" = "$(layout "$plist")" ] && exit 0
done
echo "The Dock layout did not stick. Try again with: ./setup.sh dock" >&2
exit 1
