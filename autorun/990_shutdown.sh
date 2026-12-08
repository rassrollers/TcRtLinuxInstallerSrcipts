#!/bin/sh
# Powers off the IPC after a successful automatic installation.
# After a failed installation the IPC stays on, so the error is visible on a
# monitor and the installer menu and shell can be used to investigate.

set -e
set -u

# INTERNAL CONSTANT: do not edit. This must match 100_autoinstall_rtlinux.sh.
# There are no user-configurable values in this script.
readonly success_marker="/run/rtlinux-autoinstall.ok"

main() {
	# The marker is created by 100_autoinstall_rtlinux.sh.
	if ! [ -e "${success_marker}" ]; then
		printf 'Installation did not succeed, not powering off\n'
		exit 1
	fi

	printf 'Installation succeeded, powering off\n'
	shutdown --poweroff now
}

main > /dev/stdout 2>&1
