#!/bin/bash
set -euo pipefail
app=${1:?app path required}
zip=${2:?absolute output ZIP required}
if [[ -n "${APPLE_P12_BASE64:-}${APPLE_P12_PASSWORD:-}${APPLE_KEY_ID:-}${APPLE_ISSUER_ID:-}${APPLE_KEY_BASE64:-}" ]]; then
  : "${APPLE_P12_BASE64:?}" "${APPLE_P12_PASSWORD:?}" "${APPLE_KEY_ID:?}" "${APPLE_ISSUER_ID:?}" "${APPLE_KEY_BASE64:?}"
  umask 077
  work=$(mktemp -d)
  chain="$work/signing.keychain-db"
  trap 'security delete-keychain "$chain" || true; rm -rf "$work"' EXIT
  printf %s "$APPLE_P12_BASE64" | base64 -D > "$work/cert.p12"
  printf %s "$APPLE_KEY_BASE64" | base64 -D > "$work/key.p8"
  password=$(openssl rand -hex 24)
  security create-keychain -p "$password" "$chain"
  security unlock-keychain -p "$password" "$chain"
  security import "$work/cert.p12" -k "$chain" -P "$APPLE_P12_PASSWORD" -T /usr/bin/codesign
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$chain" >/dev/null
  identity=$(security find-identity -v -p codesigning "$chain" | awk '/Developer ID Application:/ {print $2}')
  codesign --keychain "$chain" --force --options runtime --timestamp --sign "${identity:?Missing Developer ID Application identity}" "$app"
  ditto -c -k --keepParent "$app" "$work/submit.zip"
  xcrun notarytool submit "$work/submit.zip" --key "$work/key.p8" --key-id "$APPLE_KEY_ID" --issuer "$APPLE_ISSUER_ID" --wait
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
else
  echo "::notice::Ad-hoc signature only. This build is not notarized."
fi
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$zip"
