#!/usr/bin/env bash
# Carries Lars's kept data from the old card to the new one at a reflash,
# and sets the new card's clock. Runs in WSL, over SSH with Lars's key.
#
#   pi/swap.sh pull                 on the running card, before the swap
#   pi/swap.sh restore [<copy>]     on the new card, after it has booted
#
# pull stops each program that has a `keep` file (the units its `restart`
# file names, and they stay stopped for the swap) and copies its `keep` files
# to the laptop. A program with no `keep` file is left alone.
#
# restore sets the Pi's clock from the laptop, stops those programs, copies
# their files back, gives them to each program's user and starts them again.
# <copy> is a pull's folder, or a push.sh data copy (the same layout), for a
# dead card. Without it, restore takes the newest folder in LARS_DATA_COPIES.
# A program counts only if the new card has a `keep` file for it and the copy
# has a folder for it. Zigbee2MQTT's configuration.yaml is never in a `keep`
# file: it comes with the image.
#
# Both cards answer at 192.168.1.160 during a swap, so the Pi is reached by
# its hostname, not its address. Both have the same SSH host key.
#
# Settings, from the environment:
#   LARS_HOST         the Pi (default lars.local)
#   LARS_USER         its login (default pi)
#   LARS_KEY          Lars's private key (default ~/.ssh/lars_ed25519)
#   LARS_DATA_COPIES  where the copies go (default ~/lars-data-copies), the
#                     same as push.sh's. They hold Zigbee2MQTT's network key:
#                     keep them outside the repo and outside synced folders.
set -euo pipefail

host=${LARS_HOST:-lars.local}
user=${LARS_USER:-pi}
key=${LARS_KEY:-${HOME}/.ssh/lars_ed25519}
copies=${LARS_DATA_COPIES:-${HOME}/lars-data-copies}
target="${user}@${host}"

die() {
	echo "swap.sh: $*" >&2
	exit 1
}

usage() {
	echo "usage: pi/swap.sh pull | restore [<copy folder>]" >&2
	exit 2
}

[ $# -ge 1 ] || usage
mode=$1
case "${mode}" in
pull) [ $# -eq 1 ] || usage ;;
restore) [ $# -le 2 ] || usage ;;
*) usage ;;
esac
[ -f "${key}" ] || die "Lars's key ${key} is missing"
command -v rsync >/dev/null || die "rsync is missing: sudo apt install rsync"

ssh_opts=(-i "${key}" -o IdentitiesOnly=yes -o BatchMode=yes)
# The arguments are meant to expand here: they are the command to run on the Pi.
# shellcheck disable=SC2029
pi_ssh() { ssh -n "${ssh_opts[@]}" "${target}" "$@"; }

pi_ssh true || die "can't reach ${target}: is the laptop on Lars's Wi-Fi, and is it the right card?"

# What the card in the Pi keeps: "keep <program> <path>" and
# "restart <program> <unit>" lines, from the release that is live.
# shellcheck disable=SC2016 # the script is meant to run on the Pi
lists=$(pi_ssh 'for d in /opt/lars/current/files/*/; do
	p=$(basename "$d")
	[ -e "$d/keep" ] || continue
	sed -e "s/#.*//" -e "/^[[:space:]]*\$/d" "$d/keep" | while read -r x; do printf "keep %s %s\n" "$p" "$x"; done
	[ -e "$d/restart" ] || continue
	sed -e "s/#.*//" -e "/^[[:space:]]*\$/d" "$d/restart" | while read -r x; do printf "restart %s %s\n" "$p" "$x"; done
done') || die "couldn't read the keep files on the Pi"

# The programs that keep data, one per line.
programs=$(awk '$1 == "keep" { print $2 }' <<<"${lists}" | sort -u)

keep_paths() { awk -v p="$1" '$1 == "keep" && $2 == p { print $3 }' <<<"${lists}"; }
restart_units() { awk -v p="$1" '$1 == "restart" && $2 == p { print $3 }' <<<"${lists}"; }

check_path() {
	case "$2" in
	/var/lib/?*) ;;
	*) die "$1: keep path $2 is not under /var/lib/" ;;
	esac
	case "$2" in *..*) die "$1: keep path $2 has .." ;; esac
}

