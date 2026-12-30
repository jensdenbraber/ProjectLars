#!/usr/bin/env bash
# Builds the Pi's image with pi-gen, in Docker, from one commit.
#
#   pi/build.sh [--test] [<commit>]      (default commit: HEAD)
#
# An image for Lars reads secrets.env and the SSH host key pair beside it,
# and stops on CRLF line endings or a REPLACE_ME in secrets.env.
# --test reads secrets.example.env instead, as CI does, and names the image
# lars-test-<describe>, so it can't be mistaken for one for Lars. The host
# key pair must still sit beside the secrets file; --test makes a throwaway
# login key if pi/image/lars.pub isn't committed yet.
#
# Settings, from the environment:
#   LARS_BUILD_DIR  where pi-gen is cloned (default ~/lars-pi-gen). Not the
#                   trial's ~/pi-gen, which has CLEAN=1 and SKIP files.
#   LARS_IMAGE_DIR  where the image is kept (default ~/lars-images). Keep it
#                   outside the repo and outside synced folders.
#
# The result is lars-<describe>.img.xz and its .info in LARS_IMAGE_DIR.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
pi="${repo}/pi"
build_dir=${LARS_BUILD_DIR:-${HOME}/lars-pi-gen}
image_dir=${LARS_IMAGE_DIR:-${HOME}/lars-images}

test_image=0
if [ "${1:-}" = "--test" ]; then
	test_image=1
	shift
fi
commit_arg=${1:-HEAD}

die() {
	echo "build.sh: $*" >&2
	exit 1
}

if [ "${test_image}" = 1 ]; then
	secrets_file="${repo}/secrets.example.env"
	prefix_extra=test-
else
	secrets_file="${repo}/secrets.env"
	prefix_extra=
	[ -f "${secrets_file}" ] || die "${secrets_file} is missing: copy secrets.example.env and fill it in"
	if grep -q $'\r' "${secrets_file}"; then
		die "${secrets_file} has CRLF line endings"
	fi
	if grep -q REPLACE_ME "${secrets_file}"; then
		die "${secrets_file} still has REPLACE_ME values"
	fi
fi
secrets_dir=$(dirname "${secrets_file}")
host_key="${secrets_dir}/ssh_host_ed25519_key"
if [ ! -f "${host_key}" ] || [ ! -f "${host_key}.pub" ]; then
	die "the SSH host key pair ${host_key}(.pub) is missing"
fi

# shellcheck source=/dev/null
. "${secrets_file}"
: "${PI_LOGIN_PASSWORD:?PI_LOGIN_PASSWORD is not set in ${secrets_file}}"
: "${LARS_WIFI_SSID:?LARS_WIFI_SSID is not set in ${secrets_file}}"
: "${LARS_WIFI_PASSWORD:?LARS_WIFI_PASSWORD is not set in ${secrets_file}}"
: "${ZIGBEE_NETWORK_KEY:?ZIGBEE_NETWORK_KEY is not set in ${secrets_file}}"
: "${ZIGBEE_PAN_ID:?ZIGBEE_PAN_ID is not set in ${secrets_file}}"
: "${ZIGBEE_EXT_PAN_ID:?ZIGBEE_EXT_PAN_ID is not set in ${secrets_file}}"
# A WPA passphrase is 8-63 characters, and a keyfile value ends at the line.
if [ "${#LARS_WIFI_PASSWORD}" -lt 8 ] || [ "${#LARS_WIFI_PASSWORD}" -gt 63 ]; then
	die "LARS_WIFI_PASSWORD in ${secrets_file} must be 8-63 characters"
fi
case "${LARS_WIFI_SSID}${LARS_WIFI_PASSWORD}" in
*$'\n'*) die "the Wi-Fi values in ${secrets_file} must be on one line" ;;
esac
case "${ZIGBEE_NETWORK_KEY}${ZIGBEE_PAN_ID}${ZIGBEE_EXT_PAN_ID}" in
*$'
'*) die "the Zigbee values in ${secrets_file} must be on one line" ;;
esac

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT

commit=$(git -C "${repo}" rev-parse --verify --quiet "${commit_arg}^{commit}") ||
	die "${commit_arg} is not a commit"

# The recipe, config and login key come from the commit, not the working
# tree (ADR 0007: committed files only). Only the git-ignored secrets and
# host key are read from the working tree.
src="${work}/src"
mkdir -p "${src}"
git -C "${repo}" archive "${commit}" pi/image | tar -x -C "${src}"
image_src="${src}/pi/image"

