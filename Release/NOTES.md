# DeskPages 0.8.53 Alpha

0.8.52 is not accepted as a visual fix: the live user reported refresh returning. Four live transitions used saved images with zero captures, but first-transition and overall preparation latency did not improve. The visual cause is not established by timing logs alone.

- Remove the extra asynchronous per-item/namespace notification batch from the page transaction. Actual 0.8.52 traces showed 91 manual notifications followed by a full refresh on each of four switches. This creates overlapping update paths; delayed notification delivery is a suspected source of redraw after cover retirement. Check natural Shell readiness once and retain the single explicit refresh fallback when required.
- Preserve two stable observations, fresh final physical/membership validation, icon positioning, verified no-forced-erase painting before live handoff, source/slide/final composition fences and durable rollback. Snapshot scope 7 and saved images remain compatible.
- A new production-transaction fixture fails against the previous notification path and passes after removal: four switches, exactly one required refresh per target, no extra asynchronous notification batch, fresh attribute/membership checks, clean commits and unchanged fixture bytes. All Shell operations in this fixture use a controlled adapter; this does not certify physical desktop appearance.

Clean Windows validation/stress, exact package checks and Defender are required before installation. Post-install visual confirmation and real timing comparison are still required. No claim of a confirmed visual root cause, sub-50ms response, physical reboot validation or hours-long endurance is made.
