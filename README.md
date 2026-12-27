# Tatanda

**Note: This is a vibecoded slop app**

A native Swift app for counting iPhone Duo folds using Shortcuts automations. Each close counts as one fold; both opens and closes retain timestamps. The dashboard displays today's folds, lifetime folds and opens, recent events, and daily/weekly/monthly charts with earlier/later navigation.

**Average folds per day** divides folds before today by the number of local calendar days from the earliest recorded event (open or close) through yesterday. Days with zero folds count toward the average; today and future-dated events do not. It shows “—” until there is a past day of history, then displays one decimal place. This uses all history, independently of the chart period, and cannot distinguish days without folding from gaps caused by disabled automations.

## Install with TestFlight

The TestFlight distribution workflow and one-time Apple/GitHub setup are documented in [TestFlight setup](docs/TESTFLIGHT.md). Once configured, install and update through Apple’s TestFlight app.

## Build

Open `Tatanda.xcodeproj` with Xcode and the iOS 27.2 SDK (or newer). Select the Tatanda scheme, select your signing team for `com.nixek.tatanda`, and run on iPhone Duo. The app has no external package dependencies; FoldCore is the local Swift package.

```sh
xcodebuild -project Tatanda.xcodeproj -scheme Tatanda \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
swift test
```

The core can also be tested on Linux:

```sh
docker run --rm -v "$PWD:/work" -w /work swift:6.2 swift test
```

## App icon

`logo.svg` is the icon source. The default/light appearance preserves its pink-and-white artwork on black. The dark appearance uses the same artwork with a transparent background so iOS supplies the dark background. Both are exported at 1024×1024 and registered in `AppIcon.appiconset`.

After changing the SVG, regenerate the committed PNG assets with CairoSVG and Pillow installed:

```sh
python3 scripts/generate-app-icons.py
# Or, with Nix:
nix-shell -p 'python3.withPackages (ps: [ ps.cairosvg ps.pillow ])' --run 'python3 scripts/generate-app-icons.py'
```

## Enable counting

Open the app once, then follow **Set up automatic counting**:

1. In Shortcuts, create an **Opened or Closed** personal automation for **When iPhone is Closed**. Choose **Run Immediately**, add Tatanda → **Record Close**, and save.
2. Create another for **When iPhone is Opened**, using **Record Open**.
3. Leave Tatanda, open and close the device, then return and verify both timestamps. Repeat while locked. Create only one automation per direction.

The trigger is reported to require iOS 27.2+. Depending on the Shortcuts UI, use + → Edit → Search → Automation to find it. This setup is user-controlled; the app cannot create personal automations automatically.

The dashboard setup prompt disappears after the history contains at least one open and one close. This is a heuristic, not a check of the Shortcuts configuration; manually running the actions also counts. Setup instructions remain available from the **More** toolbar menu. Refresh after recording to update the prompt.

## Export all data

Tap **Export all data** at the bottom of the dashboard, then choose **Save to Files** or another destination in the share sheet. The UTF-8 CSV includes every recorded open and close, regardless of the selected chart period, in recording order. Duplicate events are preserved. Empty history exports just the header.

The version 1 format has two columns: `state` (`open` or `closed`) and `timestamp_unix_seconds` (UTC seconds since 1970-01-01, including fractional seconds at the stored precision). Import it as comma-separated data in a spreadsheet or parse the timestamp as a Double in a script. All dashboard counts can be reconstructed from these events. Tatanda does not currently have an in-app import button.

Export streams the log to a temporary file off the main actor, with constant memory use. Recording and export are serialized, so the file is a consistent snapshot; later events appear in the next export. A corrupt record fails the export instead of sharing incomplete history.

## Storage and power

Each action constructs a small store, seeks to the end, appends **16 bytes**, and syncs. It never reads old records or saves a growing array. One million events occupy 16 MB (decimal), excluding filesystem overhead. The OS and flash controller may write blocks and metadata larger than 16 bytes; the guarantee is fixed application record size and no history-dependent write amplification, not exactly 16 physical bytes written.

Record layout: magic `TF` (2 bytes), version `1` (1), state (1; closed=0/open=1), UTC Unix seconds as IEEE-754 Double bits (8, little endian), FNV-1a checksum of the first 12 bytes (4, little endian). The checksum detects accidental corruption; it is not cryptographic authentication.

The shared actor serializes operations within the app process, including concurrent intents. Do not move recording into an extension or another process without adding cross-process locking. A failed append is truncated back to its previous length. An incomplete tail is discarded at next open. Full-record corruption produces a dashboard error and is not silently erased. Each event is synced for durability; sudden power loss remains subject to filesystem guarantees.

History lives in Application Support/Tatanda/events-v1.bin. iOS protection permits access after the first device unlock following reboot. There is no network access, analytics, or location access; normal OS backups may include the file. No continuous background mode or sensor polling is required. Actual energy use still needs measurement on hardware.

History is local and does not sync between devices, but it is not excluded from system backups. A migration or backup restore that includes Tatanda's app data can carry the history to a new device. A fresh installation without restored app data starts empty. Keep a CSV export before switching devices, and verify both Shortcuts automations on the new device. See [Apple's file storage guidance](https://developer.apple.com/documentation/foundation/using-the-file-system-effectively).

Opening or refreshing the dashboard, or explicitly exporting, scans the log off the main actor. Scanning is O(events), memory is O(days), with the last 20 events retained for display. A recording action marks the visible dashboard stale; it does not scan history. Counts use the current local calendar/time zone at refresh; week boundaries follow that calendar. Lifetime means all recorded history since setup.

## Accuracy and validation limits

Each action invocation is an event, including manually invoking an action. Duplicate automations create duplicate entries. There is deliberately no live-sensor counting or inferred catch-up to collide with delayed automations. Missing/disabled automations leave gaps; timestamps describe action execution, which may lag physical movement. The app cannot retrieve folds from before setup.

The Swift core passes tests on Linux and macOS. GitHub Actions has successfully built the iPhone app using Xcode 27.2. Shortcuts discovery and delivery, on-device UI behavior, and battery use still need validation on iPhone Duo.

See [implementation plan](docs/PLAN.md) and [device test checklist](docs/DEVICE_TESTS.md).

For the private GitHub Actions pipeline and direct device installation, see [Build and signing](docs/BUILD_AND_SIGN.md).
