# Shell shortcuts for bash and zsh, Linux and macOS.
# Source from ~/.bashrc / ~/.zshrc (install.sh does this for you).

# --- git: the commands typed most often ---
alias gs='git status'
alias gss='git status -sb'
alias gpa='git pull --all'
alias gfp='git fetch --prune'
alias gp='git push'
alias gpu='git push -u origin HEAD'            # first push of a new branch
alias glog='git log --oneline --graph --decorate'
alias gsp='git stash && git pull && git stash pop'
alias gti='git' got='git'                      # typos that keep happening

# Default branch of the current repo (main or master), read from origin.
gdef() {
  local b
  b=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) && { echo "${b#origin/}"; return; }
  git show-ref -q --verify refs/heads/main && echo main || echo master
}
gcm() { git checkout "$(gdef)"; }              # checkout main/master, whichever this repo uses
gcmp() { gcm && git pull; }                    # ...and pull it

# Throw away local work and match the remote default branch. Asks first.
gsync-hard() {
  local b; b=$(gdef)
  printf 'Reset %s to origin/%s and DISCARD local changes? [y/N] ' "$(basename "$PWD")" "$b"
  read -r ans; [ "$ans" = y ] || return 1
  git fetch origin && git checkout "$b" && git reset --hard "origin/$b"
}

# Delete local branches whose remote branch is gone, in this repo only.
# (git-all prune does the same for every repo under a folder.)
gprune() {
  git fetch --prune &&
    git for-each-ref --format='%(refname:short) %(upstream:track)' refs/heads |
    awk '$2 == "[gone]" {print $1}' | while read -r b; do git branch -D "$b"; done
}

# --- files and ports ---
# Take back ownership after a `sudo` deploy/build left root-owned files behind.
alias fixown='sudo chown -R "$(id -un)":"$(id -gn)" .'

if [ "$(uname)" = Darwin ]; then
  alias ports='lsof -iTCP -sTCP:LISTEN -n -P'
  alias flushdns='sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder'
else
  alias ports='sudo ss -ltnp'
  alias failed='systemctl --failed'
  alias jf='journalctl -f -u'                  # jf <service>
fi
killport() { lsof -ti tcp:"${1:?port}" | xargs kill -9 2>/dev/null || echo "nothing on port $1"; }

# --- AI coding CLIs ---
alias cc='claude'
alias ccc='claude -c'                          # continue last session
alias ccr='claude --resume'
alias cx='codex'
