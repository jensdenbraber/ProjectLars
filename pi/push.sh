#!/usr/bin/env bash
# Puts one commit live on Lars's Pi, or rolls back. Runs in WSL, over SSH
# with Lars's key, on Lars's Wi-Fi.
#
#   pi/push.sh <commit>
#   pi/push.sh --rollback
#
# A push first copies every program's `keep` files from the Pi to the laptop,
# with the programs running, then assembles the commit, copies it to
# /opt/lars/releases/<commit>/ and swaps /opt/lars/current to it (see
# push-remote.sh). Only committed files go in. Secrets and files the Pi writes
# itself are never pushed, and the clock isn't set.
#
# Settings, from the environment:
#   LARS_HOST       the Pi (default lars.local)
#   LARS_USER       its login (default pi)
#   LARS_KEY        Lars's private key (default ~/.ssh/lars_ed25519)
#   LARS_DATA_COPIES  where the data copies go (default ~/lars-data-copies).
#                   They hold Zigbee2MQTT's network key: keep them outside
#                   the repo and outside synced folders, and prune by hand.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
host=${LARS_HOST:-lars.local}
user=${LARS_USER:-pi}
key=${LARS_KEY:-${HOME}/.ssh/lars_ed25519}
copies=${LARS_DATA_COPIES:-${HOME}/lars-data-copies}
target="${user}@${host}"

die() {
	echo "push.sh: $*" >&2
	exit 1
}

if [ $# -ne 1 ]; then
	echo "usage: pi/push.sh <commit> | --rollback" >&2
	exit 2
fi
[ -f "${key}" ] || die "Lars's key ${key} is missing"
command -v rsync >/dev/null || die "rsync is missing: sudo apt install rsync"

ssh_opts=(-i "${key}" -o IdentitiesOnly=yes -o BatchMode=yes)
# The arguments are meant to expand here: they are the command to run on the Pi.
# shellcheck disable=SC2029
pi_ssh() { ssh "${ssh_opts[@]}" "${target}" "$@"; }
pi_remote() { pi_ssh sudo bash -s -- "$@" <"${repo}/pi/push-remote.sh"; }

if [ "$1" = "--rollback" ]; then
	pi_remote rollback
	exit
fi

commit=$(git -C "${repo}" rev-parse --verify --quiet "$1^{commit}") || die "$1 is not a commit"
describe=$(git -C "${repo}" describe --match 'v[0-9]*' --always "${commit}")

# Fail before touching anything if the Pi can't be reached.
pi_ssh true || die "can't reach ${target}: is the laptop on Lars's Wi-Fi?"

# 1. A copy of the kept data, named by the date and the version being
# pushed. Never into a folder that exists: a copy taken after something went
# wrong doesn't replace the good one before it.
copy=${copies}/$(date +%Y-%m-%d)-${describe}
n=1
while [ -e "${copy}" ]; do
	n=$((n + 1))
	copy=${copies}/$(date +%Y-%m-%d)-${describe}-${n}
done
mkdir -p "${copy}"
chmod 700 "${copies}" "${copy}"

# The keep lists come from the release that is live, which owns the data.
# shellcheck disable=SC2016 # the script is meant to run on the Pi
keep_lines=$(pi_ssh 'for f in /opt/lars/current/files/*/keep; do
	[ -e "$f" ] || continue
	p=$(basename "$(dirname "$f")")
	sed -e "s/#.*//" -e "/^[[:space:]]*\$/d" "$f" | while read -r path; do printf "%s %s\n" "$p" "$path"; done
done') || die "couldn't read the keep files on the Pi"
while read -r program path; do
	[ -n "${program}" ] || continue
	case "${path}" in
	/var/lib/?*) ;;
	*) die "${program}: keep path ${path} is not under /var/lib/" ;;
	esac
	case "${path}" in *..*) die "${program}: keep path ${path} has .." ;; esac
	mkdir -p "${copy}/${program}"
	rsync -aR -e "ssh ${ssh_opts[*]}" --rsync-path="sudo rsync" \
		"${target}:${path}" "${copy}/${program}/" ||
		die "couldn't copy ${path} of ${program}; nothing was pushed"
done <<<"${keep_lines}"
echo "push.sh: data copy in ${copy}"

# 2. Assemble the commit and copy it over.
work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
"${repo}/pi/assemble.sh" "${commit}" "${work}/release"
incoming=/opt/lars/releases/.incoming-${commit}
pi_ssh "sudo mkdir -p /opt/lars/releases && sudo rm -rf '${incoming}'"
rsync -a -e "ssh ${ssh_opts[*]}" --rsync-path="sudo rsync" \
	"${work}/release/" "${target}:${incoming}/"

# 3. Links, swap, reload, restart.
pi_remote activate "${commit}"
echo "push.sh: check with: ssh ${target} cat /etc/lars-image /opt/lars/current/RELEASE"
