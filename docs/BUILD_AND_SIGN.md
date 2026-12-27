# Private Actions build and device signing

For installation through TestFlight, see [TestFlight setup](TESTFLIGHT.md). The development signing below is a separate USB installation path.

Repository: https://github.com/euank/tatanda (private).

`Build Tatanda` uses the `xcode-27` runner and Xcode 27.2, the same build environment used by the personal KeePassium repository. Pushes to main run the Swift core tests and build an unsigned device IPA. A manual run with `sign=true` additionally signs it for registered devices.

```sh
gh workflow run build.yml -R euank/tatanda -f sign=true
gh run list -R euank/tatanda
gh run download RUN_ID -R euank/tatanda -n Tatanda-signed -D output/install
nix shell nixpkgs#ideviceinstaller -c ideviceinstaller install output/install/Tatanda.ipa
```

## Apple configuration

- Team: `92L34X9H62` (from the existing KeePassium signing setup).
- Explicit bundle ID: `com.nixek.tatanda`.
- Certificate: Apple Development, issued from Tatanda's own key/CSR.
- Provisioning: iOS App Development profile including the attached iPhone and the new certificate.
- Developer Mode must be enabled on the phone to run development-signed apps.

Provisioned on November 30, 2026: Apple Development certificate `C3B2HGPPLA` and profile `Tatanda Development CI` (`7F4MX228PS`), including the attached iPhone. Both expire November 30, 2027. The three GitHub environment secrets below are configured.

## Secrets

The private GitHub `signing` environment is restricted to the `main` branch. It needs:

- `APPLE_CERTIFICATE_P12_BASE64`: base64 of the certificate and private key in an encrypted PKCS#12 container.
- `APPLE_CERTIFICATE_PASSWORD`: its password.
- `APPLE_PROFILE_BASE64`: base64 of the device provisioning profile.

Signing happens in a separate job with a temporary keychain. Only that job receives these secrets. The workflow checks the profile's app identifier, team, expiration, and device list, and verifies the resulting signature. Build artifacts are retained for seven days. Do not commit certificates, profiles, private keys, passwords, or browser session data.

Local signing material is kept outside the checkout under `~/.local/share/tatanda/signing`, with restricted file permissions. Back it up securely if needed. Renew the certificate/profile before expiration; development signing is not permanent App Store/AltStore distribution.

## First verified installation

[Signed Actions run 46351151298](https://github.com/euank/tatanda/actions/runs/46351151298) passed tests, built the device app, signed it, and verified its signature. The resulting IPA was installed successfully over USB on the paired iPhone running iOS 27.2.1 on November 30, 2026. Developer Mode was already enabled. Physical fold automation testing remains a separate on-device check.

## Export-enabled update

[Signed Actions run 52111902687](https://github.com/euank/tatanda/actions/runs/52111902687) built commit `c98bf99` and installed version `1.0 (10)` over the existing development build `1.0 (4)` on December 27, 2026 using `ideviceinstaller upgrade`. The device reported `InstallComplete`, and querying the installed app confirmed build `10`. This build includes CSV export and the new default/dark icon. No uninstall was performed. Confirm history in the dashboard and save an export before replacing it with TestFlight build `1.0 (3.1)`.
