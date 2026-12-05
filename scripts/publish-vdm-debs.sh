#!/usr/bin/env bash
# Publish the tested release assets to Gitea and keep the anonymous downloads for attestation.
set +x
set -euo pipefail
umask 077

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}
[[ $# == 4 ]] || fail "Usage: $0 PACKAGE vX.Y.Z ASSET_DIR VERIFIED_DIR"
package=$1
tag=$2
assets=$3
verified=$4
version=${tag#v}
: "${VDM_PACKAGES_URL:?Set the Gitea HTTPS origin}"
origin=${VDM_PACKAGES_URL%/}
owner=${GITHUB_REPOSITORY_OWNER:?}
[[ $package =~ ^[a-z0-9][a-z0-9.+-]+$ && $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Expected a Debian package name and stable release tag."
[[ $origin =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ && $owner =~ ^[A-Za-z0-9_-]+$ ]] || fail "Expected an HTTPS origin and a GitHub organization name."
: "${VDM_PACKAGES_USER:?Set the Gitea publishing username}" "${VDM_PACKAGES_TOKEN:?Set the Gitea package write token}"

root_url="$origin/api/packages/$owner/debian"
suites=(noble resolute)
releases=(24.04 26.04)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
curl_options=(--silent --show-error --proto '=https' --connect-timeout 15 --max-time 120)

# Check BOTH variants and their release manifests before making a registry change.
for release in "${releases[@]}"; do
    name="${package}_${version}_ubuntu${release}_amd64.deb"
    deb="$assets/$name"
    [[ -f $deb && ! -L $deb ]] || fail "Missing release asset: $name"
    [[ $(dpkg-deb -f "$deb" Package) == "$package" &&
    $(dpkg-deb -f "$deb" Version) == "$version" &&
    $(dpkg-deb -f "$deb" Architecture) == amd64 ]] || fail "Unexpected package metadata: $name"
    (cd -- "$assets" && sha256sum -- "$name") >"$temp/checksum"
    cmp -s "$temp/checksum" "$assets/SHA256SUMS-ubuntu$release" || fail "Release checksum mismatch: $name"
done

# Reading the same URL as APT also works when public storage redirects downloads.
download() {
    curl --disable "${curl_options[@]}" --location --proto-redir '=https' \
        --output "$temp/public.deb" --write-out '%{http_code}' "$1"
}

mkdir -p -- "$verified"
for i in "${!suites[@]}"; do
    suite=${suites[$i]}
    name="${package}_${version}_ubuntu${releases[$i]}_amd64.deb"
    pool="$root_url/pool/$suite/main"
    url="$pool/${package}_${version}_amd64.deb"
    status=$(download "$url") || fail "Anonymous registry lookup failed: $url"
    case $status in
        200) ;;
        404)
            # Gitea creates a file once. A concurrent upload can return 409 and a
            # disconnected writer may have succeeded. Reconcile using public bytes.
            upload_status=$(curl --disable "${curl_options[@]}" \
                --user "$VDM_PACKAGES_USER:$VDM_PACKAGES_TOKEN" \
                --upload-file "$assets/$name" --output /dev/null --write-out '%{http_code}' \
                "$pool/upload") || upload_status=000
            case $upload_status in
                201 | 409 | 000 | 5??) ;;
                *) fail "Upload failed for $suite/$name (HTTP $upload_status)." ;;
            esac
            for delay in 0 1 2 4; do
                if ((delay)); then sleep "$delay"; fi
                status=$(download "$url") || status=000
                case $status in
                    200) break ;;
                    404 | 000 | 5??) ;;
                    *) fail "Anonymous download failed: $url (HTTP $status)." ;;
                esac
            done
            [[ $status == 200 ]] || fail "Could not verify $suite/$name (upload HTTP $upload_status, download HTTP $status). Re-run the failed job to resume."
            ;;
        *) fail "Anonymous lookup failed: $url (HTTP $status)." ;;
    esac
    cmp -s "$assets/$name" "$temp/public.deb" || fail "Registry bytes conflict with release: $url. The existing package was retained."
    mv -- "$temp/public.deb" "$verified/$name"
    digest=$(sha256sum -- "$verified/$name")
    printf '%s  %s\n' "${digest%% *}" "$url"
    if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
        printf -- '- %s amd64 · [%s](%s) · SHA-256 %s\n' "$suite" "$name" "$url" "${digest%% *}" >>"$GITHUB_STEP_SUMMARY"
    fi
done

if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
    printf '\nRelease %s · Commit %s · [Workflow run](%s/%s/actions/runs/%s)\n' \
        "$tag" "${GITHUB_SHA:?}" "${GITHUB_SERVER_URL:?}" "${GITHUB_REPOSITORY:?}" "${GITHUB_RUN_ID:?}" >>"$GITHUB_STEP_SUMMARY"
fi
