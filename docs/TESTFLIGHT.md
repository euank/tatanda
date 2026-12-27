# Install with TestFlight

The manual **TestFlight** GitHub Actions workflow tests FoldCore, archives the app with Xcode 27.2, signs for App Store distribution, validates the IPA, and uploads it to App Store Connect. It runs only from `main`. The existing development-signing workflow remains available.

## Configured account

Configured December 27, 2026:

- App Store Connect app: [Tatanda](https://appstoreconnect.apple.com/apps/6852732841/testflight), ID `6852732841`.
- Apple Distribution certificate: `23G3T3ZPW9`, expires December 27, 2027.
- App Store profile: `Tatanda App Store CI` (`47LQ828ZA9`), expires December 27, 2027.
- Internal group: `Personal Testing`, automatic distribution enabled, account holder added as tester.
- Dedicated team API key: `Tatanda TestFlight CI`, Developer role.
- All six secrets below are configured in the GitHub `testflight` environment, restricted to `main`.
- Local credential backups are under `~/.local/share/tatanda/testflight`, outside the checkout with restricted permissions.

## One-time Apple setup

Use team `92L34X9H62` and bundle ID `com.nixek.tatanda` throughout:

1. In [App Store Connect](https://appstoreconnect.apple.com/), create an iOS app named Tatanda with the existing bundle ID, primary language English, and a unique SKU such as `tatanda`. This requires an active Apple Developer Program membership and any outstanding agreements to be accepted.
2. In [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/), create an **Apple Distribution** certificate from a CSR whose private key you retain. Export the certificate and private key as a password-protected `.p12`. The existing Apple Development certificate cannot be used for TestFlight.
3. Create an **App Store Connect** distribution provisioning profile for the bundle ID and that distribution certificate, then download it. Do not select Development or Ad Hoc.
4. In App Store Connect → Users and Access → Integrations, create a **team API key** with the Developer role (or use an existing authorized key). Retain its key ID, issuer ID, and downloaded `.p8` private key securely outside this repository.

## GitHub setup

Create a `testflight` environment in the repository settings and restrict deployments to the `main` branch. Configure these environment secrets:

| Secret | Value |
| --- | --- |
| `APPLE_DISTRIBUTION_P12_BASE64` | Base64 of the distribution certificate and private key `.p12` |
| `APPLE_DISTRIBUTION_PASSWORD` | Password protecting that `.p12` |
| `APPLE_APP_STORE_PROFILE_BASE64` | Base64 of the App Store Connect `.mobileprovision` |
| `APP_STORE_CONNECT_KEY_ID` | Team API key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | Team API issuer ID |
| `APP_STORE_CONNECT_PRIVATE_KEY_BASE64` | Base64 of the API `.p8` file |

For example, pipe a file directly into GitHub without displaying its contents:

```sh
base64 < /secure/path/distribution.p12 | tr -d '\n' | gh secret set APPLE_DISTRIBUTION_P12_BASE64 --env testflight -R euank/tatanda
```

This workflow uses the trusted `xcode-27` runner for signing as well as building. Signing secrets are supplied only to the upload step. It creates a temporary keychain, restores the original keychain search list, and removes the temporary profile, private key, exported IPA, and archive when finished. A terminated host may still need cleanup. No signed IPA is retained as a GitHub artifact.

## Upload and install

Once the workflow is on `main` and the secrets are configured:

```sh
gh workflow run testflight.yml -R euank/tatanda --ref main
gh run list -R euank/tatanda --workflow testflight.yml
```

The build number is `GITHUB_RUN_NUMBER.GITHUB_RUN_ATTEMPT`, so reruns get a new number. Upload builds in increasing run order; rerunning an older run after a newer upload may be rejected. This workflow has its own run counter, independent of development builds.

After Apple finishes processing the upload, open Tatanda → TestFlight in App Store Connect. Create an **internal testing** group, enable automatic distribution, and add your own App Store Connect account as a tester. Add the first build to the group if necessary. Install Apple's TestFlight app on the phone and accept the invitation. Subsequent uploads can arrive automatically through the group.

Internal testing is sufficient for your own installation. External testers require the external testing setup and potentially Beta App Review. TestFlight builds expire after 90 days, so upload a new build before expiration.

The app declares that it does not use non-exempt encryption. It contains no custom encryption or network functionality; review this declaration if that changes.

Before replacing the development install, export your fold history with **Export all data** and retain the CSV. There is currently no in-app import. After installing through TestFlight, verify the history and both Shortcuts automations on the phone.

## Validation status

[First upload run](https://github.com/euank/tatanda/actions/runs/52109090948) passed all 11 core tests, archived and signed the app, and passed upload validation on December 27, 2026. Apple subsequently rejected build `1.0 (1.1)` during processing with `ITMS-90626`: App Intent descriptions cannot contain “iPhone”. Both descriptions now use “device”; the in-app setup instructions retain the actual automation names.

[Build 1.0 (3.1)](https://github.com/euank/tatanda/actions/runs/52110413834), from commit `c98bf99`, uploaded successfully and completed Apple processing on December 27, 2026. App Store Connect shows it as **Testing** in `Personal Testing` with one tester and a 90-day availability period. This build includes the corrected App Intent descriptions, CSV export, and the new default/dark icon assets. The user confirmed successful installation through TestFlight and that the existing fold history remained visible after replacing the development build.

Upload success alone does not establish TestFlight availability. Confirm Apple processing and the build's availability in the internal group before reporting it ready to install.

References: [Apple upload guide](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/), [App Store profiles](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/), and [internal testers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/).
