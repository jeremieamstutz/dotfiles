#!/bin/bash
# Pre-commit hook for every repo, set up in home/.gitconfig.
# False positive? Add a "gitleaks:allow" comment on that line.
PATH="$PATH:/opt/homebrew/bin"
if ! command -v gitleaks >/dev/null; then
  echo "gitleaks is not installed, so this commit was not scanned for secrets" >&2
  exit 0
fi
if ! gitleaks git --pre-commit --staged --redact --no-banner --verbose --log-level warn; then
  echo "Commit blocked: gitleaks reported a problem with the staged changes (see above)." >&2
  exit 1
fi
