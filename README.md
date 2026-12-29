# git-hacks

Git hacks I have learnt along the way, to help me get bulk tasks done quickly,
plus the server/workstation chores I run alongside them. Bash scripts run on Linux
and macOS (bash 3.2+); PowerShell scripts need PowerShell 7 and run on Windows,
Linux and macOS.

## Install (Linux / macOS)

```bash
git clone git@github.com:gagneet/git-hacks.git ~/git-hacks
~/git-hacks/install.sh
```

Links `bin/*` into `~/.local/bin`, sources `shell/aliases.sh` from `~/.bashrc`
(`~/.zshrc` or `~/.bash_profile` on macOS), and sets these global git defaults:

| Setting | Why |
|---|---|
| `push.autoSetupRemote true` | plain `git push` works on a new branch, no more `--set-upstream origin <branch>` |
| `fetch.prune true` | deleted remote branches disappear on every fetch |
| `rerere.enabled true` | git replays conflict resolutions it has seen before |
| `init.defaultBranch main` | |

## Every repo under a folder: `git-all`

```bash
git-all status                 # branch, ahead/behind, changed files: one line per repo
git-all pull                   # fetch --prune, ff-only pull, fast-forward every local branch
git-all prune -n               # list local branches whose remote branch was deleted
git-all prune                  # ...and delete them
git-all track                  # local tracking branch for every origin/* branch
git-all exec 'git log -1 --oneline'
git-all clone gagneet          # clone every GitHub repo you own that isn't here yet
git-all -r ~/finance -d 2 pull # other root / search depth
```

`pull` never checks out a branch and never touches a repo with uncommitted
changes, so it is safe to run over everything. Branches that have diverged from
their upstream are reported and left alone.

`prune` deletes only branches whose upstream is **gone**, and never the current or
default branch. The old one-liner (`git branch -D` anything without an
`origin/<name>`) also deleted branches that had never been pushed.

PowerShell equivalent: `powershell/GitAll.ps1 status|pull|prune|track|exec|clone`
(use `-WhatIf` for a dry run).

## GitHub PRs

| Script | What it does |
|---|---|
| `gh-pr-merge-all [-n] [-m squash] [-f 231] [-a gagneet]` | Merge every open PR oldest first: mark drafts ready, wait until mergeable, wait for checks, merge, delete branch. Skips conflicting or failing PRs, logs to `merge-log.txt`. |
| `gh-pr-update <pr> [--title T] [--body-file F]` | Edit a PR via the REST API. `gh pr edit` fails on gh ≤ 2.45 (Ubuntu's apt version) because of the Projects (classic) sunset. |

## Shell aliases (`shell/aliases.sh`)

| | |
|---|---|
| `gs` `gss` `gpa` `gfp` `gp` `glog` | status, short status, pull --all, fetch --prune, push, graph log |
| `gpu` | `git push -u origin HEAD` |
| `gcm` / `gcmp` | checkout main or master (whichever the repo uses) / and pull |
| `gsp` | stash, pull, stash pop |
| `gprune` | delete gone branches in this repo |
| `gsync-hard` | `fetch` + `reset --hard origin/<default>`, asks first |
| `fixown` | `sudo chown -R you:yourgroup .` after a `sudo` deploy leaves root-owned files |
| `ports`, `killport <n>` | listening ports / kill whatever holds a port |
| `failed`, `jf <unit>` | Linux: failed systemd units / follow a unit's journal |
| `flushdns` | macOS: flush the DNS cache |
| `cc` `ccc` `ccr` `cx` | claude, claude -c, claude --resume, codex |
| `gti`, `got` | typo catchers for `git` |

## System health and maintenance

| | Linux (Ubuntu) | macOS |
|---|---|---|
| Read-only report | `linux/ubuntu-health.sh` | `macos/macos-health.sh` |
| Update and clean up | `sudo linux/ubuntu-maintenance.sh` | `macos/macos-maintenance.sh` (not with sudo) |

The health reports cover CPU, memory, disk, I/O, top processes, failed systemd
units / brew services, timers, pm2, Docker and listening ports.

Maintenance on Ubuntu: report zombies and their parents, apt upgrade + autoremove,
old snap revisions, Docker prune, journal older than 7 days. APT upgrades are
skipped if package indexes fail to refresh; MicroK8s images require manual review.
On macOS: Homebrew
upgrade/cleanup, lists (doesn't install) macOS updates, Docker prune, npm/pip
caches, Xcode DerivedData, stale user caches, DNS flush.

## Azure DevOps

`powershell/Clone-AzureDevOps.ps1 -Organization <org> [-Ssh]` clones every repo of
every project in an organization into one folder per project. Re-run to pick up new
repos.
