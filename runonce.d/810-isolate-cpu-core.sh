#!/bin/sh

set -e
set -u

# USER CONFIGURATION: the remaining CPU cores are isolated for TwinCAT.
# Set shared_cores to 0 to remove an existing isolation configuration.
shared_cores="2"

# Sets the number of CPU cores shared with Linux (non-realtime).
# The remaining cores are isolated for TwinCAT. Requires a reboot to take effect.
#
# TcCoreConf is part of the package tcsysconf, so this script must run after
# 800-install-packages.sh.
#
# The output is written to the log file below and stays there after a reboot.
exec >> /var/log/rtlinux-runonce.log 2>&1

echo "[810-isolate-cpu-core] INFO: $(date) Configuring CPU cores"

if ! command -v TcCoreConf > /dev/null 2>&1; then
    echo "[810-isolate-cpu-core] ERROR: TcCoreConf not found, is the package tcsysconf installed?" >&2
    exit 1
fi

echo "[810-isolate-cpu-core] INFO: Cores available: $(TcCoreConf --get-effective 2>&1 || true)"
echo "[810-isolate-cpu-core] INFO: Shared cores before: $(TcCoreConf --get-shared 2>&1 || true)"

if [ "${shared_cores}" = "0" ]; then
    echo "[810-isolate-cpu-core] INFO: SHARED_CORES is 0, no cores are isolated"
    TcCoreConf --delete
else
    echo "[810-isolate-cpu-core] INFO: Sharing ${shared_cores} CPU core(s), the remaining cores are isolated"
    TcCoreConf --set-shared "${shared_cores}"
fi

echo "[810-isolate-cpu-core] INFO: CPU core configuration complete, it takes effect after the reboot"
