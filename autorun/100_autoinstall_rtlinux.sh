#!/bin/sh
# This script is called by the Beckhoff RT Linux installer just before the main
# menu would be displayed. It installs Beckhoff RT Linux without any dialogs.
#
# WARNING: All data on the selected disk is lost without confirmation.

# USER CONFIGURATION: change these values for the target system.
# Leave auto_install_disk empty to select the largest suitable disk.
auto_install_disk=
# Password for the Administrator account.
readonly admin_pass='1'
# Leave luks_pass empty to install without disk encryption.
readonly luks_pass=""

# INTERNAL CONSTANTS: do not normally edit these.
readonly base_system="/base-system"
# Marker read by 990_shutdown.sh, so the IPC only powers off after a successful install.
readonly success_marker="/run/rtlinux-autoinstall.ok"

# Print the disk (e.g. sda or nvme0n1) that the given partition lives on.
parent_disk() {
	lsblk --noheadings --output PKNAME "${1}" 2>/dev/null | awk 'NF { print $1; exit }'
}

# Print the disks the installer medium lives on, one per line.
# The stick is found by its data partition (label BHF, or BHF-PREOP before the
# first boot) and by the root file system the installer was started from.
installer_disks() {
	{
		for _label in BHF BHF-PREOP; do
			if _part=$(blkid --label "${_label}" 2>/dev/null); then
				parent_disk "${_part}"
			fi
		done
		if [ -e /oldroot ]; then
			parent_disk "$(df /oldroot 2>/dev/null | awk 'END { print $1 }')"
		fi
		if [ -e /run/systemd/volatile-root ]; then
			parent_disk /run/systemd/volatile-root
		fi
	} | awk 'NF' | sort -u
}

main() {
	rm -f "${success_marker}"

	if [ -z "${auto_install_disk}" ]; then
		# Same disk list as the installer menu uses. Excluded device types:
		# 1 = RAM disk, 7 = loopback device, 11 = CD-ROM. Empty slots (size 0) are dropped.
		all_disks=$(lsblk --bytes --nodeps --noheadings --output NAME,SIZE,TRAN --exclude 1,7,11 | awk '$2 > 0')
		printf 'Available disks (name, size in bytes, transport):\n%s\n' "${all_disks}"

		# Exclude the disk the installer runs from. Otherwise a USB stick as large as
		# or larger than the IPC's disk gets picked and the stick itself is wiped.
		excluded_disks=$(installer_disks | tr '\n' ' ')

		if [ -n "${excluded_disks}" ]; then
			printf 'Excluded from disk selection (installer medium): %s\n' "${excluded_disks}"
			candidates=$(printf '%s\n' "${all_disks}" | awk -v ex="${excluded_disks}" '
				BEGIN { n = split(ex, names, " "); for (i = 1; i <= n; i++) skip[names[i]] = 1 }
				!($1 in skip)')
		else
			# fallback: exclude all USB disks
			printf 'Could not determine installer medium, excluding all USB disks\n'
			candidates=$(printf '%s\n' "${all_disks}" | awk '$3 != "usb"')
		fi

		if [ -n "${candidates}" ]; then
			printf 'Candidate disks:\n%s\n' "${candidates}"
			auto_install_disk=$(printf '%s\n' "${candidates}" | sort -k2,2 -n -r | awk 'NR == 1 { print $1 }')
		fi
	fi

	if [ -z "${auto_install_disk}" ]; then
		printf 'No disk found to install Beckhoff RT Linux onto\n'
		exit 1
	fi

	if ! [ -b "/dev/${auto_install_disk}" ]; then
		printf 'Selected install disk "/dev/%s" is not a block device\n' "${auto_install_disk}"
		exit 1
	fi

	printf 'Selected install disk: "%s"\n' "${auto_install_disk}"

	if ! command -v debian-install > /dev/null 2>&1; then
		printf 'Cannot find debian-install\n'
		exit 1
	fi

	if ! [ -e "${base_system}" ]; then
		printf 'Cannot find the prebuilt root file system %s\n' "${base_system}"
		exit 1
	fi

	# install Beckhoff RT Linux, same call as the "Beckhoff RT Linux Install" menu entry.
	# An empty DEBIAN_INSTALL_LUKS_PASS installs without disk encryption.
	# The post install scripts are taken from /backup/INSTALLER/post_install.d
	if ! DEBIAN_INSTALL_ADMIN_PASS="${admin_pass}" DEBIAN_INSTALL_LUKS_PASS="${luks_pass}" \
		debian-install --rootfs="${base_system}" "/dev/${auto_install_disk}"; then
		printf 'Failed to install Beckhoff RT Linux onto "%s"\n' "${auto_install_disk}"
		exit 1
	fi

	touch "${success_marker}"
	printf 'Installation of Beckhoff RT Linux onto "%s" succeeded\n' "${auto_install_disk}"
}

set -e
set -u

main > /dev/stdout 2>&1
