#!/bin/sh

set -e
set -u

# INTERNAL PATHS AND RUNTIME STATE: do not edit.
# There are no user-configurable values; add Nginx snippets to INSTALLER/nginx/.
readonly source_dir="/var/cache/rtlinux-nginx"
readonly locations_dir="/usr/share/mdpwebservice-bhf/locations"
readonly ssl_cert="/etc/TwinCAT/3.1/Target/Certificates/IPCDiagnostics.crt"
# Runtime list of newly copied files, used for rollback; do not edit.
copied_files=""

# Adds the specific Nginx location files to the HTTPS website of the IPC.
#
# The files are copied to /var/cache/rtlinux-nginx by
# post_install.d/240-copy-nginx.installer. The website of Beckhoff
# (/etc/nginx/sites-available/mdpwebservice-bhf.conf) includes every *.conf file
# in the locations directory below, so the files only have to be copied there.
# The files of Beckhoff are not changed.
#
# Nginx reads the files when it starts, the changes take effect after the reboot.
#
# The output is written to the log file below and stays there after a reboot.
exec >> /var/log/rtlinux-runonce.log 2>&1

# Remove the files copied by this script, so Nginx is left as it was
remove_copied_files() {
    for _file in ${copied_files}; do
        rm -f "${locations_dir}/${_file}"
    done
}

echo "[840-nginx-locations] INFO: $(date) Adding Nginx location files"

set -- "${source_dir}"/*.conf
if [ ! -e "${1}" ]; then
    echo "[840-nginx-locations] INFO: No Nginx location files in ${source_dir}, nothing to add"
    exit 0
fi

if [ ! -d "${locations_dir}" ]; then
    echo "[840-nginx-locations] ERROR: Directory does not exist: ${locations_dir}" >&2
    exit 1
fi

# A file with the name of an existing file would replace a location of Beckhoff
for _source in "$@"; do
    _name="$(basename "${_source}")"
    case "${_name}" in
        *[!A-Za-z0-9._-]*)
            echo "[840-nginx-locations] ERROR: ${_name}: only letters, numbers, dot, dash and underscore are allowed in the file name" >&2
            exit 1
            ;;
    esac
    if [ -e "${locations_dir}/${_name}" ]; then
        echo "[840-nginx-locations] ERROR: ${locations_dir}/${_name} already exists, give your file another name" >&2
        exit 1
    fi
done

for _source in "$@"; do
    _name="$(basename "${_source}")"
    echo "[840-nginx-locations] INFO: Adding ${_name}"
    # Remove the carriage returns of a file with Windows line endings
    sed 's/\r$//' "${_source}" > "${locations_dir}/${_name}"
    chmod 644 "${locations_dir}/${_name}"
    copied_files="${copied_files} ${_name}"
done

# Only keep the files if Nginx accepts the configuration.
# The test loads the SSL certificate, so it is skipped if the certificate does not exist yet.
if ! command -v nginx > /dev/null 2>&1; then
    remove_copied_files
    echo "[840-nginx-locations] ERROR: nginx not found, the location files are not added" >&2
    exit 1
fi

if [ -f "${ssl_cert}" ]; then
    if ! nginx -t; then
        remove_copied_files
        echo "[840-nginx-locations] ERROR: Nginx does not accept the location files, they are not added" >&2
        echo "[840-nginx-locations] ERROR: The files are kept in ${source_dir}" >&2
        exit 1
    fi
else
    echo "[840-nginx-locations] WARNING: ${ssl_cert} does not exist yet, skipping the Nginx configuration test"
fi

rm -rf "${source_dir}"
echo "[840-nginx-locations] INFO: Done adding Nginx location files"
