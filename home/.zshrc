# Machine-specific lines belong in ~/.zshrc.local, which git never sees.

export PATH="$HOME/.local/bin:$PATH"

# History
HISTFILE="$HOME/.zsh_history"
HISTSIZE=100000
SAVEHIST=100000
setopt SHARE_HISTORY HIST_IGNORE_DUPS HIST_IGNORE_SPACE

# Completion
autoload -Uz compinit && compinit
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'  # ignore upper and lower case

# Up and Down only go through past commands that start with what you've typed
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search '^[OA' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search '^[OB' down-line-or-beginning-search

# Secrets come from the macOS Keychain, which ~/dotfiles/setup.sh fills in.
# Don't paste one at the prompt of "security ... -w": it cuts it at 128 characters.
if _secret="$(security find-generic-password -a "$USER" -s OPENAI_API_KEY -w 2>/dev/null)"; then
  export OPENAI_API_KEY="$_secret"
fi
unset _secret

# Light colours
export BAT_THEME="Catppuccin Latte"
export FZF_DEFAULT_OPTS="--color=light"

# Tools
(( $+commands[fnm] )) && eval "$(fnm env --use-on-cd --shell zsh)"
(( $+commands[fzf] )) && source <(fzf --zsh)
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"
(( $+commands[starship] )) && eval "$(starship init zsh)"

# Modern CLI aliases. Only in a real terminal, so scripts and AI agents that load
# this file still get the standard ls and cat, whose options differ.
if [[ -t 1 ]]; then
  (( $+commands[eza] )) && alias ls="eza" ll="eza -lah" tree="eza --tree"
  (( $+commands[bat] )) && alias cat="bat"
  (( $+commands[lazygit] )) && alias lg="lazygit"
  (( $+commands[lazydocker] )) && alias ld="lazydocker"
fi

# Shortcuts
alias ..="cd .." ...="cd ../.." ....="cd ../../.."
alias path='print -l $path'
# Local IP address of the connection in use
alias localip='ipconfig getifaddr "$(route -n get default | awk "/interface:/ { print \$2 }")"'
# Go to the folder open in the front Finder window
cdf() { cd "$(osascript -e 'tell application "Finder" to POSIX path of (insertion location as alias)')" }
# Open the current folder in Finder, or whatever you name
o() { open "${@:-.}" }

[[ -r "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"

# Plugins. Syntax highlighting has to be loaded last.
for _plugin in zsh-autosuggestions zsh-syntax-highlighting; do
  _file="${HOMEBREW_PREFIX:-/opt/homebrew}/share/$_plugin/$_plugin.zsh"
  [[ -r "$_file" ]] && source "$_file"
done
unset _plugin _file

# Grey suggestions are old commands from history. Skip a cd or pushd whose folder
# doesn't exist from here, and suggest the next most recent match instead.
_cd_target_missing() {
  emulate -L zsh
  local -a words=(${(z)1})
  [[ $words[1] == (cd|pushd) && -n $words[2] ]] || return 1
  local dir=$words[2] base
  # Can't judge options, "cd -", variables, wildcards, or "cd && ..."
  [[ $dir == ([-+]*|*[\$\`\*\?\[\(\<\>\|\&\;]*) ]] && return 1
  [[ $dir == '~' || $dir == '~/'* ]] && dir=$HOME${dir#\~}
  [[ $dir == '~'* ]] && return 1
  dir=${(Q)dir}
  [[ -d $dir ]] && return 1
  if [[ $dir != (/|./|../)* ]]; then
    for base in $cdpath; do [[ -d $base/$dir ]] && return 1; done
  fi
  return 0
}
_zsh_autosuggest_strategy_valid_history() {
  emulate -L zsh
  setopt EXTENDED_GLOB
  local pattern="${1//(#m)[\\*?[\]<>()|^~#]/\\$MATCH}*" key
  typeset -g suggestion=
  for key in ${(kOn)history[(R)$pattern]}; do
    _cd_target_missing "$history[$key]" && continue
    suggestion=$history[$key]
    return
  done
}
ZSH_AUTOSUGGEST_STRATEGY=(valid_history)

# Tab accepts the grey autosuggestion if there is one, otherwise completes as
# usual. Shift-Tab always completes. The leading underscore matters: it stops
# zsh-autosuggestions from wrapping the widget and clearing the suggestion first.
_tab_accept_or_complete() {
  if [[ -n "$POSTDISPLAY" ]] && (( $+widgets[autosuggest-accept] )); then
    zle autosuggest-accept
  elif (( $+widgets[fzf-completion] )); then
    zle fzf-completion
  else
    zle expand-or-complete
  fi
}
zle -N _tab_accept_or_complete
bindkey '^I' _tab_accept_or_complete
(( $+widgets[fzf-completion] )) && bindkey '^[[Z' fzf-completion || bindkey '^[[Z' expand-or-complete
