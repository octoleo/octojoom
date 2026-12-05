#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Register the shared, signed VDM Ubuntu feed for this organization.
set -euo pipefail

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}
((EUID == 0)) || fail 'Run this script as root.'
source /etc/os-release
[[ ${ID:-} == ubuntu && $(dpkg --print-architecture) == amd64 ]] || fail 'Ubuntu amd64 is required.'
case "${VERSION_ID:-}/${VERSION_CODENAME:-}" in
    24.04/noble | 26.04/resolute) suite=$VERSION_CODENAME ;;
    *) fail 'Supported Ubuntu releases are 24.04 (noble) and 26.04 (resolute).' ;;
esac

origin=${VDM_PACKAGES_URL:-https://get.vastdevelopmentmethod.com}
origin=${origin%/}
owner=${GITHUB_REPOSITORY_OWNER:-octoleo}
owner=${owner,,}
[[ $origin =~ ^https://[a-zA-Z0-9.-]+(:[0-9]+)?$ ]] || fail 'VDM_PACKAGES_URL must be an HTTPS origin.'
[[ $owner =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || fail 'Invalid package owner.'
feed="$origin/api/packages/$owner/debian"
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
expected=$(<"$root/.github/vdm-apt-fingerprint")
[[ $expected =~ ^[0-9A-F]{40}$ ]] || fail 'Invalid signing-key fingerprint in the checkout.'

work=$(mktemp -d)
key_temp=
source_temp=
cleanup() {
    rm -rf -- "$work"
    if [[ -n $key_temp ]]; then rm -f -- "$key_temp"; fi
    if [[ -n $source_temp ]]; then rm -f -- "$source_temp"; fi
}
trap cleanup EXIT
curl --disable --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --connect-timeout 10 --max-time 60 --retry 2 --output "$work/key" "$feed/repository.key"

# Use an isolated keyring and compare every primary key in the response.
# Export only the reviewed certificate to the keyring that APT will read.
gpg_cmd=(gpg --no-options --batch --homedir "$work" --no-default-keyring --keyring "$work/registry.gpg")
"${gpg_cmd[@]}" --output "$work/registry.gpg" --dearmor "$work/key"
actual=$("${gpg_cmd[@]}" --with-colons --list-keys | awk -F: '$1 == "pub" { primary = 1 } $1 == "fpr" && primary { print $10; primary = 0 }')
[[ $actual == "$expected" ]] || fail "Registry signing key differs from the reviewed fingerprint $expected."

keyring="/etc/apt/keyrings/vdm-$owner.gpg"
source_file="/etc/apt/sources.list.d/vdm-$owner.sources"
install -d -m 0755 /etc/apt/keyrings /etc/apt/sources.list.d
key_temp=$(mktemp "/etc/apt/keyrings/.vdm-$owner.XXXXXXXX")
source_temp=$(mktemp "/etc/apt/sources.list.d/.vdm-$owner.XXXXXXXX")
"${gpg_cmd[@]}" --export "$expected" >"$key_temp"
[[ -s $key_temp ]] || fail 'Exported signing key was empty.'
cat >"$source_temp" <<EOF
Types: deb
URIs: $feed
Suites: $suite
Components: main
Architectures: amd64
Signed-By: $keyring
EOF
chmod 0644 "$key_temp" "$source_temp"
mv -fT -- "$key_temp" "$keyring"
mv -fT -- "$source_temp" "$source_file"
printf 'Registered %s (%s, amd64) with signing key %s.\n' "$feed" "$suite" "$expected"
