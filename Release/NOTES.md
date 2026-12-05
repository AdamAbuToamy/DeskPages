# DeskPages 0.8.46 Alpha

- Disk preload is independent of the 200 ms optional-capture idle gate. User input no longer repeatedly postpones or cancels read-only restoration. Capture cancellation, scene generations and selective invalidation remain enforced.
- Load saved layout signatures at startup and workspace restoration; require the full layout-and-file key before using a cached preview. A saved screenshot with an obsolete icon arrangement is rejected even if its file-content stamp matches.
- At the verified desktop handoff, drain pending icon paints without forcing a full invalidation/background erase of an already clean Explorer list. Keep explicit shell refresh, target membership/attributes/positions, presentation fences, durable transactions and rollback.

Actual local regressions: recent-input disk priming timed out before the fix and passed afterward; a stale layout with a matching stamp was previously accepted and is now rejected. Production graphics test reproduced an unnecessary clean-list erase before the change, then passed 24 D3D11/DWM transitions with 602 sampled pixels under CPU contention. Synthetic owned windows only; not a certification of the user's desktop or physical display.

Clean Windows validation, stress and Defender must pass before delivery. Live first-switch, restart reuse and reported visual flicker require separate post-install checks. No sub-50ms or hours-long stability guarantee is claimed. The installer is not Authenticode-signed.