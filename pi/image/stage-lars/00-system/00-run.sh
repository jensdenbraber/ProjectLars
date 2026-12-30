#!/bin/bash -e

# Lars's fixed SSH host key pair, so every flash answers with the same key.
# build.sh puts the pair in files/.
install -v -m 0600 files/ssh_host_ed25519_key "${ROOTFS_DIR}/etc/ssh/ssh_host_ed25519_key"
install -v -m 0644 files/ssh_host_ed25519_key.pub "${ROOTFS_DIR}/etc/ssh/ssh_host_ed25519_key.pub"
install -v -m 0644 files/10-lars-hostkey.conf "${ROOTFS_DIR}/etc/ssh/sshd_config.d/10-lars-hostkey.conf"

# Without these, the first boot replaces the keys with fresh ones: the mask
# stops Raspberry Pi OS's own regeneration, the drop-in cloud-init's
# (ssh_deletekeys defaults to true).
install -v -d "${ROOTFS_DIR}/etc/cloud/cloud.cfg.d"
install -v -m 0644 files/99-lars-hostkeys.cfg "${ROOTFS_DIR}/etc/cloud/cloud.cfg.d/99-lars-hostkeys.cfg"
on_chroot <<- EOF2
	systemctl mask regenerate_ssh_host_keys.service
EOF2

# Journal on the card (capped), hardware watchdog.
install -v -d "${ROOTFS_DIR}/etc/systemd/journald.conf.d" "${ROOTFS_DIR}/etc/systemd/system.conf.d"
install -v -m 0644 files/10-lars-journal.conf "${ROOTFS_DIR}/etc/systemd/journald.conf.d/10-lars-journal.conf"
install -v -m 0644 files/10-lars-watchdog.conf "${ROOTFS_DIR}/etc/systemd/system.conf.d/10-lars-watchdog.conf"
install -v -d "${ROOTFS_DIR}/var/log/journal"

# Swap in compressed RAM only, nothing on the card. pi-gen's stage2 installs
# rpi-swap, whose default (zram plus a file on the card) must be switched off.
# (pi-gen's export-image already mounts the root with noatime in /etc/fstab,
# and has no swap partition.)
install -v -d "${ROOTFS_DIR}/etc/rpi/swap.conf.d"
install -v -m 0644 files/10-lars-swap.conf "${ROOTFS_DIR}/etc/rpi/swap.conf.d/10-lars-swap.conf"

# Lars's Wi-Fi: build.sh wrote the connection from secrets.env. Only root
# can read it.
install -v -d -m 0755 "${ROOTFS_DIR}/etc/NetworkManager/system-connections"
install -v -m 0600 files/lars-wifi.nmconnection "${ROOTFS_DIR}/etc/NetworkManager/system-connections/lars-wifi.nmconnection"

# GPIO4 (the water pump's relay, as assumed until the visit) is an input
# pulled down from the firmware's first moment, until the pin service takes it.
config_txt="${ROOTFS_DIR}/boot/firmware/config.txt"
if ! grep -q '^gpio=4=ip,pd$' "${config_txt}"; then
	printf '\n[all]\ngpio=4=ip,pd\n' >>"${config_txt}"
fi
