#!/bin/bash
# Sets up a Mac from scratch. Safe to run again at any time.
#   ./setup.sh              run every step
#   ./setup.sh link macos   run only the steps you name
set -euo pipefail

DOTFILES="$(cd "$(dirname "$0")" && pwd)"
BACKUP="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
STEPS="packages apps link node ai secrets ssh sudo macos dock"
EXTRA_STEPS="secrets_save secrets_restore" # only run when you name them
SECRETS_KIND="dotfiles"                    # marks the keys to back up, as their Kind in the Keychain
SECRETS_FILE="$HOME/Library/Mobile Documents/com~apple~CloudDocs/dotfiles/secrets.age"
WARNINGS=()

say()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; WARNINGS+=("$*"); }
ask()  { local reply; read -r -p "$1 [y/N] " reply; [[ "$reply" =~ ^[Yy] ]]; }

# link_file <file in repo> <destination>: an existing file is backed up first
link_file() {
  local src="$1" dest="$2"
  [ "$(readlink "$dest" 2>/dev/null)" = "$src" ] && return 0
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    local saved="$BACKUP/${dest#"$HOME"/}"
    mkdir -p "$(dirname "$saved")"
    chmod 700 "$HOME/.dotfiles-backup"
    mv "$dest" "$saved"
    echo "  backed up $dest"
  fi
  mkdir -p "$(dirname "$dest")"
  ln -s "$src" "$dest"
  echo "  linked $dest"
}

# seed_file <file in repo> <destination>: copied once, never overwritten
seed_file() {
  [ -e "$2" ] && return 0
  mkdir -p "$(dirname "$2")"
  cp "$1" "$2"
  echo "  created $2"
}

step_packages() {
  if [ ! -x /opt/homebrew/bin/brew ]; then
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
  eval "$(/opt/homebrew/bin/brew shellenv)"
  brew bundle --file="$DOTFILES/Brewfile" || warn "Some core packages failed to install"
}

# Lists the apps in Brewfile.apps that aren't installed yet, and installs the ones you tick
step_apps() {
  local line name token casks missing="" chosen picked=""
  if [ ! -t 0 ]; then warn "No terminal to choose apps in. Run: ./setup.sh apps"; return 0; fi
  command -v gum >/dev/null || brew install gum
  casks="$(brew list --cask -1)"
  while IFS= read -r line; do
    name="${line##* # }"
    token="$(cut -d'"' -f2 <<<"$line")"
    [ -d "/Applications/$name.app" ] && continue
    grep -qxF "$token" <<<"$casks" && continue
    missing+="$name"$'\n'
  done < <(grep -E '^(cask|mas) ' "$DOTFILES/Brewfile.apps")
  if [ -z "$missing" ]; then echo "  every app is already installed"; return 0; fi

  chosen="$(printf '%s' "$missing" | gum choose --no-limit --height 20 \
    --header "Apps to install: x ticks one, ctrl+a ticks all, enter confirms" \
    --cursor-prefix "[ ] " --unselected-prefix "[ ] " --selected-prefix "[x] ")" ||
    { warn "App selection cancelled. Run it again with: ./setup.sh apps"; return 0; }
  if [ -z "$chosen" ]; then echo "  no apps ticked"; return 0; fi

  while IFS= read -r name; do
    line="$(grep -E "^(cask|mas) .* # $name\$" "$DOTFILES/Brewfile.apps")"
    case "$line" in mas\ *) picked+='brew "mas"'$'\n' ;; esac
    picked+="$line"$'\n'
  done <<<"$chosen"
  printf '%s' "$picked" | brew bundle --file=- ||
    warn "Some apps failed to install. App Store apps need you to be signed in there."
}

step_link() {
  local file
  while IFS= read -r file; do
    link_file "$file" "$HOME/${file#"$DOTFILES"/home/}"
  done < <(find "$DOTFILES/home" -type f ! -name .DS_Store)
  chmod 700 "$HOME/.ssh"
  link_file "$DOTFILES/vscode/settings.json" "$HOME/Library/Application Support/Code/User/settings.json"
  git config --global --includes user.email >/dev/null ||
    warn "Git doesn't know who you are yet. Put your name and email in ~/.gitconfig.local"
}

step_node() {
  eval "$(fnm env --shell bash)"
  # Both versions are used by your projects. 24 is the default.
  fnm install 22 --corepack-enabled
  fnm install 24 --corepack-enabled
  fnm default 24
}

step_ai() {
  # Copied rather than linked, because both apps rewrite these files themselves
  seed_file "$DOTFILES/seeds/claude/settings.json" "$HOME/.claude/settings.json"
  seed_file "$DOTFILES/seeds/codex/config.toml" "$HOME/.codex/config.toml"
  if ! command -v claude >/dev/null && [ ! -x "$HOME/.local/bin/claude" ]; then
    curl -fsSL https://claude.ai/install.sh | bash
  fi
}

keychain_get() { security find-generic-password -a "$USER" -s "$1" -w 2>/dev/null; }

