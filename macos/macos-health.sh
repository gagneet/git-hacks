#!/bin/bash
# macOS counterpart of linux/ubuntu-health.sh: a quick read-only system report.

echo "==================== SYSTEM HEALTH REPORT ===================="
echo "Hostname: $(hostname)"
echo "macOS:    $(sw_vers -productVersion) ($(uname -m))"
echo "Date:     $(date)"
echo

echo "-------------------- CPU & LOAD --------------------"
uptime
top -l 1 -n 0 | grep -E '^(CPU usage|PhysMem|Processes)'
echo

echo "-------------------- MEMORY --------------------"
memory_pressure | tail -1
vm_stat | head -10
sysctl -n vm.swapusage
echo

echo "-------------------- TOP MEMORY PROCESSES --------------------"
ps aux -m | head
echo

echo "-------------------- TOP CPU PROCESSES --------------------"
ps aux -r | head
echo

echo "-------------------- DISK USAGE --------------------"
df -h /System/Volumes/Data / 2>/dev/null
echo

echo "-------------------- DISK I/O --------------------"
iostat -c 2 -w 1
echo

echo "-------------------- BATTERY & THERMALS --------------------"
pmset -g batt 2>/dev/null | tail -n +2
pmset -g therm 2>/dev/null | grep -v '^$'
echo

echo "-------------------- SERVICES & PORTS --------------------"
command -v brew >/dev/null && brew services list 2>/dev/null
command -v docker >/dev/null && docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' 2>/dev/null
command -v pm2 >/dev/null && pm2 ls --no-color 2>/dev/null
lsof -iTCP -sTCP:LISTEN -n -P | awk 'NR == 1 || !seen[$1 $9]++' | head -30
echo

echo "==================== END OF REPORT ===================="
