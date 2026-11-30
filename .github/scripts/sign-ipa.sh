#!/usr/bin/env bash
set -euo pipefail
: "${APPLE_CERTIFICATE_P12_BASE64:?Missing certificate}"
: "${APPLE_CERTIFICATE_PASSWORD:?Missing certificate password}"
: "${APPLE_PROFILE_BASE64:?Missing device provisioning profile}"
work_dir="$(mktemp -d)"
keychain_path="$work_dir/signing.keychain-db"
keychain_password="$(openssl rand -hex 32)"
cleanup() {
  security delete-keychain "$keychain_path" >/dev/null 2>&1 || true
  rm -rf "$work_dir"
}
trap cleanup EXIT
export SIGNING_WORK_DIR="$work_dir"
python3 - <<'PY'
import base64, os, pathlib
p = pathlib.Path(os.environ['SIGNING_WORK_DIR'])
for env, name in [('APPLE_CERTIFICATE_P12_BASE64', 'certificate.p12'), ('APPLE_PROFILE_BASE64', 'profile.mobileprovision')]:
    (p / name).write_bytes(base64.b64decode(os.environ[env], validate=True))
PY
security create-keychain -p "$keychain_password" "$keychain_path"
security set-keychain-settings -lut 3600 "$keychain_path"
security unlock-keychain -p "$keychain_password" "$keychain_path"
security import "$work_dir/certificate.p12" -k "$keychain_path" \
  -P "$APPLE_CERTIFICATE_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$keychain_path" >/dev/null
security list-keychains -d user -s "$keychain_path"
identity="$(security find-identity -v -p codesigning "$keychain_path" | awk '/Apple Development/ {print $2; exit}')"
[[ -n "$identity" ]]
security cms -D -i "$work_dir/profile.mobileprovision" -o "$work_dir/profile.plist"
python3 - <<'PY'
import datetime, os, pathlib, plistlib
p = pathlib.Path(os.environ['SIGNING_WORK_DIR'])
profile = plistlib.loads((p / 'profile.plist').read_bytes())
assert profile['ExpirationDate'] > datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None), 'Expired profile'
assert profile.get('ProvisionedDevices'), 'Device profile required'
assert profile['Entitlements']['application-identifier'] == '92L34X9H62.com.nixek.tatanda', 'Wrong app/team'
(p / 'entitlements.plist').write_bytes(plistlib.dumps(profile['Entitlements']))
PY
ditto -x -k Tatanda-unsigned.ipa "$work_dir/unpacked"
app="$work_dir/unpacked/Payload/Tatanda.app"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" == com.nixek.tatanda ]]
cp "$work_dir/profile.mobileprovision" "$app/embedded.mobileprovision"
while IFS= read -r -d '' nested; do
  codesign --force --sign "$identity" --keychain "$keychain_path" --timestamp=none "$nested"
done < <(find "$app" -depth \( -type d -name '*.framework' -o -type f -name '*.dylib' \) -print0)
codesign --force --sign "$identity" --keychain "$keychain_path" \
  --entitlements "$work_dir/entitlements.plist" --timestamp=none "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --sequesterRsrc --keepParent "$work_dir/unpacked/Payload" Tatanda.ipa
unzip -t Tatanda.ipa >/dev/null
