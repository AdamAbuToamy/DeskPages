# DeskPages 0.8.44 Alpha — snapshot persistence and drag recovery

Windows 11 x64 engineering preview addressing unnecessary recapture after Explorer notifications, slow page validation, and drag acceptance that stays disabled after an interrupted OLE enter/leave sequence.

## Verified DPI root cause

Live testing of the earlier candidate exposed more than 1,700 failed idle captures: its background worker inherited DPI-unaware coordinates (1536 px) while navigation requested physical coordinates (1920 px) at 125% scaling. The worker now explicitly uses Per-Monitor-V2 context while retaining below-normal priority. Failed verification also preserves its original refresh intent instead of escalating every retry into forced recapture. New visible files are indexed during guarded idle checkpoints even without an inbox, with no refresh when visibility is unchanged; this avoids deferring membership invalidation until navigation.

The previous candidate did not meet the live latency target; its second observed transition recaptured two frames and took 3293 ms including queue wait. This release must be checked against the same live scenario after installation; fixture success alone is not a latency claim.

## Changes

- Verify unchanged icon creation/reordering/name/position notifications against the existing layout and file stamps before requesting new pixels. Actual content changes still refresh snapshots.
- Retain accepted pending snapshot writes independently of the optional RAM cache. Bound pending memory, report backpressure for retry, and allow disk persistence when RAM admission fails.
- Replace repeated PowerShell provider existence checks with a single attribute query in page verification and visibility updates; preserve missing-file handling and propagate other I/O failures.
- Revalidate the actual OLE data object on a new/unaccepted drag-over surface. Keep exact file selection and agent approval checks, without replaying an approved arm or inferring files from the pointer.

## Validation

Focused tests reproduced each corrected path before the fix. They cover 1,000 unchanged shell notifications, pending persistence after RAM eviction, disk-only admission, disrupted OLE enter/leave, mismatched selections, delayed acknowledgements, hook recovery, file attributes, layout guards and transaction rollback using temporary files or controlled adapters.

On the development machine, the 300-file membership-verification component improved from a 538.81 ms mean to 94.71 ms over 40 samples. These are component timings, not end-to-end navigation latency or a guarantee of the 50 ms input target.

Windows snapshot storage tests verify compression/DPAPI, atomic persistence and fresh-process restoration of an artificially aged file. A separate 1920x1020 synthetic-image test restored three frames after each RAM purge for 100 normal and 1,000 bounded CPU-load cycles with zero new captures. This does not certify real screenshots, physical Explorer dragging, memory exhaustion, reboots or hours of use.

Public redistribution requires the full repository Windows validation, stress and Defender gates. This Alpha installer is not Authenticode-signed.