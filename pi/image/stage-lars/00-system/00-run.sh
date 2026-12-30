#!/bin/bash -e

# Lars's fixed SSH host key pair, so every flash answers with the same key.
# build.sh puts the pair in files/.
install -v -m 0600 files/ssh_host_ed25519_key "${ROOTFS_DIR}/etc/ssh/ssh_host_ed25519_key"
install -v -m 0644 files/ssh_host_ed25519_key.pub "${ROOTFS_DIR}/etc/ssh/ssh_host_ed25519_key.pub"
install -v -m 0644 files/10-lars-hostkey.conf "${ROOTFS_DIR}/etc/ssh/sshd_config.d/10-lars-hostkey.conf"

# Without this, the first boot replaces the keys with fresh ones.
on_chroot <<- EOF2
	systemctl mask regenerate_ssh_host_keys.service
EOF2
