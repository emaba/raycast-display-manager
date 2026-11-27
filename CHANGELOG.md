# Changelog

## 0.2.0 - 2026-11-27

- Remove the undocumented fullscreen-state attribute; keep maximized windows eligible and document the narrow public-geometry fullscreen heuristic.
- Correct next/previous commands to use the focused window's display.
- Add display UUIDs, session IDs, work areas and pixel dimensions.
- Add relative-position and success-notification preferences.
- Verify transfers and rollback against both AX and public WindowServer records, add a bounded post-transition resize retry, and report precise skip reasons and numeric geometry differences.
- Add read-only development inspection without titles or document content, correct scaled video-mode pixel dimensions and refresh stale bridge-generated interfaces before development/build startup.
- Prevent concurrent operations and stop safely on display configuration changes.
- Validate arguments before bridge calls and fix explicit CoreGraphics imports and Swift concurrency isolation.
- Update Raycast dependencies and ESLint configuration; add lockfiles, expanded geometry/argument tests and ARM/Intel macOS CI.
- Document current evidence, public API limitations and the decision to defer Undo.

## 0.1.0 - 2026-11-27

- Initial experimental archive with six commands and eight geometry assertions.
- Full macOS compilation, Accessibility behavior and Raycast Free compatibility were unverified.
