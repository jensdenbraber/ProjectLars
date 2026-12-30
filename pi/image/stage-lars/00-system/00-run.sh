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
