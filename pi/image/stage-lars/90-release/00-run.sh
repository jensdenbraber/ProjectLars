#!/bin/bash -e

# build.sh puts the assembled release folder in files/release/ and the
# image's own facts in files/lars-image.
release=files/release
commit=$(sed -n 's/^commit=//p' "${release}/RELEASE")
if [ -z "${commit}" ]; then
	echo "files/release/RELEASE has no commit line" >&2
	exit 1
fi

releases="${ROOTFS_DIR}/opt/lars/releases"
install -v -d -m 0755 "${ROOTFS_DIR}/opt/lars" "${releases}"
cp -a "${release}" "${releases}/${commit}"
ln -sfn "/opt/lars/releases/${commit}" "${ROOTFS_DIR}/opt/lars/current"

# Every fixed path on the Pi is a link into current. A links line is
# "<path on the Pi> <file in the program's folder>".
for links in "${releases}/${commit}"/files/*/links; do
	[ -e "${links}" ] || continue
	program=$(basename "$(dirname "${links}")")
	while read -r path target; do
		case "${path}" in
		'' | '#'*) continue ;;
		esac
		install -d "$(dirname "${ROOTFS_DIR}${path}")"
		ln -sfn "/opt/lars/current/files/${program}/${target}" "${ROOTFS_DIR}${path}"
	done <"${links}"
done

install -v -m 0644 files/lars-image "${ROOTFS_DIR}/etc/lars-image"

# Mosquitto 2.0.21 warns about an ACL file that others can read or that
# mosquitto doesn't own, and later versions will refuse it. The user exists
# from 10-mosquitto, whose packages come first.
acl="/opt/lars/releases/${commit}/files/mosquitto/acl"
if [ -e "${ROOTFS_DIR}${acl}" ]; then
	on_chroot <<- EOF2
		chown mosquitto:mosquitto "${acl}"
		chmod 600 "${acl}"
	EOF2
fi
