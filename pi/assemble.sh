#!/usr/bin/env bash
# Gathers one commit's Pi files into a release folder.
#
#   pi/assemble.sh <commit> <release-folder>
#
# The folder must not exist yet. It gets the commit's pi/files/ as files/,
# protocol/contract.json as contract.json, and a RELEASE file with the
# commit and its describe. build.sh and push.sh both use it, so an image
# holds exactly what a push of the same commit would. Only committed files
# go in: the commit is exported with git archive.
set -euo pipefail

if [ $# -ne 2 ]; then
	echo "usage: pi/assemble.sh <commit> <release-folder>" >&2
	exit 2
fi

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
commit=$(git -C "${repo}" rev-parse --verify --quiet "$1^{commit}") || {
	echo "assemble.sh: $1 is not a commit" >&2
	exit 1
}
dest=$2
if [ -e "${dest}" ]; then
	echo "assemble.sh: ${dest} already exists" >&2
	exit 1
fi

describe=$(git -C "${repo}" describe --match 'v[0-9]*' --always "${commit}")

export_dir=$(mktemp -d)
trap 'rm -rf "${export_dir}"' EXIT
git -C "${repo}" archive "${commit}" | tar -x -C "${export_dir}"

mkdir -p "${dest}"
cp -a "${export_dir}/pi/files" "${dest}/files"
rm -f "${dest}/files/.gitkeep"
cp "${export_dir}/protocol/contract.json" "${dest}/contract.json"

# The Dashboard, the pin service and lars-backlight add their lines here,
# in their own tickets.

printf 'commit=%s\ndescribe=%s\n' "${commit}" "${describe}" >"${dest}/RELEASE"
