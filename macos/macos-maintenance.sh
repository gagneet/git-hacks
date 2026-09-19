#!/usr/bin/env bash
# macOS counterpart of linux/ubuntu-maintenance.sh. Run as your user, not with sudo:
# Homebrew refuses to run as root, and the steps that need root call sudo themselves.
set -uo pipefail

LOGFILE="$HOME/Library/Logs/macos-maintenance.log"
exec > >(tee -a "$LOGFILE") 2>&1

echo "====================================================="
echo " macOS Maintenance Script - $(date)"
echo "====================================================="

run_step() {
    local description="$1"
    shift
    echo -e "\n➡️  $description"
    if "$@"; then
        echo "   ✔ Success"
    else
        echo "   ❌ Failed: $description"
    fi
}

if command -v brew >/dev/null 2>&1; then
    run_step "Updating Homebrew" brew update
    run_step "Upgrading formulae and casks" brew upgrade
    run_step "Removing old versions and cache" brew cleanup --prune=all
    run_step "Removing unused dependencies" brew autoremove
    run_step "Checking Homebrew health" brew doctor
fi

# Listing only: installing macOS updates can force a restart, so do that yourself
# with `sudo softwareupdate -ia --restart` when it suits you.
run_step "Checking for macOS updates" softwareupdate --list

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    run_step "Cleaning Docker unused images/containers" docker system prune -af
fi

command -v npm >/dev/null 2>&1 && run_step "Verifying npm cache" npm cache verify
command -v pip3 >/dev/null 2>&1 && run_step "Purging pip cache" pip3 cache purge

run_step "Emptying Xcode DerivedData" rm -rf "$HOME/Library/Developer/Xcode/DerivedData"
run_step "Removing user caches older than 30 days" \
    find "$HOME/Library/Caches" -mindepth 1 -type f -mtime +30 -delete

flush_dns() { sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder; }
run_step "Flushing DNS cache" flush_dns

echo -e "\n📊 Disk usage summary:"
df -h /System/Volumes/Data

echo -e "\n🎉 Maintenance complete!"
echo "Log saved to: $LOGFILE"
echo "====================================================="
