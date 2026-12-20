#!/usr/bin/env bash
set -euo pipefail
ssh -o BatchMode=yes -o ConnectTimeout=15 -i ~/.ssh/tyrants_vps root@129.101.123.70 bash -s <<'REMOTE'
set -euo pipefail
echo 'SERVICE'
systemctl show tyrants -p ActiveState -p MainPID -p MemoryCurrent -p MemoryMax
echo 'DISK'
df -h /opt/tyrants
echo 'LIVE BUILD'
cut -d' ' -f1,2 /opt/tyrants/www/version.txt
echo 'ENGINE'
/opt/tyrants/godot --version
stat -c 'Engine bytes: %s' /opt/tyrants/godot
echo 'RECENT SERVER LOG'
journalctl -u tyrants -n 8 --no-pager -o cat
REMOTE