stop_units() {
	local unit
	while read -r unit; do
		[ -n "${unit}" ] || continue
		echo "swap.sh: stopping ${unit}"
		pi_ssh sudo systemctl stop "${unit}" || die "couldn't stop ${unit}"
	done < <(restart_units "$1")
}

if [ "${mode}" = pull ]; then
	if [ -z "${programs}" ]; then
		echo "swap.sh: no program keeps data: nothing to pull"
		exit 0
	fi
	# Never into a folder that exists.
	copy=${copies}/$(date +%Y-%m-%d)-swap
	n=1
	while [ -e "${copy}" ]; do
		n=$((n + 1))
		copy=${copies}/$(date +%Y-%m-%d)-swap-${n}
	done
	mkdir -p "${copies}" "${copy}"
	chmod 700 "${copies}" "${copy}"

	while read -r program; do
		[ -n "${program}" ] || continue
		stop_units "${program}"
		mkdir -p "${copy}/${program}"
		while read -r path; do
			check_path "${program}" "${path}"
			if ! pi_ssh sudo test -e "${path}"; then
				echo "swap.sh: ${program}: ${path} doesn't exist on the Pi, skipped" >&2
				continue
			fi
			rsync -aR -e "ssh ${ssh_opts[*]}" --rsync-path="sudo rsync" \
				"${target}:${path}" "${copy}/${program}/" ||
				die "couldn't copy ${path} of ${program}"
		done < <(keep_paths "${program}")
	done <<<"${programs}"
	echo "swap.sh: data copy in ${copy}"
	echo "swap.sh: the programs stay stopped: power the Pi off and swap the cards"
	exit 0
fi

# restore
if [ $# -eq 2 ]; then
	copy=$2
else
	copy=""
	for dir in "${copies}"/*/; do
		[ -d "${dir}" ] || continue
		if [ -z "${copy}" ] || [ "${dir}" -nt "${copy}" ]; then copy=${dir}; fi
	done
	[ -n "${copy}" ] || die "no data copy in ${copies}"
	copy=${copy%/}
fi
[ -d "${copy}" ] || die "${copy} is not a folder"
echo "swap.sh: restoring from ${copy}"

# The clock first: until now it is the image's build date. Setting it with
# date works whether or not time synchronisation is on.
pi_ssh sudo date -u -s "@$(date +%s)" >/dev/null || die "couldn't set the Pi's clock"
echo "swap.sh: the Pi's clock is now $(pi_ssh date -u) "

restored=0
while read -r program; do
	[ -n "${program}" ] || continue
	if [ ! -d "${copy}/${program}" ]; then
		echo "swap.sh: ${program}: no data in the copy, left alone" >&2
		continue
	fi
	stop_units "${program}"
	owner=""
	while read -r unit; do
		[ -n "${unit}" ] || continue
		owner=$(pi_ssh systemctl show -p User --value "${unit}")
		[ -z "${owner}" ] || break
	done < <(restart_units "${program}")
	[ -n "${owner}" ] || owner=${program}
	while read -r path; do
		check_path "${program}" "${path}"
		src=${copy}/${program}${path}
		if [ ! -e "${src}" ]; then
			echo "swap.sh: ${program}: ${path} is not in the copy, skipped" >&2
			continue
		fi
		dest=${path}
		if [ -d "${src}" ]; then
			src=${src}/
			dest=${path}/
		fi
		rsync -a --no-owner --no-group -e "ssh ${ssh_opts[*]}" --rsync-path="sudo rsync" \
			"${src}" "${target}:${dest}" ||
			die "couldn't copy ${path} of ${program} back; ${program} stays stopped"
		# "user:" gives the file to the user and the user's login group.
		pi_ssh "sudo chown -R '${owner}:' '${path}'" ||
			die "couldn't give ${path} to ${owner}; ${program} stays stopped"
	done < <(keep_paths "${program}")
	while read -r unit; do
		[ -n "${unit}" ] || continue
		echo "swap.sh: starting ${unit}"
		pi_ssh sudo systemctl start "${unit}" || die "couldn't start ${unit}"
	done < <(restart_units "${program}")
	restored=$((restored + 1))
done <<<"${programs}"
echo "swap.sh: restored ${restored} program(s)"
echo "swap.sh: check with: ssh ${target} cat /etc/lars-image /opt/lars/current/RELEASE"
