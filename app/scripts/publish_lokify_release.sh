#!/usr/bin/env bash
# Publish a previously signed universal APK. The signing key is never uploaded.
set -euo pipefail
repo=rineostorein-max/Lokify-Android
certificate=112df611c3dc850755feae5ecb02e5a2a43daaf9391b15922a552801ceab90a0
if [[ $# != 4 ]]; then
  echo "Usage: $0 VERSION APK CORRESPONDING_SOURCE_ZIP RELEASE_NOTES" >&2
  exit 2
fi
version=$1
apk=$2
source=$3
notes=$4
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
test -s "$source" && test -s "$notes"
BT="${ANDROID_BUILD_TOOLS:?Point ANDROID_BUILD_TOOLS to your Android build-tools directory}"
tag="v$version"
"$BT/apksigner" verify --print-certs "$apk" | grep -Fx "Signer #1 certificate SHA-256 digest: $certificate"
"$BT/zipalign" -c -P 16 4 "$apk"
metadata=$("$BT/aapt2" dump badging "$apk")
grep -F "name='com.lokify.music.v12'" <<<"$metadata" | grep -F "versionName='$version'"
localCode=$(sed -n "s/^package: .*versionCode='\([0-9]*\)'.*/\1/p" <<<"$metadata")
[[ $localCode =~ ^[0-9]+$ ]] && (( localCode >= 198 ))
# Require a source tag already present on GitHub, matching the APK and archive.
git diff --exit-code --quiet HEAD "$tag"
git ls-remote --exit-code "https://github.com/$repo.git" "refs/tags/$tag" >/dev/null
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$apk" "$tmp/Lokify.apk"
cp "$source" "$tmp/Lokify-source.zip"
# A missing latest release is expected on initial setup, not on later updates.
latest=$(gh release list --repo "$repo" --limit 100 --json tagName,isLatest --jq '.[] | select(.isLatest).tagName')
if [[ -n $latest ]]; then
  [[ $latest =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
  [[ $tag != "$latest" && $(printf '%s\n' "$tag" "$latest" | sort -V | tail -n 1) == "$tag" ]]
  gh release download "$latest" --repo "$repo" --pattern Lokify.apk --output "$tmp/previous.apk"
  previousMetadata=$("$BT/aapt2" dump badging "$tmp/previous.apk")
  previousCode=$(sed -n "s/^package: .*versionCode='\([0-9]*\)'.*/\1/p" <<<"$previousMetadata")
  [[ $previousCode =~ ^[0-9]+$ ]] && (( localCode > previousCode ))
fi
gh release create "$tag" "$tmp/Lokify.apk" "$tmp/Lokify-source.zip" \
  --repo "$repo" --verify-tag --draft --title "Lokify $version" --notes-file "$notes"
gh release edit "$tag" --repo "$repo" --draft=false --latest
