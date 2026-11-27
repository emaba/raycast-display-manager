# Validation and release gates

## Evidence from 2026-11-27

The supplied 0.1.0 archive was independently reviewed on an Apple Silicon Mac reporting macOS 27.2.1 and Swift 6.4.2. Prior handover claims were not treated as proof.

| Check                                                              | Result                                                                                                                                                                                      |
| ------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| npm dependencies and lockfile                                      | Installed; npm audit reported zero vulnerabilities at installation.                                                                                                                         |
| Raycast manifest, author syntax and 512x512 PNG icon validation    | Passed via `npm run lint`. Author set to `emaba` per owner; the public profile could not be verified with the web tool.                                                                     |
| ESLint and Prettier                                                | Passed.                                                                                                                                                                                     |
| Numeric argument tests                                             | Two test cases passed, including invalid/ambiguous inputs and native integer range.                                                                                                         |
| Swift geometry suite                                               | Passed: 17 focused assertions plus 372 combinations of scale, position, negative/fractional origins and portrait bounds.                                                                    |
| Standalone native engine compilation                               | Compiled against the macOS SDK. This excludes the bridge macros and does not prove a Raycast build.                                                                                         |
| Official SwiftPM bridge build                                      | Passed in release mode with real macro expansion, generated Swift entry point and generated TypeScript signatures. The built helper returned the expected JSON string for List Displays.    |
| TypeScript check                                                   | Passed against the actual bridge-generated signatures, wrapped in a temporary ignored module declaration for the local check. Stock Raycast generation remains a separate CI gate.          |
| Native engine compile targets                                      | Swift 6 engine-only type checking passed for arm64 and x86_64 with a macOS 13 deployment target; this is not an Intel runtime test.                                                         |
| Desktop probe from the task terminal                               | Returned zero NSScreen entries and `AXIsProcessTrusted() == false`. This restricted execution context cannot validate the user's connected monitors.                                        |
| Accessibility transfers / focused display / permission attribution | Not yet verified inside Raycast. No real desktop windows moved by this session.                                                                                                             |
| Raycast Free                                                       | No Pro-only API imported; actual Free-account execution pending.                                                                                                                            |
| Stage Manager, inactive Spaces, minimum-size apps                  | Desktop checks pending; inactive Spaces explicitly unsupported.                                                                                                                             |
| Raycast import                                                     | Imported successfully through Raycast’s Import Extension command. Raycast requested starting the development build before running commands. Import alone is not a functioning installation. |
| Publication                                                        | Private GitHub development repository created and source pushed. No public release or Store submission.                                                                                     |

The first official Raycast CLI build could not create its build directory until access was granted. A later attempt reached `xcodebuild`, which reported no project/workspace/package in the Swift directory under this session's restricted execution context. A separate official SwiftPM package build is used to validate the actual macros/native executable. Do not equate that with a successful stock `npm run build`.

Local tests used project-contained compiler caches because the task cannot write to the default cache locations. A temporary local Swift launcher disabled SwiftPM's nested package-build sandbox; it does not change the project or the default build commands. An initial geometry compiler crash came from using both canonical and `../..` spellings for the same compiler cache; using a separate canonical cache resolved it. A subsequent geometry compilation identified the missing explicit CoreGraphics import and it was fixed.

## Repeatable automated checks

```fish
npm ci
npm run lint
npm test
npm run build
npm run typecheck
```

`npm run build` must compile the Swift package. Merely transpiling TypeScript or compiling Geometry.swift is insufficient. The GitHub Actions matrix runs lint, tests, official Raycast distribution build and full type checking on macOS ARM and Intel runners. Inspect the workflow at the exact commit being reviewed. CI does not have a representative interactive user desktop and cannot certify actual transfers or Free behavior.

## Desktop acceptance matrix

Record Raycast version, subscription, macOS, monitor arrangement, app names, expected/actual geometry and summary counts. Use disposable test windows, then check ordinary apps. Do not capture document contents, window titles or credentials in evidence.

- [ ] Run List Displays inside Raycast; compare number, name, UUID, logical size, pixels, origin and work area with macOS settings.
- [ ] Validate first-run Accessibility prompt and identify the actual requesting process/app. Retry after enabling access; confirm denial produces a useful message and no moves.
- [ ] Verify window bounds metadata works without Screen Recording permission.
- [ ] Move two distinct windows from one app and one from another. Confirm only source-display windows are touched.
- [ ] Move / Swap / Gather: verify original snapshot routing, correct destination, proportional coordinates and dimensions, and summary totals.
- [ ] Next / Previous: place pointer on a different monitor from the focused window; verify the focused window's monitor determines the source. Check invocation by Root Search and hotkey.
- [ ] Test each of the four preference combinations for position/size and each bounds/notification setting. Errors and skipped/constrained warnings remain visible with success summaries disabled.
- [ ] Two matching monitors; different scaling; portrait/landscape; display to the left or above primary; three monitors; primary changed; reconnect; mirror mode; one display.
- [ ] Finder, Safari, Terminal, Electron and Office; same-app identical/near-identical frames; spanning windows; app-imposed minimum sizes and fixed-size windows.
- [ ] Screen-filling/maximized/minimized/hidden/modal/system windows remain excluded; verify native fullscreen frames are caught by the public geometry filter. Check identical frames across inactive Spaces conservatively skip; no inactive-Space support is promised.
- [ ] Stage Manager off/on: document omissions and any unexpected exposed windows before claiming support.
- [ ] Window closed/moved/minimized mid-operation; app unresponsive; rapid concurrent commands; monitor disconnected; Dock/work-area change. Confirm partial summaries and rollback reporting.
- [ ] Run under Raycast Free and Pro. A Pro account alone does not prove Free support.
- [ ] Install the actual distribution build on Apple Silicon and Intel within the supported macOS range. Compilation on two runners alone does not prove deployment compatibility.

## Store gates

- [ ] Automated checks green at the release commit, including stock Raycast build.
- [ ] Desktop matrix completed or explicit limitations accepted by the owner.
- [ ] Undo requirement reviewed: deferred unless a safe public identity/lifecycle design is demonstrated.
- [ ] Current author/profile, slug, unique value and Store rules rechecked.
- [ ] Real screenshots captured without private content; light/dark UI reviewed.
- [ ] Owner reviews the final version before publication.
- [ ] Make the canonical repository public only when ready; prepare a separate official `raycast/extensions` submission PR after owner approval.
