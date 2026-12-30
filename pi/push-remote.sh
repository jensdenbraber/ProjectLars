#!/usr/bin/env bash
# The Pi's half of push.sh. push.sh sends it over SSH to `sudo bash -s`;
# it is never part of a release.
#
#   push-remote.sh activate <commit>   make releases/<commit> live
#   push-remote.sh rollback            make the previous release live
#
# activate takes releases/.incoming-<commit>, which push.sh copied over, as
# releases/<commit> unless that folder exists. It then swaps /opt/lars/current
# atomically, creates the links, reloads systemd and restarts the units
# named by the `restart` file of each pi/files/ folder that differs from the
# release that was live. Everything before the swap can fail without touching
# the live release or its links. /opt/lars/previous names the release that was
# live before the last swap, so a rollback is another activate.
#
# For a test off the Pi, LARS_PREFIX moves /opt/lars and the link paths under
# a folder, and LARS_SYSTEMCTL replaces systemctl.
set -euo pipefail

prefix=${LARS_PREFIX:-}
lars=${prefix}/opt/lars
releases=${lars}/releases
systemctl_cmd=${LARS_SYSTEMCTL:-systemctl}

die() {
	echo "push: $*" >&2
	exit 1
}

# Lines of a links or restart file, without blanks and comments.
lines() {
	sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$1"
}

activate() {
	local commit=$1 release incoming old="" program path target
	case "${commit}" in
	'' | *[!0-9a-f]*) die "not a full commit hash: ${commit}" ;;
	esac
	release=${releases}/${commit}
	incoming=${releases}/.incoming-${commit}

	if [ -d "${release}" ]; then
		rm -rf "${incoming}"
	elif [ -d "${incoming}" ]; then
		mv "${incoming}" "${release}"
	else
		die "no release ${commit} on the Pi"
	fi

	if [ -L "${lars}/current" ]; then
		old=$(basename "$(readlink "${lars}/current")")
	fi
	if [ "${old}" = "${commit}" ]; then
		echo "push: ${commit} is already live"
		return 0
	fi

	# The units to restart: those of every folder that is new or differs.
	local units=() dir
	for dir in "${release}"/files/*/; do
		program=$(basename "${dir}")
		if [ -n "${old}" ] && [ -d "${releases}/${old}/files/${program}" ] &&
			diff -rq "${releases}/${old}/files/${program}" "${dir%/}" >/dev/null; then
			continue
		fi
		[ -e "${dir}restart" ] || continue
		while read -r path; do
			units+=("${path}")
		done < <(lines "${dir}restart")
	done

	# The swap: a new link renamed over the old one is atomic.
	ln -sfn "/opt/lars/releases/${commit}" "${lars}/current.new"
	mv -T "${lars}/current.new" "${lars}/current"
	if [ -n "${old}" ]; then
		ln -sfn "/opt/lars/releases/${old}" "${lars}/previous.new"
		mv -T "${lars}/previous.new" "${lars}/previous"
	fi
	echo "push: ${commit} is live, after ${old:-nothing}"

	# Every fixed path on the Pi is a link into current; see
	# image/stage-lars/90-release/00-run.sh.
	for links in "${release}"/files/*/links; do
		[ -e "${links}" ] || continue
		program=$(basename "$(dirname "${links}")")
		while read -r path target; do
			mkdir -p "$(dirname "${prefix}${path}")"
			ln -sfn "/opt/lars/current/files/${program}/${target}" "${prefix}${path}"
		done < <(lines "${links}")
	done

	"${systemctl_cmd}" daemon-reload
	local unit failed=0
	while read -r unit; do
		[ -n "${unit}" ] || continue
		echo "push: restarting ${unit}"
		"${systemctl_cmd}" restart "${unit}" || {
			echo "push: ${unit} failed to restart" >&2
			failed=1
		}
	done < <(printf '%s\n' "${units[@]+"${units[@]}"}" | sort -u)
	return "${failed}"
}

case "${1:-}" in
activate)
	[ $# -eq 2 ] || die "usage: activate <commit>"
	activate "$2"
	;;
rollback)
	[ -L "${lars}/previous" ] || die "there is no previous release to roll back to"
	prev=$(basename "$(readlink "${lars}/previous")")
	[ -d "${releases}/${prev}" ] || die "the previous release ${prev} is gone"
	activate "${prev}"
	;;
*)
	die "usage: push-remote.sh activate <commit> | rollback"
	;;
esac
