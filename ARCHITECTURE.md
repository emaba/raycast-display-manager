# Architecture and independent review

## Design

React/TypeScript defines six Raycast commands and native Root Search arguments. The official `swift:` import builds one Swift executable. Swift handles display enumeration, global point coordinates and window transfers. Public APIs only: AppKit/NSScreen, Core Graphics window bounds, ApplicationServices/AXUIElement and a POSIX advisory file lock. No Pro-only Raycast WindowManagement calls, external runtime dependencies, networking or background service.

The official CLI spawns the compiled helper for each exported function call. Consequently a live AX reference can safely identify a window during a single operation, including rollback, but is not retained for a future command.

## Corrections to the supplied 0.1.0 archive

- Removed the undocumented `AXFullScreen` attribute from the supplied archive. Ordinary maximized windows remain eligible. A narrow full-display-versus-work-area geometry heuristic handles distinguishable native-fullscreen-like frames; exact fullscreen state is not available through a documented general AX attribute.
- Replaced pointer-based next/previous selection with focused-window lookup after closing Raycast.
- Kept display bounds and work areas in the same AppKit-derived logical coordinate system; exposed pixel dimensions and public display UUIDs separately.
- Added explicit CoreGraphics imports for standalone macOS geometry compilation.
- Added centering preference, success-notification preference and constrained-window count. Minimized/fullscreen inclusion remains unsupported.
- Limited eligibility/skip accounting to the route's source displays and counted unmatched on-screen records.
- Added delayed readback against both AX and public WindowServer window records, verified best-effort rollback, geometry-change checks and cross-process exclusion for overlapping operations. Public CG window IDs are retained only for an individual operation, after an unambiguous initial AX/CG association.
- Retry an acknowledged but ineffective size request once after the display transition settles.
- Add read-only development eligibility reports, aggregate local operation logs and precise skip reasons without window titles or contents.
- Invalidate generated bridge interfaces before build/development startup to address the pinned official generator’s missing inputFiles dependency declarations.
- Set a process-wide AX messaging timeout; an application-element timeout alone does not cover its window elements.
- Marked the legacy ApplicationServices import as pre-concurrency so its imported mutable C constants compile under Swift 6.
- Validated numeric arguments before the native bridge, including its numeric range.
- Updated Raycast dependencies, switched to the current flat ESLint config, generated npm/Swift lockfiles, expanded tests and added macOS ARM/Intel CI.
- Replaced a fixed `/tmp` test executable with an isolated temporary directory and cleanup.
- Preserved the MIT license and original icon. Lint validates icon format/dimensions.

## Undo decision

Undo remains deferred, as permitted by the requirement to implement it only if technically reliable. No placeholder command claims to restore windows.

PID, process start time, window title and saved geometry do not uniquely identify a window. Titles can repeat or change, PIDs can be reused, and a replacement window can occupy the same bounds. Core Graphics window IDs cannot be mapped to an AX element through a documented general-purpose public window-ID accessor; `_AXUIElementGetWindow` is private and excluded. `AXIdentifier` is a public optional accessibility attribute, but application-provided values have not been established as unique lifetime IDs for arbitrary windows. Adding title/geometry heuristics would not establish reliable identity.

A future implementation could retain actual AX references in an explicitly managed helper session, or support a narrowly defined set of apps with validated stable identities and lifecycle events. Either approach requires its own lifecycle, recovery and desktop tests. No unvalidated persistent helper was added.

## Public API limitations

The on-screen CG/AX frame match is conservative, not a documented Space-membership mapping. It avoids indiscriminately moving all AX windows from every Space, but ambiguous same-frame windows are skipped. Inactive Spaces and Stage Manager coverage are not promised. AX setters can return success before an app settles, impose minimum sizes, or be rejected. Readback checks reduce false success reports without claiming atomic desktop transactions.

## Naming and related extensions

On 2026-11-27 the full directory tree of `raycast/extensions/extensions` had no `display-manager` slug. Related extensions inspected included `window-layouts` (tiling and saved layouts), `animated-window-manager` (Hammerspoon-based single-window placement), `mise-window-sets` (Mise integration), and `screens` (remote desktop). Display-related extensions often control display modes/inputs rather than transfer groups of windows. A search for an open PR mentioning Display Manager did not reveal an exact matching submission. This is a bounded check, not proof that no competing command or pending PR exists.

## Official references checked

- https://github.com/raycast/extensions-swift-tools
- https://developers.raycast.com/api-reference/window-management
- https://developers.raycast.com/information/manifest
- https://developers.raycast.com/basics/prepare-an-extension-for-store
- https://manual.raycast.com/extensions-guidelines
- https://github.com/raycast/extensions
- https://developer.apple.com/documentation/applicationservices/axuielement
- https://developer.apple.com/documentation/applicationservices/kaxidentifierattribute

## Live findings and remaining limits

The actual desktop exposed both ordinary maximized windows and AX/WindowServer coordinate disagreements. A maximized cmux window was transferred from display 2 to 1 and verified by both APIs. Its first size request was accepted without changing its size; this motivated the bounded post-transition retry, which was then exercised in the later approved mixed-app cycle. Remaining geometry differences are reported explicitly.

Read-only inspection also found five records whose AX and WindowServer coordinates disagreed and two identical Firefox geometries with multiple AX matches. These are intentionally excluded while identity/visibility is uncertain. The owner confirmed the affected apps belong to the current desktop. The exclusions therefore remain an implementation defect; the report does not establish their underlying cause. Do not force a match based on a window title or assume all on-screen metadata maps cleanly to AX.

Read-only development diagnostics now also test exposed points using public AXUIElementCopyElementAtPosition and AXWindow attributes. The current inspection requires equality with an element in the app's AXWindows list and matching PID. No pixel/image capture, text content, title reads, app activation or private window-ID accessor is used. Runtime proof of this association path is pending; no mutation path relies on it yet.
