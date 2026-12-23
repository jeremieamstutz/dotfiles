# dotfiles

Sets up my Mac: apps, command-line tools, configs and macOS settings.

## New Mac

1. Sign in to iCloud, for your saved keys, and to the App Store, if you want apps that come from it.
2. In Terminal:

   ```sh
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   eval "$(/opt/homebrew/bin/brew shellenv)"
   brew install gh && gh auth login
   gh repo clone jeremieamstutz/dotfiles ~/dotfiles
   ~/dotfiles/setup.sh
   ```

   It shows a list of apps: tick the ones you want. Run `./setup.sh apps` to choose more later.

3. Copy these from the old Mac, then run `./setup.sh ssh` to check the keys:
   - `~/.ssh/config.local` (your SSH hosts) and the keys it uses
   - `~/.gitconfig.local` (your Git name and email)

## Secrets

Keys live in each Mac's Keychain, which iCloud doesn't sync. An encrypted copy in iCloud Drive
(`dotfiles/secrets.age`) carries them to the next Mac:

- `./setup.sh secrets_save` encrypts this Mac's keys with a passphrase you choose. Run it again when a key changes.
- `./setup.sh` asks for that passphrase on a new Mac. Sign in to iCloud first.
- `./setup.sh secrets_restore` replaces the keys a Mac already has.

To add or change a key, run `./setup.sh secret_add NAME`, then `./setup.sh secrets_save`. Keys to back up are marked with
the kind `dotfiles` in the Keychain. If the shell needs one, export it in `home/.zshrc`.

`RELEASE_SIGNING_KEY` signs the releases of my projects, so don't export it. If it is lost, installed copies can't update.

There is no way back from a lost passphrase: save it in the Passwords app.

## Layout

| Path | What it is |
| --- | --- |
| `setup.sh` | Runs every step, or only the ones you name: `./setup.sh link macos` |
| `Brewfile` | Command-line tools and the font, always installed |
| `Brewfile.apps` | Apps you can tick during setup |
| `home/` | Files linked into the home folder |
| `vscode/` | VS Code settings, also linked |
| `seeds/` | Claude Code and Codex settings, copied once and never overwritten |
| `scripts/` | macOS preferences, Dock icons and the gitleaks commit hook |

Steps: `packages apps link node ai secrets ssh sudo macos dock`

Keep this folder at `~/dotfiles`: the links point into it. Secrets go in the
Keychain, and private or machine-specific settings in `~/.zshrc.local`,
`~/.gitconfig.local` and `~/.ssh/config.local`, never in this repo.
