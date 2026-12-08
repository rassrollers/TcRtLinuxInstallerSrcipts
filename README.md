# TcRtLinuxInstallerScripts

Template scripts for configuring Beckhoff RT Linux during the USB installer process.

**Tested on a C6015 with Beckhoff RT Linux installer build 440542 (Debian Trixie, amd64).**

[InfoSys: Beckhoff RT Linux](https://infosys.beckhoff.com/english.php?content=../content/1033/beckhoff_rt_linux/index.html)

## Usage

Copy the desired scripts and supporting directories to the `INSTALLER/` directory on the
Beckhoff RT Linux USB installer. Modify the configuration values near the top of each
script before installation. Scripts are executed in ascending numerical order within
each stage.

The scripts contain working defaults, but review all values before deployment, especially
passwords, disk selection, IP addresses, memory sizes, and CPU allocation. The default
Administrator and OPC UA passwords are `1` and should be changed before use.

### Choosing which variables to edit

At the top of each script, values under `USER CONFIGURATION` are intended to be changed
for the target system. Values under `INTERNAL CONSTANTS`, `INTERNAL PATHS AND STATE`, or
similar headings are used by the script and should normally be left unchanged. Runtime
state such as `copied_files` and `count` is initialized by the script and must not be
edited. Scripts explicitly marked as having no user-configurable values require only
the appropriate installer directory and companion scripts.

> [!WARNING]
> `100_autoinstall_rtlinux.sh` installs Beckhoff RT Linux without a confirmation prompt.
> All data on the selected disk will be erased. If no disk is configured, the script
> selects the largest suitable disk while excluding detected installer-media disks.

## Directory structure on the USB

```text
INSTALLER/
|-- autorun/
|   |-- 100_autoinstall_rtlinux.sh
|   `-- 990_shutdown.sh
|-- post_install.d/
|   |-- 120-copy-runonce.installer
|   |-- 140-network-setup.chroot
|   |-- 150-firewall-setup.chroot
|   |-- 160-ntp-setup.chroot
|   |-- 170-login-template.chroot
|   |-- 180-keyboard-layout.chroot
|   |-- 200-copy-packages.installer
|   `-- 240-copy-nginx.installer
|-- runonce.d/
|   |-- 800-install-packages.sh
|   |-- 810-isolate-cpu-core.sh
|   |-- 820-tcRegistry-setup.sh
|   |-- 830-opcua-server.sh
|   |-- 840-nginx-locations.sh
|   `-- 999_reboot.sh
|-- packages/
|   `-- *.deb
`-- nginx/
    `-- *.conf
```

Only copy the optional `packages/` and `nginx/` content required by the corresponding
scripts.

## autorun scripts

Scripts in `INSTALLER/autorun/` run before the installer main menu is shown, in
alphabetical order.

| Script | Required | Description |
|---|---|---|
| `100_autoinstall_rtlinux.sh` | No | Installs Beckhoff RT Linux unattended onto the configured or automatically selected disk |
| `990_shutdown.sh` | No | Powers off the IPC only after `100_autoinstall_rtlinux.sh` reports a successful installation |

Use `990_shutdown.sh` together with `100_autoinstall_rtlinux.sh` when the IPC should
power off after an unattended installation. If installation fails, the IPC remains
powered on for inspection.

## post_install.d template scripts

`.installer` scripts run in the live installer environment. `.chroot` scripts run inside
the newly installed system.

| Script | Type | Required | Description |
|---|---|---|---|
| `120-copy-runonce.installer` | installer | Yes, when using `runonce.d` | Copies the run-once scripts to `/var/runonce` and makes them executable |
| `140-network-setup.chroot` | chroot | No | Keeps DHCP or configures a static address for the selected network interface |
| `150-firewall-setup.chroot` | chroot | No | Enables or disables nftables, controls unencrypted ADS, and adds custom rules |
| `160-ntp-setup.chroot` | chroot | No | Configures a systemd-timesyncd NTP server |
| `170-login-template.chroot` | chroot | No | Sets the console and SSH login message in `/etc/motd` |
| `180-keyboard-layout.chroot` | chroot | No | Sets the keyboard layout and refreshes the console keymap cache |
| `200-copy-packages.installer` | installer | No* | Copies `INSTALLER/packages/*.deb` to `/var/cache/rtlinux-packages` |
| `240-copy-nginx.installer` | installer | No** | Copies `INSTALLER/nginx/*.conf` to `/var/cache/rtlinux-nginx` |

\* `200-copy-packages.installer` and `800-install-packages.sh` depend on each other;
include both or neither.

\** `240-copy-nginx.installer` and `840-nginx-locations.sh` depend on each other;
include both or neither.

### Downloading packages for offline installation

The installer does not need to access the Beckhoff Package Server during installation.
Download the required `.deb` files on a running Beckhoff RT Linux system and include
them in `INSTALLER/packages/`.

Use a freshly installed IPC with the same RT Linux build as the target installation,
internet access, and the packages not yet installed. You also need a myBeckhoff account.
See the
[Beckhoff package-management documentation](https://infosys.beckhoff.com/content/1033/beckhoff_rt_linux/17350408843.html)
for the package server configuration.

1. Create a temporary APT authentication file:

```sh
sudo touch /tmp/bhf.conf
sudo chmod 600 /tmp/bhf.conf
sudo nano /tmp/bhf.conf
```

Use this format and replace the example credentials with your myBeckhoff account:

```text
machine deb.beckhoff.com
login example@mail.com
password xyz123

machine deb-mirror.beckhoff.com
login example@mail.com
password xyz123
```

2. Update the package information and clear APT's download cache:

```sh
sudo apt-get -o Dir::Etc::netrc=/tmp/bhf.conf update
sudo apt-get clean
```

3. Search for the package names if needed, then download the required packages and
their dependencies without installing them:

```sh
apt search TwinCAT
sudo apt-get -o Dir::Etc::netrc=/tmp/bhf.conf install --download-only --yes tc31-xar-um tf5000-nc-ptp-xar tf6100-opc-ua-server
```

Only list packages required by the scripts included in the installer. For example,
omit `tf6100-opc-ua-server` if `830-opcua-server.sh` is not used.

Do not add `--no-install-recommends` to this download command. Recommended packages,
including `libtcrte` and its dependencies, are required for TwinCAT Real-Time
Ethernet. `800-install-packages.sh` can still use `--no-install-recommends` later
because all downloaded recommended packages are passed to APT explicitly.

4. Copy the downloaded files out of APT's cache and remove the temporary credentials:

```sh
mkdir -p "$HOME/rtlinux-debs"
cp /var/cache/apt/archives/*.deb "$HOME/rtlinux-debs/"
sudo rm /tmp/bhf.conf
```

5. Copy the files from the IPC to the `INSTALLER/packages/` directory on the USB
installer. For example, from PowerShell on the PC:

```powershell
scp "Administrator@<IP_ADDRESS>:rtlinux-debs/*.deb" INSTALLER\packages\
```

Do not copy the temporary APT authentication file to the USB installer.

### Custom Nginx locations

Place each custom location in `INSTALLER/nginx/` as a separate `.conf` file. For
example, `INSTALLER/nginx/my-service.conf`:

```nginx
location /my-service/ {
    proxy_pass http://127.0.0.1:8080/;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $scheme;
}
```

Include both `240-copy-nginx.installer` and `840-nginx-locations.sh` to install these
files. During installation they are copied to `/var/cache/rtlinux-nginx`; on first
boot they are added to `/usr/share/mdpwebservice-bhf/locations`, validated with
`nginx -t`, and activated by the final reboot.

Only letters, numbers, dots, dashes, and underscores are allowed in snippet filenames.
Do not use a filename that already exists in the Beckhoff locations directory.

## runonce.d template scripts

These scripts run once on the first boot of the installed system. The
`120-copy-runonce.installer` script copies them in executable form to `/var/runonce`,
where the Beckhoff RT Linux run-once service executes and removes them.

| Script | Required | Description |
|---|---|---|
| `800-install-packages.sh` | No* | Installs copied `.deb` packages without network access |
| `810-isolate-cpu-core.sh` | No | Configures the CPU cores shared with Linux; requires `tcsysconf` and a reboot |
| `820-tcRegistry-setup.sh` | No | Configures the TwinCAT AMS NetID and memory settings; requires the TwinCAT system service |
| `830-opcua-server.sh` | No | Configures the TF6100 OPC UA server; requires `tf6100-opc-ua-server` |
| `840-nginx-locations.sh` | No** | Adds custom location files to the IPC HTTPS website |
| `999_reboot.sh` | Yes | Reboots after the first-boot configuration and must be the last run-once script |

Package-dependent scripts must run after `800-install-packages.sh`. Put all required
packages in `INSTALLER/packages/`; dependencies not supplied by Beckhoff RT Linux must
also be included.

## Logs

- Autorun output is written to standard output (`/dev/stdout`).
- `800-install-packages.sh` logs to `/var/log/rtlinux-install-packages.log`.
- The remaining run-once scripts log to `/var/log/rtlinux-runonce.log`.

## Script ordering

Script names determine execution order within each stage. Keep the supplied prefixes
unless the intended execution sequence is intentionally changed. The package
installation script must remain before package-dependent configuration scripts, and
`999_reboot.sh` must remain last.
