#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Run this script as root (for example: sudo $0)." >&2
    exit 1
fi

LOGFILE="${MAINTENANCE_LOGFILE:-/var/log/ubuntu-maintenance.log}"
ZOMBIE_LOGFILE="${MAINTENANCE_ZOMBIE_LOGFILE:-/var/log/zombie-offenders.log}"
exec > >(tee -a "$LOGFILE") 2>&1

failures=0
warnings=0

echo "====================================================="
echo " Ubuntu Server Maintenance Script - $(date)"
echo "====================================================="

# Helper for safe execution
run_step() {
    local description="$1"
    shift
    echo -e "\n➡️  $description"
    if "$@"; then
        echo "   ✔ Success"
    else
        echo "   ❌ Failed: $description"
        failures=$((failures + 1))
        return 1
    fi
}

echo "Running as: $(whoami)"
echo "Logging to: $LOGFILE"

# -------------------------------
# 0. Report zombie (defunct) processes
# -------------------------------
# Zombies are already-dead processes waiting for their parent to collect
# their exit status via wait(). Maintenance cannot safely reap another
# process's children or infer a safe service to restart from a PID.

report_zombies() {
    local zombies pid ppid comm parent_comm
    zombies=$(ps -eo pid,ppid,stat,comm | awk '$3 ~ /Z/ {print $1, $2, $4}') || return 1

    if [[ -z "$zombies" ]]; then
        echo "   No zombie processes found."
        return 0
    fi

    echo "   ⚠ Found zombie process(es); inspect the parent application if they persist:"
    while read -r pid ppid comm; do
        parent_comm=$(ps -o comm= -p "$ppid" 2>/dev/null || true)
        parent_comm=${parent_comm:-unknown}
        echo "     - PID $pid ($comm), parent PID $ppid ($parent_comm)"
        printf '%s zombie_pid=%s command=%s parent_pid=%s parent_command=%s\n' \
            "$(date --iso-8601=seconds)" "$pid" "$comm" "$ppid" "$parent_comm" >> "$ZOMBIE_LOGFILE" || return 1
    done <<< "$zombies"

    warnings=$((warnings + 1))
}

run_step "Checking for zombie processes" report_zombies || true

# -------------------------------
# 1. Update packages
# -------------------------------
# apt-get may otherwise return success when a repository fails and old indexes
# are reused. Do not upgrade against stale indexes after an update failure.
if run_step "Updating APT package lists" \
    apt-get -o APT::Update::Error-Mode=any update; then
    if run_step "Upgrading system packages" apt-get full-upgrade -y; then
        run_step "Removing unused APT packages and old kernels" apt-get autoremove --purge -y || true
        run_step "Cleaning APT cache" apt-get autoclean || true
    else
        echo "   Skipping APT cleanup because the upgrade failed."
    fi
else
    echo "   Skipping APT upgrade and cleanup because package lists did not refresh."
fi

# -------------------------------
# 2. Clean old Snap revisions
# -------------------------------
remove_disabled_snaps() {
    local revisions snapname revision
    revisions=$(snap list --all) || return 1
    revisions=$(awk 'NR > 1 && $4 ~ /disabled/ {print $1, $3}' <<< "$revisions")
    if [[ -z "$revisions" ]]; then
        echo "   No disabled Snap revisions found."
        return 0
    fi
    while read -r snapname revision; do
        snap remove "$snapname" --revision="$revision" || return 1
    done <<< "$revisions"
}

if command -v snap >/dev/null 2>&1; then
    run_step "Limiting retained Snap revisions" snap set system refresh.retain=2 || true
    run_step "Removing disabled Snap revisions" remove_disabled_snaps || true
fi

# -------------------------------
# 3. Clean Docker (if installed)
# -------------------------------
if command -v docker >/dev/null 2>&1; then
    run_step "Cleaning Docker unused images/containers" docker system prune -af || true
fi

# -------------------------------
# 4. MicroK8s
# -------------------------------
# Deleting every image returned by 'ctr images ls -q' can disrupt workloads.
if command -v microk8s >/dev/null 2>&1; then
    echo "   MicroK8s images left in place; review unused images manually."
fi

# -------------------------------
# 5. Clean journal logs
# -------------------------------
run_step "Cleaning journal logs older than 7 days" journalctl --vacuum-time=7d || true

# -------------------------------
# 6. Check disk usage
# -------------------------------
echo -e "\n📊 Disk usage summary:"
run_step "Reporting root filesystem usage" df -h / || true

# -------------------------------
# 7. LVM free space report
# -------------------------------
if command -v lvs >/dev/null 2>&1; then
    echo -e "\n📦 LVM Volume Report:"
    run_step "Reporting volume groups" vgs || true
    run_step "Reporting logical volumes" lvs || true
fi

echo "====================================================="
echo "Maintenance finished: $failures failed step(s), $warnings warning(s)."
echo "Log saved to: $LOGFILE"
if ((failures > 0)); then
    exit 1
fi
