#!/bin/bash -e

# Zigbee2MQTT, natively, in /opt/zigbee2mqtt: Node.js in node/, the built
# program in app/. Both downloads are checked against the checksums in
# versions, and a wrong one stops the build. build.sh puts Lars's network
# values in files/network.env, which only root can read.
# shellcheck source=/dev/null
. ./versions

for v in NODE_VERSION NODE_SHA256 Z2M_VERSION Z2M_SHA256; do
	if [ -z "${!v}" ]; then
		echo "versions has no ${v}" >&2
		exit 1
	fi
done

# The user: no login, in dialout for the adapter. Its home is its data.
on_chroot <<- EOF2
	adduser --system --group --home /var/lib/zigbee2mqtt --no-create-home \
		--shell /usr/sbin/nologin zigbee2mqtt
	usermod -aG dialout zigbee2mqtt
	install -d -o zigbee2mqtt -g zigbee2mqtt -m 0700 /var/lib/zigbee2mqtt
EOF2

# The network values, outside the pushed files.
install -v -d -m 0755 "${ROOTFS_DIR}/etc/lars"
install -v -m 0600 files/network.env "${ROOTFS_DIR}/etc/lars/zigbee2mqtt-network.env"

# The downloads happen in the chroot, for the Pi's own architecture. The
# compiler is for unix-dgram (systemd readiness and the watchdog), the only
# native module without an arm64 prebuild; it goes again afterwards.
build=/tmp/z2m-build
install -v -d "${ROOTFS_DIR}${build}"
cat >"${ROOTFS_DIR}${build}/build.sh" <<- EOF2
	#!/bin/bash -e
	cd ${build}
	curl -fsSL -o node.tar.xz "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-arm64.tar.xz"
	echo "${NODE_SHA256}  node.tar.xz" | sha256sum -c -
	curl -fsSL -o z2m.tar.gz "https://github.com/Koenkk/zigbee2mqtt/archive/refs/tags/${Z2M_VERSION}.tar.gz"
	echo "${Z2M_SHA256}  z2m.tar.gz" | sha256sum -c -

	install -d /opt/zigbee2mqtt/node /opt/zigbee2mqtt/app
	tar -xJf node.tar.xz -C /opt/zigbee2mqtt/node --strip-components=1
	tar -xzf z2m.tar.gz -C /opt/zigbee2mqtt/app --strip-components=1

	export PATH=/opt/zigbee2mqtt/node/bin:\${PATH}
	export COREPACK_HOME=${build}/corepack CI=true
	cd /opt/zigbee2mqtt/app
	corepack pnpm install --frozen-lockfile
	corepack pnpm run build
	corepack pnpm prune --prod
EOF2
chmod 0755 "${ROOTFS_DIR}${build}/build.sh"

on_chroot <<- EOF2
	apt-mark manual curl ca-certificates xz-utils python3
	apt-get update
	apt-get install -y --no-install-recommends curl ca-certificates xz-utils python3 g++ make
	${build}/build.sh
	apt-get purge -y --auto-remove g++ make
	rm -rf ${build} /root/.cache /root/.npm /root/.local/share/pnpm
EOF2

# The unit's link is made by 90-release, which comes after this stage, so it
# is enabled here by hand: what `systemctl enable` would do.
install -v -d "${ROOTFS_DIR}/etc/systemd/system/multi-user.target.wants"
ln -sfn /etc/systemd/system/lars-zigbee2mqtt.service \
	"${ROOTFS_DIR}/etc/systemd/system/multi-user.target.wants/lars-zigbee2mqtt.service"
