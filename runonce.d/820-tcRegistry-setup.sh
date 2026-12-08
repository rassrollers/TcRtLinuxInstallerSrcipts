#!/bin/sh

set -e
set -u

# USER CONFIGURATION: change these values for the target system.
# AMS NetID is hexadecimal, e.g. C0A8010A0101 for 192.168.1.10.1.1.
ams_net_id="C0A8010A0101"
# ADS router and heap memory values are specified in MB.
router_mem_mb="128"
heap_mem_mb="128"

# ADVANCED USER CONFIGURATION: normally leave these defaults unchanged.
startup_state="5"
log_message_type="4"

# INTERNAL CONSTANTS: do not normally edit these.
readonly registry_file="/etc/TwinCAT/3.1/TcRegistry.xml"
readonly service="TcSystemServiceUm"
readonly system_key='<Key Name="System">'

# Sets the AMS NetID and the memory settings of TwinCAT in TcRegistry.xml.
#
# TcRegistry.xml is created by the TwinCAT system service of the package
# tc31-xar-um, so this script must run after 800-install-packages.sh.
#
# The output is written to the log file below and stays there after a reboot.
exec >> /var/log/rtlinux-runonce.log 2>&1

# Print the lines of the System key
system_key_content() {
    sed -n "/${system_key}/,/<\/Key>/p" "${registry_file}"
}

# Set a value in the System key. An existing value is changed, a missing value is added.
# Usage: set_value <name> <type> <value>
set_value() {
    _name="${1}"
    _type="${2}"
    _value="${3}"

    if system_key_content | grep -q "<Value Name=\"${_name}\""; then
        echo "[820-tcRegistry-setup] INFO: Changing ${_name} to ${_value}"
        sed -i "/${system_key}/,/<\/Key>/ s|\(<Value Name=\"${_name}\"[^>]*>\)[^<]*\(</Value>\)|\1${_value}\2|" "${registry_file}"
    else
        echo "[820-tcRegistry-setup] INFO: Adding ${_name} with ${_value}"
        # \t is a tab, the file is indented with tabs
        sed -i "/${system_key}/a\\
\\t\\t\\t\\t\\t\\t<Value Name=\"${_name}\" Type=\"${_type}\">${_value}</Value>" "${registry_file}"
    fi

    # Verify the result
    if ! system_key_content | grep -q "<Value Name=\"${_name}\"[^>]*>${_value}</Value>"; then
        echo "[820-tcRegistry-setup] ERROR: ${_name} was not set in ${registry_file}" >&2
        exit 1
    fi
}

echo "[820-tcRegistry-setup] INFO: $(date) Update TcRegistry.xml file"

if ! systemctl cat "${service}" > /dev/null 2>&1; then
    echo "[820-tcRegistry-setup] ERROR: ${service} not found, is the package tc31-xar-um installed?" >&2
    exit 1
fi

# The TwinCAT system service creates TcRegistry.xml when it is started the first time
if [ ! -f "${registry_file}" ]; then
    echo "[820-tcRegistry-setup] INFO: ${registry_file} does not exist yet, starting ${service}"
    systemctl start "${service}" || true
    _wait=0
    while [ ! -f "${registry_file}" ] && [ "${_wait}" -lt 30 ]; do
        sleep 1
        _wait=$((_wait + 1))
    done
fi

if [ ! -f "${registry_file}" ]; then
    echo "[820-tcRegistry-setup] ERROR: File does not exist: ${registry_file}" >&2
    exit 1
fi

# The service must be stopped, otherwise it overwrites the changes
echo "[820-tcRegistry-setup] INFO: Stopping ${service}"
systemctl stop "${service}"

# Keep a copy of the file as it was delivered
if [ ! -f "${registry_file}.orig" ]; then
    cp -p "${registry_file}" "${registry_file}.orig"
fi

if ! grep -q "${system_key}" "${registry_file}"; then
    if ! grep -q '<Key Name="TwinCAT3">' "${registry_file}"; then
        echo "[820-tcRegistry-setup] ERROR: Key TwinCAT3 not found in ${registry_file}" >&2
        exit 1
    fi
    echo "[820-tcRegistry-setup] INFO: Adding the System key"
    sed -i "/<Key Name=\"TwinCAT3\">/a\\
\\t\\t\\t\\t\\t${system_key}\\
\\t\\t\\t\\t\\t</Key>" "${registry_file}"
fi

# AMS NetID in HEX, e.g. C0A8010A0101 is 192.168.1.10.1.1
set_value "AmsNetId" "BIN" "${ams_net_id}"
# ADS router memory in bytes, the value from the config is in MB
set_value "LockedMemSize" "DW" "$((router_mem_mb * 1024 * 1024))"
# Heap memory in bytes. TcRegistry.xml of Beckhoff RT Linux has HeapMemSize in bytes
# and not HeapMemSizeMB like TC/BSD, so the value from the config is converted.
set_value "HeapMemSize" "DW" "$((heap_mem_mb * 1024 * 1024))"
# TwinCAT starts in run mode
set_value "SysStartupState" "DW" "${startup_state}"
set_value "LogMessageType" "DW" "${log_message_type}"

echo "[820-tcRegistry-setup] INFO: Starting ${service}"
systemctl start "${service}"

echo "[820-tcRegistry-setup] INFO: Done updating TcRegistry.xml"
