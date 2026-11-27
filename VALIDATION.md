# Validation report — development preview

## Status

The extension remains a private development preview. It has not been submitted to the Raycast Store or made public. The canonical repository is https://github.com/emaba/raycast-display-manager.

The initial archive was independently reviewed. Six commands are implemented. Undo remains deferred because a reliable public cross-process window identity and lifecycle strategy has not been established.

## Verified desktop results

Tests ran in the owner's actual Raycast session on Apple Silicon with two displays: U28E590 as display 1 and the built-in Retina display as display 2. The owner confirmed the Raycast account name `emaba`; the account is Pro.

| Test                                           |                Moved |       Failed |      Skipped | Geometry differences | Evidence                                                                                            |
| ---------------------------------------------- | -------------------: | -----------: | -----------: | -------------------: | --------------------------------------------------------------------------------------------------- |
| Initial Move 2 → 1                             | 2 confirmed by owner | Not recorded | Not recorded |         Not recorded | Owner confirmed both disposable test windows arrived.                                               |
| Maximized window Move 2 → 1                    |                    1 |            0 |            0 |                    1 | AX and WindowServer agreed on the destination. This test preceded the post-transition resize retry. |
| Corrected Swap 1 ↔ 2                           |                   28 |            0 |            7 |                    5 | Local aggregate log and per-window AX/WindowServer bounds.                                          |
| Next Display                                   |                    2 |            0 |            7 |                    1 | Local aggregate log and HUD.                                                                        |
| Previous Display                               |                    2 |            0 |            7 |                    2 | Local aggregate log and HUD.                                                                        |
| Gather to display 1                            |                   28 |            0 |            0 |                   11 | Owner confirmed no visible windows remained on the built-in display.                                |
| Later temporary Swap for association diagnosis |                   29 |            0 |            6 |                   10 | Completed; diagnostic inspection and the return Gather were interrupted by the Mac locking.         |

The later temporary Swap is the current outstanding desktop action: after unlocking, complete the read-only inspection and the already-authorized Gather back to display 1. The earlier confirmation that display 2 was empty does not describe the state after this later Swap.

Both Next and Previous executed successfully in this two-display setup. A controlled test with the pointer on another display, and wrapping across three displays, remains pending. Do not infer those tests passed merely from the operation totals.

## Corrections verified or compiled

- Maximized windows filling the work area remain eligible. The original broad work-area exclusion was incorrect.
- Public geometry supplies only a narrow native-fullscreen heuristic, not exact state detection. No undocumented AXFullScreen attribute is used.
- Window transfers and rollback are checked against public WindowServer records as well as AX readback.
- A size request acknowledged without changing the size is retried once after the display transition settles. Remaining geometry differences are reported without assuming their cause.
- Logs distinguish failed transfers, precise skip reasons and actual geometry differences. Resize requests not attempted because AXSize is not settable are labeled accordingly.
- Video-mode pixel dimensions come from CGDisplayMode rather than being confused with logical points.
- The pinned official bridge's stale interface-generation issue is handled by targeted interface invalidation before build/development startup.

## Outstanding association defect

A live inspection found five unmatched records and two ambiguous Firefox records. A later inspection found four unmatched records and the same two Firefox records. Some AX and WindowServer coordinates disagree by a complete display offset; Firefox has identical window geometry.

The owner confirmed the affected apps belong to the current desktop. These exclusions must not be dismissed as unsupported inactive Spaces. Do not force a match based on titles, guess window identity, or claim the issue is resolved.

A read-only public hit-testing diagnostic has been compiled. It uses exposed rectangles, AXUIElementCopyElementAtPosition, AXWindow, PID checks and equality with the application's listed AX windows. It never reads window titles, text contents, screenshots or credentials, and does not activate the applications. Runtime association proof is still pending after unlocking. Its geometry tests cover complete occlusion, partial occlusion, unrelated negative-origin windows and invalid viewports.

## Automated evidence

- Commit `02c0afb`: stock Raycast distribution build, lint, type checking, tests and artifact upload passed on both `macos-26` and `macos-26-intel`: https://github.com/emaba/raycast-display-manager/actions/runs/46058266566.
- The development binary produced on the owner's Mac contains both arm64 and x86_64 architectures.
- The latest local geometry suite has 22 focused assertions plus 372 preference/bounds combinations, and two argument-test cases.
- Official SwiftPM release builds with the actual bridge macros and generated entry point passed locally. The headless task process cannot see the interactive desktop, so its empty display list is not desktop proof.
- Local protocol probes passed for JSON result encoding, malformed argument rejection and exclusion of overlapping operations via the actual native lock.
- Later source changes need their own CI run; do not attribute the prior commit's CI result to untested source.

## Remaining release gates

The current-desktop association defect, actual Raycast Free execution, exact permission attribution/first-use behavior, Stage Manager, full-screen edge cases, remaining application/monitor combinations, owner review and Store review remain open. Intel compilation and an Apple Silicon desktop test are not an Intel desktop runtime test. No public or Store release should be represented as ready until the outstanding gates are reviewed.
