#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${RUNNER_TEMP:?}"
: "${APPLE_DISTRIBUTION_P12_BASE64:?Missing Apple Distribution certificate}"
: "${APPLE_DISTRIBUTION_PASSWORD:?Missing certificate password}"
: "${APPLE_APP_STORE_PROFILE_BASE64:?Missing App Store provisioning profile}"
: "${APP_STORE_CONNECT_KEY_ID:?Missing API key ID}"
: "${APP_STORE_CONNECT_ISSUER_ID:?Missing API issuer ID}"
: "${APP_STORE_CONNECT_PRIVATE_KEY_BASE64:?Missing API private key}"
[[ "$APP_STORE_CONNECT_KEY_ID" =~ ^[A-Za-z0-9]+$ ]]
work_dir="$(mktemp -d "$RUNNER_TEMP/testflight.XXXXXX")"
export TESTFLIGHT_WORK_DIR="$work_dir"
keychain_path="$work_dir/signing.keychain-db"
keychain_password="$(openssl rand -hex 32)"
profile_path=""
original_keychains=()
while IFS= read -r entry; do
  entry="${entry#*\"}"
  original_keychains+=("${entry%\"*}")
done < <(security list-keychains -d user)
cleanup() {
  security list-keychains -d user -s "${original_keychains[@]}" >/dev/null 2>&1 || true
  security delete-keychain "$keychain_path" >/dev/null 2>&1 || true
  if [[ -n "$profile_path" ]]; then rm -f "$profile_path"; fi
  rm -rf "$work_dir"
}
trap cleanup EXIT
python3 - <<'PY'
import base64, os, pathlib
p = pathlib.Path(os.environ['TESTFLIGHT_WORK_DIR'])
for env, name in [
    ('APPLE_DISTRIBUTION_P12_BASE64', 'distribution.p12'),
    ('APPLE_APP_STORE_PROFILE_BASE64', 'profile.mobileprovision'),
    ('APP_STORE_CONNECT_PRIVATE_KEY_BASE64', 'AuthKey_' + os.environ['APP_STORE_CONNECT_KEY_ID'] + '.p8'),
]:
    (p / name).write_bytes(base64.b64decode(os.environ[env], validate=True))
PY
security cms -D -i "$work_dir/profile.mobileprovision" -o "$work_dir/profile.plist"
python3 - <<'PY'
import datetime, os, pathlib, plistlib
p = pathlib.Path(os.environ['TESTFLIGHT_WORK_DIR'])
profile = plistlib.loads((p / 'profile.plist').read_bytes())
e = profile['Entitlements']
assert profile['ExpirationDate'] > datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None), 'Expired profile'
assert not profile.get('ProvisionedDevices'), 'App Store profile required, not development/ad hoc'
assert not profile.get('ProvisionsAllDevices'), 'Enterprise profile is not supported'
assert not e.get('get-task-allow'), 'Distribution profile required'
assert e.get('beta-reports-active'), 'TestFlight entitlement missing'
assert e['application-identifier'] == '92L34X9H62.com.nixek.tatanda', 'Wrong app/team'
assert profile['TeamIdentifier'] == ['92L34X9H62'], 'Wrong team'
(p / 'ExportOptions.plist').write_bytes(plistlib.dumps({
    'method': 'app-store-connect', 'destination': 'export',
    'teamID': '92L34X9H62', 'signingStyle': 'manual',
    'signingCertificate': 'Apple Distribution',
    'provisioningProfiles': {'com.nixek.tatanda': profile['UUID']},
    'manageAppVersionAndBuildNumber': False,
    'stripSwiftSymbols': True, 'uploadSymbols': True,
}))
PY
security create-keychain -p "$keychain_password" "$keychain_path"
security set-keychain-settings -lut 3600 "$keychain_path"
security unlock-keychain -p "$keychain_password" "$keychain_path"
security import "$work_dir/distribution.p12" -k "$keychain_path" \
  -P "$APPLE_DISTRIBUTION_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$keychain_path" >/dev/null
security list-keychains -d user -s "$keychain_path" "${original_keychains[@]}"
profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profile_dir"
profile_path="$profile_dir/tatanda-ci-$(basename "$work_dir").mobileprovision"
cp "$work_dir/profile.mobileprovision" "$profile_path"
xcodebuild -exportArchive -archivePath "$RUNNER_TEMP/Tatanda.xcarchive" \
  -exportPath "$work_dir/export" -exportOptionsPlist "$work_dir/ExportOptions.plist" \
  OTHER_CODE_SIGN_FLAGS="--keychain $keychain_path"
export API_PRIVATE_KEYS_DIR="$work_dir"
xcrun altool --validate-app -f "$work_dir/export/Tatanda.ipa" -t ios \
  --apiKey "$APP_STORE_CONNECT_KEY_ID" --apiIssuer "$APP_STORE_CONNECT_ISSUER_ID"
xcrun altool --upload-app -f "$work_dir/export/Tatanda.ipa" -t ios \
  --apiKey "$APP_STORE_CONNECT_KEY_ID" --apiIssuer "$APP_STORE_CONNECT_ISSUER_ID"
