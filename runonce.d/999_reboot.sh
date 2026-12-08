#!/bin/sh

set -e
set -u

# There are no user-configurable values in this script.
# Reboots the system after all other runonce scripts, so the installed packages
# and settings take effect. This script must be the last script to run.
# The runonce service has already removed the scripts from /var/runonce, so
# they are not run again after the reboot.
echo "[999_reboot] INFO: Rebooting the system"
systemctl reboot