login_pub="${image_src}/lars.pub"
if [ ! -f "${login_pub}" ]; then
	[ "${test_image}" = 1 ] || die "pi/image/lars.pub is missing: make Lars's key (ssh-keygen -t ed25519) and commit its public half"
	ssh-keygen -q -t ed25519 -N '' -C 'lars-test' -f "${work}/login"
	login_pub="${work}/login.pub"
fi

"${pi}/assemble.sh" "${commit}" "${work}/release"
describe=$(sed -n 's/^describe=//p' "${work}/release/RELEASE")

# shellcheck source=/dev/null
. "${image_src}/config"
img_name="${IMG_NAME_PREFIX}-${prefix_extra}${describe}"

# A fresh clone each time: nothing is left over from a stopped build.
rm -rf "${build_dir}"
git clone --quiet --depth 1 --branch "${PIGEN_TAG}" https://github.com/RPi-Distro/pi-gen.git "${build_dir}"

stage="${build_dir}/stage-lars"
cp -a "${image_src}/stage-lars" "${stage}"
install -m 0600 "${host_key}" "${stage}/00-system/files/ssh_host_ed25519_key"
install -m 0644 "${host_key}.pub" "${stage}/00-system/files/ssh_host_ed25519_key.pub"
# Lars's Wi-Fi as a NetworkManager connection, root-only like the Pi's copy.
(
	umask 077
	printf '[connection]\nid=lars-wifi\ntype=wifi\nuuid=6f1c2a54-3b7e-4d0a-9a41-0c5e7d2b8f13\nautoconnect=true\n\n[wifi]\nmode=infrastructure\nssid=%s\n\n[wifi-security]\nkey-mgmt=wpa-psk\npsk=%s\n\n[ipv4]\nmethod=auto\n\n[ipv6]\nmethod=auto\n' \
		"${LARS_WIFI_SSID}" "${LARS_WIFI_PASSWORD}" >"${stage}/00-system/files/lars-wifi.nmconnection"
)
# Zigbee2MQTT's network values, root-only on the Pi. The unit's ExecStartPre
# reads them as text and refuses to start on a placeholder or default, so
# CI's test image carries values that never start it.
mkdir -p "${stage}/20-zigbee2mqtt/files"
(
	umask 077
	printf 'ZIGBEE_NETWORK_KEY=%s\nZIGBEE_PAN_ID=%s\nZIGBEE_EXT_PAN_ID=%s\n' \
		"${ZIGBEE_NETWORK_KEY}" "${ZIGBEE_PAN_ID}" "${ZIGBEE_EXT_PAN_ID}" >"${stage}/20-zigbee2mqtt/files/network.env"
)
mkdir -p "${stage}/90-release/files"
cp -a "${work}/release" "${stage}/90-release/files/release"
printf 'commit=%s\ndescribe=%s\nbuilt=%s\npigen_tag=%s\n' \
	"${commit}" "${describe}" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${PIGEN_TAG}" \
	>"${stage}/90-release/files/lars-image"
# Stage 2 is Lite; only stage-lars exports an image.
touch "${build_dir}/stage2/SKIP_IMAGES"

{
	grep -v '^PIGEN_TAG=\|^IMG_NAME_PREFIX=' "${image_src}/config"
	printf 'IMG_NAME=%q\n' "${img_name}"
	printf 'FIRST_USER_PASS=%q\n' "${PI_LOGIN_PASSWORD}"
	printf 'PUBKEY_SSH_FIRST_USER=%q\n' "$(cat "${login_pub}")"
} >"${build_dir}/config"

echo "Building ${img_name} from ${commit} in ${build_dir}"
(cd "${build_dir}" && ./build-docker.sh)

mkdir -p "${image_dir}"
shopt -s nullglob
img=("${build_dir}"/deploy/*"${img_name}".img.xz)
[ "${#img[@]}" = 1 ] || die "expected one ${img_name}.img.xz in ${build_dir}/deploy, found ${#img[@]}"
mv "${img[0]}" "${image_dir}/${img_name}.img.xz"
for info in "${build_dir}"/deploy/*"${img_name}".info; do
	mv "${info}" "${image_dir}/${img_name}.info"
done
echo "Image: ${image_dir}/${img_name}.img.xz"
