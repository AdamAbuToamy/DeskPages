# DeskPages 0.8.45 Alpha — reduce repeated page verification

Version 0.8.44 used cached images with zero new foreground captures and zero snapshot-worker errors in ten observed live transitions, but overall recorded readiness still averaged 2013.5 ms. This release targets measured validation overhead while retaining the verified DPI, snapshot-persistence and OLE recovery changes.

## Changes

- Resolve the optional visibility policy through SessionState instead of invoking Get-Command for each file; preserve membership/pinning fallback and dynamic policy replacement.
- Validate physical attributes and Explorer membership in one fresh pass in the target-settling loop. Keep both independent acceptance checks, missing-file handling, reparse exclusions and protected System-bit requirements.
- Retain two stable target samples, position verification, durable journal/manifest ordering and rollback.

## Validation

Focused tests cover visibility-policy fallback/overrides and replacement, incorrect physical attributes with correct icon keys, incorrect icon membership with correct attributes, missing System bits, removed files, saved-layout protection, primary-only arrangements and spillover. Tests use temporary files or controlled adapters.

A read-only component benchmark on the development profile (30 samples per version) measured the old physical-plus-membership checks at mean 164.93 ms, P95 253.13 ms and P99 267.57 ms; the candidate combined check measured mean 47.85 ms, P95 93.72 ms and P99 196.15 ms. These are component timings, not end-to-end navigation latency or an isolated system benchmark.

Full Windows validation, durable-workspace stress and Defender scan are required before delivery. Live navigation after installation must be measured separately; no 50 ms input target or hours-long stability claim follows from fixture results. This Alpha installer is not Authenticode-signed.