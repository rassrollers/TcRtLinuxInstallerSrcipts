#!/bin/sh

set -u

# INTERNAL CONSTANT: do not normally edit. This must match 200-copy-packages.installer.
# There are no user-configurable values in this script.
readonly package_dir="/var/cache/rtlinux-packages"

# Installs all packages copied to /var/cache/rtlinux-packages by
# post_install.d/200-copy-packages.installer. No network is needed, so every
# dependency that is not part of Beckhoff RT Linux must be among the packages.
#
# The output is written to the log file below and stays there after a reboot.
main() {
    echo "[800-install-packages] INFO: $(date) Installing packages from ${package_dir}"

    set -- "${package_dir}"/*.deb
    if [ ! -e "${1}" ]; then
        echo "[800-install-packages] INFO: No packages to install in ${package_dir}"
        return 0
    fi

    echo "[800-install-packages] INFO: Packages: $*"

    # No questions during the installation
    export DEBIAN_FRONTEND=noninteractive
    # apt sorts the packages in the right order. Recommended packages are not
    # installed, apt would try to download the ones that are not in the directory.
    if ! apt-get install --yes --no-install-recommends "$@"; then
        echo "[800-install-packages] ERROR: One or more packages failed to install" >&2
        echo "[800-install-packages] ERROR: The packages are kept in ${package_dir}" >&2
        return 1
    fi

    echo "[800-install-packages] INFO: Successfully installed all packages"
    rm -rf "${package_dir}"
    echo "[800-install-packages] INFO: Package installation complete"
}

if main >> /var/log/rtlinux-install-packages.log 2>&1; then
    echo "[800-install-packages] INFO: Package installation complete, see /var/log/rtlinux-install-packages.log"
else
    echo "[800-install-packages] ERROR: Package installation failed, see /var/log/rtlinux-install-packages.log" >&2
    exit 1
fi
