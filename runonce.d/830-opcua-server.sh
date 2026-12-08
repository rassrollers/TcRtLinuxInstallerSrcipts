#!/bin/sh
# The indentation of the XML lines in this script is important for XML readability!

set -e
set -u

# USER CONFIGURATION: change these values for the target system.
# Single-quote passwords and other values that contain shell-special characters.
# Name of the OPC UA Data Access server instance.
da_name="PLC1"
# ADS port of the TwinCAT PLC runtime.
da_adsport="851"
# AMS NetID of the PLC.
da_amsnetid="192.168.1.10.1.1"
# IP address used in OPC UA endpoint URIs.
server_ip_address="192.168.1.10"
# "true" allows unencrypted and unauthenticated OPC UA connections.
server_none_certificate="false"
# "true" allows anonymous OPC UA logins with non-root Users permissions.
user_anonymous="false"
# Password for the OPC UA Administrator.
admin_password='1'

# INTERNAL CONSTANTS: do not normally edit these.
readonly package="tf6100-opc-ua-server"
readonly config_dir="/etc/TwinCAT/Functions/TF6100-OPC-UA/TcOpcUaServer"
readonly da_config="${config_dir}/TcUaDaConfig.xml"
readonly server_config="${config_dir}/TcUaServerConfig.xml"
readonly security_config="${config_dir}/TcUaSecurityConfig.xml"

# Sets up the TF6100 OPC UA server.
#
# The configuration files are part of the package tf6100-opc-ua-server, so this
# script must run after 800-install-packages.sh. The OPC UA server reads the
# files when it starts, the changes take effect after the reboot.
#
# The output is written to the log file below and stays there after a reboot.
exec >> /var/log/rtlinux-runonce.log 2>&1

echo "[830-opcua-server] INFO: $(date) Setting up the OPC UA server"

case "${server_none_certificate}" in
    true|false) ;;
    *)
        echo "[830-opcua-server] ERROR: OPCUA_SERVER_NONE_CERTIFICATE must be true or false" >&2
        exit 1
        ;;
esac

case "${user_anonymous}" in
    true|false) ;;
    *)
        echo "[830-opcua-server] ERROR: OPCUA_USER_ANONYMOUS must be true or false" >&2
        exit 1
        ;;
esac

# Escape a value so it can be used as XML text or attribute value
xml_escape() {
    printf '%s' "${1}" | sed \
        -e 's/&/\&amp;/g' \
        -e 's/</\&lt;/g' \
        -e 's/>/\&gt;/g' \
        -e 's/"/\&quot;/g' \
        -e "s/'/\&apos;/g"
}

# Escape a value so it can be used as the replacement in a sed s|...|...| command
sed_escape_replacement() {
    printf '%s' "${1}" | sed \
        -e 's/\\/\\\\/g' \
        -e 's/&/\\&/g' \
        -e 's/|/\\|/g'
}

# Usage: require_single_line <name> <value>
require_single_line() {
    _name="${1}"
    _value="${2}"
    _line_break='
'
    _carriage_return=$(printf '\r')

    case "${_value}" in
        *"${_line_break}"*|*"${_carriage_return}"*)
            echo "[830-opcua-server] ERROR: ${_name} must not contain line breaks" >&2
            exit 1
            ;;
    esac
}

# Keep a copy of a file as it was delivered
# Usage: keep_original <file>
keep_original() {
    if [ ! -f "${1}.orig" ]; then
        cp -p "${1}" "${1}.orig"
    fi
}

require_single_line "OPCUA_DA_NAME" "${da_name}"
require_single_line "OPCUA_DA_ADSPORT" "${da_adsport}"
require_single_line "OPCUA_DA_AMSNETID" "${da_amsnetid}"
require_single_line "OPCUA_IP_ADDRESS" "${server_ip_address}"
require_single_line "IPC_PASSWORD" "${admin_password}"

da_name_xml=$(xml_escape "${da_name}")
da_adsport_xml=$(xml_escape "${da_adsport}")
da_amsnetid_xml=$(xml_escape "${da_amsnetid}")
server_ip_address_xml=$(xml_escape "${server_ip_address}")
admin_password_xml=$(xml_escape "${admin_password}")

if ! dpkg -s "${package}" > /dev/null 2>&1; then
    echo "[830-opcua-server] ERROR: Package ${package} is not installed, cannot configure the OPC UA server" >&2
    exit 1
fi

for _file in "${da_config}" "${server_config}"; do
    if [ ! -f "${_file}" ]; then
        echo "[830-opcua-server] ERROR: File does not exist: ${_file}" >&2
        exit 1
    fi
done

echo "[830-opcua-server] INFO: Update TcUaDaConfig.xml file"
keep_original "${da_config}"
sed -i \
    -e "s|<Name>.*</Name>|<Name>$(sed_escape_replacement "${da_name_xml}")</Name>|" \
    -e "s|<AdsPort>.*</AdsPort>|<AdsPort>$(sed_escape_replacement "${da_adsport_xml}")</AdsPort>|" \
    -e "s|<AdsNetId>.*</AdsNetId>|<AdsNetId>$(sed_escape_replacement "${da_amsnetid_xml}")</AdsNetId>|" \
    "${da_config}"

