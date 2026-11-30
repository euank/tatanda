# Implementation plan and outcome

1. **Recording source:** Use two App Intents invoked by user-configured Shortcuts personal automations: When iPhone is Closed → Record Close; When iPhone is Opened → Record Open. Target iOS 27.2+. The user-provided Fold Counter listing revealed this route after initial research focused too narrowly on live hinge APIs.
2. **Native implementation:** Swift, SwiftUI, Swift Charts, and App Intents. No web runtime, polling, location service, sensor sampling loop, or server.
3. **Storage:** Append one versioned 16-byte timestamped event per invocation. Serialize app and intent access through a shared actor, with no intent extension. No historical read, index update, or rewritten collection per fold. Sync before reporting success, roll back failed appends, recover incomplete trailing records at startup, detect full-record corruption on scan.
4. **Dashboard:** Stream history off the main actor only when opening/refreshing. Show today and lifetime closes, lifetime opens, recent events, and paged day/week/month charts including empty buckets. Calendar grouping uses the viewing device's current time zone. New intents mark the visible dashboard as needing refresh without triggering a history scan.
5. **Validation:** Swift package tests cover fixed-size growth and prefix preservation, concurrent actions, repeated closes, reopen, partial tails, corruption, timestamp rejection, calendar periods and DST. Build and real automation delivery must still be verified in Xcode/on hardware.

## Counting contract

One invocation records one event. A close is one fold; an open is recorded separately. Repeated close actions are retained (the open automation might be missing or fail). No sensor events or inferred events are added, eliminating cross-source double counting. Users must install exactly one automation per direction. Shortcuts does not supply a stable physical-event ID here, so duplicate automation invocations cannot be distinguished from separate folds.

Timestamps are action execution times, not guaranteed physical hinge timestamps. Automations cannot be installed silently. Delivery while locked, after reboot, when force-quit, and during rapid folds requires device validation. No pre-install history or missed event reconstruction is claimed.

## Research

- [User-provided Fold Counter listing](https://apps.apple.com/jp/app/fold-counter-hinge-tracker/id6827677447?l=en-US): developer describes Shortcuts open/close triggers and iOS 27.2 requirement. This is developer-reported trigger availability; verify the actual system UI on the target phone.
- [App Intent runtime configuration](https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents): background execution mode.
- [Intent authentication policy](https://developer.apple.com/documentation/appintents/appintent/authenticationpolicy): allows execution while locked.
- [UIHingeInteraction](https://developer.apple.com/documentation/uikit/uihingeinteraction): live view-hierarchy state, not a background history feed.

The earlier foreground-only plan is superseded by the automation architecture above.
