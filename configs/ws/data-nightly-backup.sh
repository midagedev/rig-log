#!/bin/bash
# Nightly: /data (RAID0) -> /vault/snapshots/YYYY-MM-DD (RAID5). Unchanged files are hard links to the previous
# snapshot, so each night costs only what changed; the newest 7 snapshots are kept. Waits while a bloomery timing
# lease is held (never disturbs a measurement). Started by data-nightly-backup.timer (04:00, catches up after boot).
set -euo pipefail
exec 8>/run/data-nightly-backup.lock; flock -n 8 || { echo "already running"; exit 0; }
say(){ echo "$(date "+%F %T") $*"; }
LEASE=/root/bloomery-cpu.lock
[ "$(findmnt -no FSTYPE /data)" = xfs ] && mountpoint -q /vault || { say "/data or /vault not mounted; skip"; exit 1; }
for i in $(seq 1 96); do { [ ! -e $LEASE ] || flock -s -n $LEASE true; } && break; [ $i = 96 ] && { say "lease held for 8 h; skip tonight"; exit 0; }; say "timing lease held; waiting"; sleep 300; done
cd /vault/snapshots
T=$(date +%F); [ -d "$T" ] && { say "snapshot $T exists; nothing to do"; exit 0; }
P=$(ls -1d 20* 2>/dev/null | tail -1 || true)
say "snapshot $T (link-dest ${P:-none})"
# an interrupted run leaves in-progress/, which the next run continues
ionice -c3 nice -n 19 rsync -aHAX --numeric-ids --delete --whole-file ${P:+--link-dest=/vault/snapshots/$P} /data/ /vault/snapshots/in-progress/
mv /vault/snapshots/in-progress "/vault/snapshots/$T"
for o in $(ls -1d 20* | head -n -7); do [ -n "$o" ] && [ -d "/vault/snapshots/$o" ] && { say "remove old $o"; rm -rf --one-file-system "/vault/snapshots/$o"; }; done
say "done: $(df -h /vault | tail -1)"