if ! grep -Fq "<Name>${da_name_xml}</Name>" "${da_config}" \
    || ! grep -Fq "<AdsPort>${da_adsport_xml}</AdsPort>" "${da_config}" \
    || ! grep -Fq "<AdsNetId>${da_amsnetid_xml}</AdsNetId>" "${da_config}"; then
    echo "[830-opcua-server] ERROR: TcUaDaConfig.xml is missing one or more expected elements" >&2
    exit 1
fi

echo "[830-opcua-server] INFO: Update TcUaServerConfig.xml file"
keep_original "${server_config}"
sed -i "s|\[NodeName\]|$(sed_escape_replacement "${server_ip_address_xml}")|g" "${server_config}"

if [ "${server_none_certificate}" = "true" ]; then
    if ! grep -Fq "http://opcfoundation.org/UA/SecurityPolicy#None" "${server_config}"; then
        if ! grep -q '^[[:space:]]*<SecuritySetting>' "${server_config}"; then
            echo "[830-opcua-server] ERROR: No SecuritySetting found in TcUaServerConfig.xml" >&2
            exit 1
        fi
        echo "[830-opcua-server] INFO: Adding security settings for None certificate"
        # Added in front of the first SecuritySetting of the endpoint
        sed -i '0,/^[[:space:]]*<SecuritySetting>/ {
/^[[:space:]]*<SecuritySetting>/i\
         <SecuritySetting>\
            <SecurityPolicy>http://opcfoundation.org/UA/SecurityPolicy#None</SecurityPolicy>\
            <MessageSecurityMode>None</MessageSecurityMode>\
         </SecuritySetting>
}' "${server_config}"

        if ! grep -Fq "http://opcfoundation.org/UA/SecurityPolicy#None" "${server_config}"; then
            echo "[830-opcua-server] ERROR: Security setting for None certificate was not added" >&2
            exit 1
        fi
    else
        echo "[830-opcua-server] INFO: Security setting for None certificate already exists"
    fi
fi

echo "[830-opcua-server] INFO: Update TcUaSecurityConfig.xml file"
if [ ! -f "${security_config}" ]; then
    echo "[830-opcua-server] INFO: TcUaSecurityConfig.xml does not exist, creating a new one"
    cat > "${security_config}" <<EOF
<?xml version="1.0"?>
<TcUaSecurityConfig xmlns:xsd="http://www.w3.org/2001/XMLSchema"
    xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
    <Groups>
        <Group Name="Guests" Access="0x0">
            <DefaultAccess Namespace="http://opcfoundation.org/UA/" Access="0xB" />
        </Group>
        <Group Name="Users" MemberOf="Guests" Access="0x0">
            <DefaultAccess Namespace="urn:${server_ip_address_xml}:BeckhoffAutomation:TcOpcUaServer:1" Access="0x11B" />
            <DefaultAccess Namespace="http://opcfoundation.org/UA/DI/" Access="0x11B" />
            <DefaultAccess Namespace="http://PLCopen.org/OpcUa/IEC61131-3/" Access="0x11B" />
            <DefaultAccess Namespace="urn:BeckhoffAutomation:Ua:Types:GlobalTypes" Access="0x11B" />
            <DefaultAccess Namespace="http://Beckhoff.com/TwinCAT/TF6100/Server/Configuration" Access="0xB" />
            <DefaultAccess Namespace="urn:BeckhoffAutomation:Ua:AC" Access="0x11B" />
            <DefaultAccess Namespace="urn:BeckhoffAutomation:Ua:${da_name_xml}" Access="0x3FF" />
        </Group>
        <Group Name="Administrators" MemberOf="Users" Access="0x0">
            <DefaultAccess Namespace="*" Access="0x3FF" />
        </Group>
    </Groups>
    <Users>
        <User Name="Administrator" Auth="OS" Password="${admin_password_xml}" IsRoot="true" MemberOf="Administrators" />
    </Users>
    <AccessInfos />
</TcUaSecurityConfig>
EOF
else
    echo "[830-opcua-server] INFO: TcUaSecurityConfig.xml exists, updating users"
    if ! grep -Fq "<Users>" "${security_config}"; then
        echo "[830-opcua-server] ERROR: TcUaSecurityConfig.xml does not contain a Users section" >&2
        exit 1
    fi

    # Replace only the Administrator user, other users are kept
    sed -i '/<User[[:space:]].*Name="Administrator"/d' "${security_config}"
    sed -i '/<Users>/a\
        <User Name="Administrator" Auth="OS" Password="__OPCUA_ADMIN_PASSWORD__" IsRoot="true" MemberOf="Administrators" />' "${security_config}"
    sed -i "/Name=\"Administrator\"/s|__OPCUA_ADMIN_PASSWORD__|$(sed_escape_replacement "${admin_password_xml}")|" "${security_config}"
fi

# Remove any existing Anonymous user so it is never added twice, then add it if enabled
sed -i '/<User[[:space:]].*Name="Anonymous"/d' "${security_config}"
if [ "${user_anonymous}" = "true" ]; then
    echo "[830-opcua-server] INFO: Adding Anonymous user with non-root Users permissions"
    sed -i '/<Users>/a\
        <User Name="Anonymous" Auth="None" IsRoot="false" MemberOf="Users" />' "${security_config}"
fi

echo "[830-opcua-server] INFO: Done setting up the OPC UA server"
