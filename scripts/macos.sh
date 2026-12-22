#!/bin/bash
# macOS preferences. Safe to run again at any time.
set -euo pipefail

# Appearance: always light
defaults delete -g AppleInterfaceStyle 2>/dev/null || true
defaults delete -g AppleInterfaceStyleSwitchesAutomatically 2>/dev/null || true

# Dock
defaults write com.apple.dock autohide -bool true
defaults write com.apple.dock autohide-delay -float 0
defaults write com.apple.dock autohide-time-modifier -float 0.25
defaults write com.apple.dock tilesize -int 46
defaults write com.apple.dock minimize-to-application -bool true      # minimise into the app icon
defaults write com.apple.dock mru-spaces -bool false                  # keep Spaces in a fixed order

# Finder
defaults write com.apple.finder AppleShowAllFiles -bool true
defaults write com.apple.finder ShowPathbar -bool true
defaults write com.apple.finder ShowStatusBar -bool true
defaults write com.apple.finder FXPreferredViewStyle -string Nlsv     # list view
defaults write com.apple.finder FXDefaultSearchScope -string SCcf     # search current folder
defaults write com.apple.finder _FXSortFoldersFirst -bool true
defaults write com.apple.finder NewWindowTarget -string PfLo          # new windows open Downloads
defaults write com.apple.finder NewWindowTargetPath -string "file://$HOME/Downloads/"
defaults write -g AppleShowAllExtensions -bool true
chflags nohidden "$HOME/Library"
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true  # no .DS_Store on network drives
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true      # or on USB drives

# Keyboard
defaults write -g KeyRepeat -int 2
defaults write -g InitialKeyRepeat -int 15
defaults write -g ApplePressAndHoldEnabled -bool false                # hold repeats, no accent popup
defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false
defaults write -g NSAutomaticCapitalizationEnabled -bool false
defaults write -g NSAutomaticQuoteSubstitutionEnabled -bool false
defaults write -g NSAutomaticDashSubstitutionEnabled -bool false
defaults write -g NSAutomaticPeriodSubstitutionEnabled -bool false

# Save new documents on the Mac by default, not in iCloud
defaults write -g NSDocumentSaveNewDocumentsToCloud -bool false

# Menu bar
defaults -currentHost write com.apple.controlcenter BatteryShowPercentage -bool true

# TextEdit: new documents are plain text
# macOS protects this app's settings, so the terminal may need permission first.
defaults write com.apple.TextEdit RichText -int 0 2>/dev/null ||
  echo "  ! TextEdit is protected by macOS. Set it by hand: TextEdit > Settings > New Document > Plain text"

# Screenshots
mkdir -p "$HOME/Pictures/Screenshots"
defaults write com.apple.screencapture location -string "$HOME/Pictures/Screenshots"

# Open code and text files in VS Code. HTML is left out, so it still opens in the browser.
# Types macOS has no name for (.toml, .tsx, .go...) can't be set here. VS Code claims most itself.
if command -v duti >/dev/null && [ -d "/Applications/Visual Studio Code.app" ]; then
  for ext in c cpp css csv h java js json log md mjs py rb sh ts txt xml yaml yml zsh; do
    duti -s com.microsoft.VSCode ".$ext" all 2>/dev/null || echo "  could not set the default app for .$ext"
  done
fi

killall Dock Finder SystemUIServer ControlCenter 2>/dev/null || true
