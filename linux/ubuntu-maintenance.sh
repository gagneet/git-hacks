#!/usr/bin/env bash
set -euo pipefail

LOGFILE="/var/log/ubuntu-maintenance.log"
exec > >(tee -a "$LOGFILE") 2>&1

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
        return 1
    fi
}

echo "Running as: $(whoami)"
echo "Logging to: $LOGFILE"

# -------------------------------
# 0. Reap zombie (defunct) processes with diagnostics
# -------------------------------
# Zombies are already-dead processes waiting for their parent to collect
# their exit status via wait() - they can't be kill -9'd directly. Nudging
# the parent with SIGCHLD prompts a well-behaved parent to reap them; if
# SIGCHLD doesn't clear them, the parent itself is stuck and needs attention.

reap_zombies() {
    local zombies
    zombies=$(ps -eo pid,ppid,stat,comm | awk '$3 ~ /Z/ {print $1, $2, $4}')

    if [[ -z "$zombies" ]]; then
        echo "   No zombie processes found."
        return 0
    fi

    echo "   Found zombie process(es):"
    echo "$zombies" | while read -r pid ppid comm; do
        echo "     - PID $pid ($comm), parent PID $ppid"
    done

    # Log offenders for trend analysis
    echo "$zombies" | awk '{print $2}' | sort -u | while read -r ppid; do
        echo "$(date) parent_pid=$ppid" >> /var/log/zombie-offenders.log
    done

    # Try to prompt parents to reap
    echo "$zombies" | awk '{print $2}' | sort -u | while read -r ppid; do
        local parent_comm
        parent_comm=$(ps -o comm= -p "$ppid" 2>/dev/null || echo "unknown")
        echo "   Sending SIGCHLD to parent PID $ppid ($parent_comm) to prompt reap"
        sudo kill -s SIGCHLD "$ppid" 2>/dev/null || true
    done

    sleep 2

    local remaining
    remaining=$(ps -eo pid,ppid,stat,comm | awk '$3 ~ /Z/ {print $1, $2, $4}')

    if [[ -z "$remaining" ]]; then
        echo "   ✔ All zombies reaped after SIGCHLD"
        return 0
    fi

    echo "   ⚠ Zombies still present after SIGCHLD - parent process may be stuck:"
    echo "$remaining" | while read -r pid ppid comm; do
        echo "     - PID $pid ($comm), parent PID $ppid still not reaping"

        # Capture a short strace snapshot for later analysis
        if ps -p "$ppid" >/dev/null 2>&1; then
            echo "       Capturing strace snapshot for parent PID $ppid"
            sudo strace -p "$ppid" -tt -T -o "/var/log/strace-$ppid.log" -f -e trace=all -s 200 -q &
            sleep 2
            kill $! 2>/dev/null || true
        fi

        # Try to map parent to a systemd unit and restart it
        local unit
        unit=$(systemctl status | awk -v pid="$ppid" '$0 ~ pid {print $1}' | head -n1 || true)

        if [[ -n "${unit:-}" ]]; then
            echo "       Attempting systemd restart of unit: $unit"
            sudo systemctl restart "$unit" || echo "       Failed to restart $unit"
        else
            echo "       No clear systemd unit for parent PID $ppid; consider manual investigation."
        fi
    done

    echo "   ⚠ Persistent zombies detected; see /var/log/zombie-offenders.log and /var/log/strace-*.log"
    # Non-zero return so a scheduler/monitor can alert on this
    return 1
}

run_step "Checking for and reaping zombie processes" reap_zombies || echo "Zombie handling reported issues."

# -------------------------------
# 1. Update package lists
# -------------------------------
run_step "Updating APT package lists" \
    sudo apt update -y

# -------------------------------
# 2. Upgrade system packages
# -------------------------------
run_step "Upgrading system packages" \
    sudo apt full-upgrade -y

# -------------------------------
# 3. Remove unused packages
# -------------------------------
run_step "Removing unused APT packages" \
    sudo apt autoremove -y

run_step "Cleaning APT cache" \
    sudo apt autoclean -y

# -------------------------------
# 4. Clean old kernels
# -------------------------------
run_step "Removing old kernels (safe)" \
    sudo apt autoremove --purge -y

# -------------------------------
# 5. Clean Snap revisions
# -------------------------------
if command -v snap >/dev/null 2>&1; then
    run_step "Cleaning old Snap revisions" \
        sudo snap set system refresh.retain=2
    # A "run_step ... \" followed by a comment line ends the call there, so the
    # cleanup ran outside run_step and was always reported as success. Wrap it instead.
    remove_disabled_snaps() {
        snap list --all | awk '/disabled/{print $1, $3}' | while read -r snapname revision; do
            sudo snap remove "$snapname" --revision="$revision"
        done
    }
    run_step "Removing disabled Snap revisions" remove_disabled_snaps
fi

# -------------------------------
# 6. Clean Docker (if installed)
# -------------------------------
if command -v docker >/dev/null 2>&1; then
    run_step "Cleaning Docker unused images/containers" \
        sudo docker system prune -af
fi

# -------------------------------
# 7. Clean MicroK8s (if installed)
# -------------------------------
if command -v microk8s >/dev/null 2>&1; then
    prune_microk8s_images() { sudo microk8s ctr images ls -q | xargs -r sudo microk8s ctr images rm; }
    run_step "Cleaning MicroK8s unused images" prune_microk8s_images
fi

# -------------------------------
# 8. Clean journal logs
# -------------------------------
run_step "Cleaning journal logs older than 7 days" \
    sudo journalctl --vacuum-time=7d

# -------------------------------
# 9. Check disk usage
# -------------------------------
echo -e "\n📊 Disk usage summary:"
df -h /

# -------------------------------
# 10. LVM free space report
# -------------------------------
if command -v lvs >/dev/null 2>&1; then
    echo -e "\n📦 LVM Volume Report:"
    sudo vgs
    sudo lvs
fi

echo -e "\n🎉 Maintenance complete!"
echo "Log saved to: $LOGFILE"
echo "====================================================="