# keychain_set <name> <value>: given on stdin, so the value is in no process list. Never use
# "security ... -w" with its own prompt: it cuts what you paste at 128 characters.
keychain_set() {
  case "$2" in ''|*[[:space:]\"\'\\]*) warn "$1 is empty or has a space, quote or backslash in it: not saved"; return 1 ;; esac
  printf 'add-generic-password -U -a "%s" -s "%s" -D "%s" -w "%s"\n' "$USER" "$1" "$SECRETS_KIND" "$2" | security -i >/dev/null 2>&1 || true
  [ "$(keychain_get "$1")" = "$2" ] || { warn "$1 could not be saved to the Keychain"; return 1; }
  echo "  $1 is in the Keychain (${#2} characters)"
}

# The names of the keys marked for backup, separated by spaces. It reads no values.
keychain_names() {
  security dump-keychain 2>/dev/null | awk -v kind="$SECRETS_KIND" -v user="$USER" '
    function value(line) { sub(/^[^=]*="/, "", line); sub(/"$/, "", line); return line }
    function flush() { if (desc == kind && acct == user && svce != "") print svce; desc = acct = svce = "" }
    /^keychain:/ { flush() }
    /^    "desc"<blob>="/ { desc = value($0) }
    /^    "acct"<blob>="/ { acct = value($0) }
    /^    "svce"<blob>="/ { svce = value($0) }
    END { flush() }' | sort -u | paste -sd ' ' -
}

need_age() { command -v age >/dev/null || brew install age; }

# Fills this Mac's Keychain from the encrypted file in iCloud Drive, if it has no keys yet
step_secrets() {
  local names
  names="$(keychain_names)"
  if [ -n "$names" ]; then echo "  already in the Keychain: $names"; return 0; fi
  if [ -e "$SECRETS_FILE" ]; then step_secrets_restore; return 0; fi
  warn "No saved secrets in iCloud Drive. Sign in to iCloud and run ./setup.sh secrets, or add each key: ./setup.sh secret_add NAME"
}

# secret_add <name>: keeps a key in the Keychain, marked for backup. One already there can be marked as it is.
secret_add() {
  local value=""
  [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { echo "Usage: ./setup.sh secret_add NAME (letters, digits and _)"; exit 1; }
  if keychain_get "$1" >/dev/null; then echo "  $1 is in the Keychain: press Enter to keep its value"; fi
  read -r -s -p "  $1: " value; echo
  [ -n "$value" ] || value="$(keychain_get "$1")" || true
  keychain_set "$1" "$value" || exit 1
  echo "  Back it up with: ./setup.sh secrets_save"
}

# Encrypts this Mac's secrets with a passphrase, into iCloud Drive
step_secrets_save() {
  local names name value plain="" dir
  dir="$(dirname "$SECRETS_FILE")"
  if [ ! -d "$(dirname "$dir")" ]; then warn "iCloud Drive is off on this Mac: nothing saved"; return 0; fi
  names="$(keychain_names)"
  if [ -z "$names" ]; then warn "No keys to save. Add one with: ./setup.sh secret_add NAME"; return 0; fi
  echo "  to save: $names"
  for name in $names; do
    value="$(keychain_get "$name")" || { warn "$name could not be read from the Keychain: nothing saved"; return 0; }
    plain+="$name=$value"$'\n'
  done
  if [ -e "$SECRETS_FILE" ]; then ask "Replace the secrets saved in iCloud Drive with this Mac's?" || return 0; fi
  need_age
  mkdir -p "$dir"
  if printf '%s' "$plain" | age -p -o "$SECRETS_FILE.new"; then
    mv "$SECRETS_FILE.new" "$SECRETS_FILE"
    echo "  saved to iCloud Drive: $names"
  else
    rm -f "$SECRETS_FILE.new"
    warn "Nothing saved to iCloud Drive"
  fi
}

# Puts the secrets saved in iCloud Drive in this Mac's Keychain, over those it has
step_secrets_restore() {
  local line plain
  if [ ! -e "$SECRETS_FILE" ]; then warn "No saved secrets in iCloud Drive yet: $SECRETS_FILE"; return 0; fi
  need_age
  plain="$(age -d "$SECRETS_FILE")" || { warn "Secrets not restored. Try again with: ./setup.sh secrets_restore"; return 0; }
  # Not split by read, which drops an = at the end of a value
  while IFS= read -r line; do
    keychain_set "${line%%=*}" "${line#*=}" || true
  done <<<"$plain"
}

step_ssh() {
  local key hosts="$HOME/.ssh/config.local"
  if [ ! -f "$hosts" ]; then warn "Copy your SSH hosts from your old Mac: $hosts"; return 0; fi
  chmod 600 "$hosts"
  while IFS= read -r key; do
    key="${key/#\~/$HOME}"
    if [ -f "$key" ]; then chmod 600 "$key"; else warn "Copy this SSH key from your old Mac: $key"; fi
  done < <(awk 'tolower($1) == "identityfile" { print $2 }' "$hosts" | sort -u)
}

step_sudo() {
  if grep -qs '^auth.*pam_tid' /etc/pam.d/sudo_local; then
    echo "  Touch ID is already on for sudo"
  else
    sed 's/^#auth/auth/' /etc/pam.d/sudo_local.template | sudo tee /etc/pam.d/sudo_local >/dev/null
  fi
}

step_macos() { "$DOTFILES/scripts/macos.sh"; }
step_dock()  { "$DOTFILES/scripts/dock.sh"; }

[ "$(uname -s)-$(uname -m)" = "Darwin-arm64" ] || { echo "This script is for Apple silicon Macs."; exit 1; }
[ -x /opt/homebrew/bin/brew ] && eval "$(/opt/homebrew/bin/brew shellenv)"

if [ "${1:-}" = secret_add ]; then secret_add "${2:-}"; exit 0; fi

# shellcheck disable=SC2086  # splitting into words is intended
[ $# -gt 0 ] || set -- $STEPS
for step in "$@"; do
  case " $STEPS $EXTRA_STEPS " in
    *" $step "*) ;;
    *) echo "Unknown step: $step. Steps: $STEPS $EXTRA_STEPS"; exit 1 ;;
  esac
done
for step in "$@"; do
  say "$step"
  "step_$step"
done

say "Done. Open a new terminal, and log out and back in for the keyboard settings."
for warning in ${WARNINGS[@]+"${WARNINGS[@]}"}; do echo "  ! $warning"; done
