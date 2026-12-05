#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

[[ $# == 3 ]] || { echo "Usage: $0 VERSION UBUNTU_VERSION OUTPUT_DIR" >&2; exit 2; }
version=$1
ubuntu=$2
output=$3
[[ $ubuntu == 24.04 || $ubuntu == 26.04 ]]
case "$version" in
    0~vdm-baseline | 0~vdm-next) ;;
    *)
        [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
        [[ $version == "$(sed -nE "s/^(_VERSION|PROGRAM_VERSION|VERSION)=['\"]([0-9]+\.[0-9]+\.[0-9]+)['\"]$/\2/p" src/octojoom)" ]] || {
            echo 'The package version must match the application version.' >&2
            exit 2
        }
        ;;
esac

export SOURCE_DATE_EPOCH
SOURCE_DATE_EPOCH=$(git log -1 --format=%ct)
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
chmod 0755 "$stage"
install -d "$stage/DEBIAN" "$stage/usr/bin" "$stage/usr/share/doc/octojoom"
install -m 0644 LICENSE "$stage/usr/share/doc/octojoom/copyright"
install -m 0755 src/octojoom "$stage/usr/bin/octojoom"

cat >"$stage/DEBIAN/control" <<EOF
Package: octojoom
Version: $version
Architecture: amd64
Maintainer: OctoLeo <5607939+Llewellynvdm@users.noreply.github.com>
Section: utils
Priority: optional
Depends: bash, ca-certificates, curl, whiptail, gawk, rsync, iproute2, acl, jq, openssh-client, tar, gzip, sudo, docker-ce | docker.io | moby-engine, docker-compose-plugin | docker-compose-v2 | moby-compose
Homepage: https://github.com/octoleo/octojoom
Description: Deploy and manage Joomla sites on Docker
EOF

mkdir -p -- "$output"
name="octojoom_${version}_ubuntu${ubuntu}_amd64.deb"
dpkg-deb --root-owner-group -Zgzip --build "$stage" "$output/$name"
(cd -- "$output" && sha256sum -- "$name" >"SHA256SUMS-ubuntu$ubuntu")
