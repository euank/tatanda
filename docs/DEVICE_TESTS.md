# Device validation (pending)

- Build with iOS 27.2+ SDK; verify the Record Close and Record Open actions appear in Shortcuts and do not foreground Tatanda.
- Configure one Run Immediately automation per direction. Verify a physical open/close produces exactly two timestamped records (32 bytes), with one added fold.
- Repeat while Tatanda is foregrounded, backgrounded, force-quit, and while the phone is locked. Unlock once after reboot; verify errors before first unlock do not report false success.
- Rapidly open/close several times and compare event counts to actual movement. Check delivery order and timestamp delay. Test partial-open behavior to establish the system trigger's physical definition of open.
- Manually run only Record Close several times: each invocation must remain recorded even without corresponding opens.
- Open the dashboard repeatedly without folding: counts must not change. New events while viewing should offer Refresh, with no history scan until requested.
- Verify Recent events starts collapsed; tap to expand and collapse the list and timestamp explanation. Check the disclosure with VoiceOver and with empty history.
- Verify the heading reads Fold stats. The main setup prompt should appear for empty history or only one event type, and disappear after refresh once both types have been recorded, even if one type is absent from the last 20 events. Setup must remain reachable from More, including after a read failure.
- Verify Export all data is the final section below Recent events, including when expanded, and remains accessible with empty history or a read failure.
- Verify Average folds per day shows “—” with no past history, includes zero-fold days, excludes today, and is unchanged when paging the chart. Check the four metric cards with large Dynamic Type and VoiceOver.
- Test empty history, large history, all three chart periods, earlier/later pages, midnight, time-zone changes, large Dynamic Type, VoiceOver, dark mode, and both displays.
- Tap Export all data and save the CSV to Files; verify every event is included regardless of chart period, including more than 20 events and duplicates. Test empty history, cancellation, repeated exports, VoiceOver, and sharing on both displays. Confirm corrupt history shows an export error and no share sheet.
- Check write errors with unavailable storage, partial-tail recovery, and corrupt records. Never overwrite valid history as error recovery.
- Profile Release with Instruments Energy Log and file activity. Verify no polling/background keepalive and fixed-size appends even with a large log. Measure sync cost and automation startup cost.

Personal automations are controlled by the user and OS. Simulator tests alone cannot establish real-device background delivery reliability.
