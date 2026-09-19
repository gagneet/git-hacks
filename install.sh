#!/usr/bin/env bash
# Install git-hacks on Linux or macOS. Safe to re-run.
#   - links bin/* into ~/.local/bin
#   - sources shell/aliases.sh from your shell rc file
#   - sets a few global git defaults
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

mkdir -p "$HOME/.local/bin"
for f in "$here"/bin/*; do ln -sf "$f" "$HOME/.local/bin/$(basename "$f")"; done

case "${SHELL:-}" in
  *zsh) rc=$HOME/.zshrc ;;
  *) if [ "$(uname)" = Darwin ]; then rc=$HOME/.bash_profile; else rc=$HOME/.bashrc; fi ;;
esac
line="[ -f \"$here/shell/aliases.sh\" ] && . \"$here/shell/aliases.sh\""
touch "$rc"
grep -qF "$here/shell/aliases.sh" "$rc" || printf '\n# git-hacks\n%s\n' "$line" >>"$rc"
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) printf 'export PATH="$HOME/.local/bin:$PATH"\n' >>"$rc" ;; esac

git config --global push.autoSetupRemote true   # plain `git push` works on a new branch
git config --global fetch.prune true            # drop deleted remote branches on every fetch
git config --global rerere.enabled true         # remember conflict resolutions
git config --global init.defaultBranch main

echo "Installed. Open a new shell or run: . \"$rc\""
