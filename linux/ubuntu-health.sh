#!/bin/bash

echo "==================== SYSTEM HEALTH REPORT ===================="
echo "Hostname: $(hostname)"
echo "Date: $(date)"
echo

echo "-------------------- CPU & LOAD --------------------"
uptime
echo
mpstat 1 1 2>/dev/null
echo

echo "-------------------- MEMORY USAGE --------------------"
free -h
echo

echo "-------------------- TOP MEMORY PROCESSES --------------------"
ps aux --sort=-%mem | head
echo

echo "-------------------- TOP CPU PROCESSES --------------------"
ps aux --sort=-%cpu | head
echo

echo "-------------------- DISK USAGE --------------------"
df -h
echo

echo "-------------------- DISK I/O (iostat) --------------------"
iostat -xz 1 1 2>/dev/null
echo

echo "-------------------- NETWORK USAGE (ss) --------------------"
ss -tuna | head
echo

echo "-------------------- SYSTEM SUMMARY (vmstat) --------------------"
vmstat 1 5
echo

echo "-------------------- SERVICES --------------------"
echo "Failed systemd units:"
systemctl --failed --no-legend --plain 2>/dev/null || true
echo
echo "Timers (next 10):"
systemctl list-timers --no-pager 2>/dev/null | head -11
echo
command -v pm2 >/dev/null && { echo "pm2:"; pm2 ls --no-color 2>/dev/null; echo; }
command -v docker >/dev/null && { echo "Docker:"; docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' 2>/dev/null; echo; }
command -v nginx >/dev/null && { sudo -n nginx -t 2>&1 | tail -1; echo; }
echo "Zombie processes: $(ps -eo stat | grep -c '^Z')"
echo

echo "-------------------- LISTENING PORTS --------------------"
ss -ltn | head -30
echo

echo "==================== END OF REPORT ===================="

