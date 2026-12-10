# DeskPages 0.8.50 Alpha

- Avoid a complete workspace undo snapshot on unchanged layout checkpoints. Capture it immediately before a real layout write, preserving undo history. The actual-handler regression verifies ten unchanged checkpoints produce zero workspace snapshots, and a changed layout captures its old state before writing.
- Notify the Windows Shell about changed file attributes after successful visibility transactions. Retain verified full-refresh fallback and all physical, membership and position checks. Notifications do not wait for other Shell clients; actual Explorer readiness requires live measurement.
- Read fresh native attributes without exceptions for missing files. Access and other errors still reject verification. Unicode temporary-file tests verify changed bits and unchanged bytes.
- Record membership, geometry, positioning and final verification phases separately.

Keep snapshot scope 7 and persistent images across upgrades. An actual 0.8.49 process restart restored both images from disk with zero new captures during two subsequent navigations, but command and preparation latency remained excessive. This is a candidate until clean Windows validation, stress, Defender, package checks and post-install measurements complete. Sub-50ms response, a physical reboot and hours-long endurance are not certified.
