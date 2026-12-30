#!/usr/bin/env bash
# Zigbee2MQTT's ExecStartPre, run as root. Writes the data directory's
# configuration.yaml from the pushed configuration.yaml and the three network
# values in the image-only file, and refuses (exit 1, the reason in the
# journal) if any of the three is missing, GENERATE, REPLACE_ME or
# Zigbee2MQTT's documented default. So Zigbee2MQTT never forms a new network
# on the adapter. The values themselves are never printed.
#
# For a test off the Pi, these replace the Pi's paths:
#   LARS_ZIGBEE_NETWORK_FILE  the image-only file (/etc/lars/zigbee2mqtt-network.env)
#   LARS_ZIGBEE_PUSHED        the pushed configuration.yaml (beside this script)
#   LARS_ZIGBEE_DATA          the data directory (/var/lib/zigbee2mqtt)
#   LARS_ZIGBEE_OWNER         the owner of what it writes (zigbee2mqtt)
set -euo pipefail

network_file=${LARS_ZIGBEE_NETWORK_FILE:-/etc/lars/zigbee2mqtt-network.env}
pushed=${LARS_ZIGBEE_PUSHED:-$(dirname "${BASH_SOURCE[0]}")/configuration.yaml}
data=${LARS_ZIGBEE_DATA:-/var/lib/zigbee2mqtt}
owner=${LARS_ZIGBEE_OWNER:-zigbee2mqtt}

die() {
	echo "lars-zigbee2mqtt: not starting: $*" >&2
	exit 1
}

[ -f "${network_file}" ] || die "${network_file} is missing"
[ -f "${pushed}" ] || die "${pushed} is missing"

# Value of KEY in the network file, without spaces. Read, never sourced.
value() {
	sed -n "s/^$1=//p" "${network_file}" | tail -n 1 | tr -d ' \t\r"'"'"
}

# The documented defaults of Zigbee2MQTT's advanced: section.
default_key='[1,3,5,7,9,11,13,15,0,2,4,6,8,10,12,13]'
default_pan_id='6754'
default_ext_pan_id='[221,221,221,221,221,221,221,221]'

check() { # name, value, default, shape
	local name=$1 v=$2 default=$3 shape=$4
	[ -n "${v}" ] || die "${name} is missing"
	case "${v}" in
	GENERATE) die "${name} is GENERATE" ;;
	REPLACE_ME) die "${name} is REPLACE_ME" ;;
	esac
	[ "${v}" != "${default}" ] || die "${name} is Zigbee2MQTT's documented default"
	[[ ${v} =~ ${shape} ]] || die "${name} is not in the form of Zigbee2MQTT's advanced: section"
}

num='([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])'
key=$(value ZIGBEE_NETWORK_KEY)
pan_id=$(value ZIGBEE_PAN_ID)
ext_pan_id=$(value ZIGBEE_EXT_PAN_ID)
check ZIGBEE_NETWORK_KEY "${key}" "${default_key}" "^\[${num}(,${num}){15}\]\$"
check ZIGBEE_PAN_ID "${pan_id}" "${default_pan_id}" '^[0-9]{1,5}$'
check ZIGBEE_EXT_PAN_ID "${ext_pan_id}" "${default_ext_pan_id}" "^\[${num}(,${num}){7}\]\$"
[ "${pan_id}" -ge 1 ] && [ "${pan_id}" -le 65534 ] || die "ZIGBEE_PAN_ID is out of range"

# The pushed file holds none of the three, and one advanced: block to put
# them under.
if grep -Eq '^[[:space:]]*(network_key|pan_id|ext_pan_id):' "${pushed}"; then
	die "the pushed configuration.yaml holds a network value"
fi
[ "$(grep -c '^advanced:[[:space:]]*$' "${pushed}")" = 1 ] ||
	die "the pushed configuration.yaml needs exactly one advanced: block"

umask 077
tmp=$(mktemp "${data}/.configuration.yaml.XXXXXX")
trap 'rm -f "${tmp}"' EXIT
{
	while IFS= read -r line || [ -n "${line}" ]; do
		printf '%s\n' "${line}"
		if [[ ${line} =~ ^advanced:[[:space:]]*$ ]]; then
			printf '  network_key: %s\n  pan_id: %s\n  ext_pan_id: %s\n' "${key}" "${pan_id}" "${ext_pan_id}"
		fi
	done <"${pushed}"
} >"${tmp}"
chown "${owner}:" "${tmp}"
chmod 600 "${tmp}"
mv -f "${tmp}" "${data}/configuration.yaml"

# Zigbee2MQTT's own data files, empty if this is a fresh card.
for f in devices.yaml groups.yaml; do
	if [ ! -e "${data}/${f}" ]; then
		echo '{}' >"${data}/${f}"
		chown "${owner}:" "${data}/${f}"
	fi
done
