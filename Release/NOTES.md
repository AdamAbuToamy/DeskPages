# DeskPages 0.8.47 Alpha

- Correct WinEvent 0x8015 (EVENT_OBJECT_CONTENTSCROLLED): validate the viewport instead of treating repeated scroll-complete notifications as a forced pixel refresh. Real scroll offsets participate in the scene fingerprint; zero-origin fingerprints stay compatible with prior disk snapshots. Content/live-region changes and file/layout changes still request verification or refresh.
- Configure the snapshot store once per initial scene instead of twice; log queued background capture intent without filenames for diagnosis.
- Avoid repositioning icons that are already within the existing verified coordinate tolerance. Restore moved icons only and retain full final position validation and rejection.
- Check whether the target's physical attributes and Explorer file/system-icon membership are already correct before issuing a full shell refresh. A stale/incomplete view retains the original refresh fallback, layout settling, final verification and durable rollback. Trace which path ran.

Local checks: real owned Win32 scrollbar offsets change scene identity; 1,200 unchanged shell/scroll hints produce no capture requests in the event/warm fixture; changed keys and content hints still request capture. Controlled layout fixture reproduces unnecessary moves before the fix, then checks no-op avoidance, selective restore and rejected-placement guards. Temporary NTFS/Explorer-adapter checks cover verified refresh skipping, stale-view/attribute fallback and propagated refresh failure.

Clean Windows validation, stress, Defender and exact payload checks are required before installation. Real user-desktop navigation, startup recapture and visual flicker require post-install measurements. Fixture results do not establish sub-50ms latency, a physical Windows reboot, hours-long endurance or elimination of visible flicker. Unsigned Alpha installer.

WinEvent definitions: https://learn.microsoft.com/en-us/windows/win32/winauto/event-constants
The verified view from layout settling is passed directly to animation confirmation, avoiding a second full settle loop. Two matching position/membership samples, final physical checks and native icon-count verification remain enforced; mixed views cannot be published.

The first host action now supplies tracked rows and the real scene context before page priming/store configuration. This prevents a temporary empty-context scope from turning the first background warm into an unnecessary capture. Production startup-action regression failed before this ordering fix and passed afterward.
