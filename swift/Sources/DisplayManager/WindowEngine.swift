import AppKit
@preconcurrency import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
#if !ENGINE_TEST
import RaycastSwiftMacros
#endif

private struct Display {
    let number: Int
    let id: UInt32
    let uuid: String
    let name: String
    let bounds: CGRect
    let workArea: CGRect
    let primary: Bool
    let pixelWidth: Int
    let pixelHeight: Int
}

private struct DisplayInfo: Encodable {
    let number: Int
    let id: UInt32
    let uuid: String
    let name: String
    let primary: Bool
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let workX: Double
    let workY: Double
    let workWidth: Double
    let workHeight: Double
    let pixelWidth: Int
    let pixelHeight: Int
}

private struct VisibleWindow {
    let id: CGWindowID
    let pid: pid_t
    let frame: CGRect
}

private struct Candidate {
    let element: AXUIElement
    let windowID: CGWindowID
    let pid: pid_t
    let frame: CGRect
    let display: Display
    let app: String
}

private struct MoveResult: Encodable {
    var moved = 0
    var failed = 0
    var skipped = 0
    var constrained = 0
    var skipReasons: [String: Int] = [:]
    var details: [String] = []

    mutating func skip(_ reason: String, count: Int = 1) {
        skipped += count
        skipReasons[reason, default: 0] += count
    }
}

private struct EngineError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// Coordinates use logical points, with the primary display's top-left as the origin.
@MainActor private func displays() -> [Display] {
    let screens = NSScreen.screens
    guard let primary = screens.first else { return [] }
    let primaryID = CGMainDisplayID()
    let flipY = primary.frame.maxY
    let raw = screens.compactMap { screen -> (NSScreen, UInt32)? in
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return (screen, id.uint32Value)
    }.sorted {
        if ($0.1 == primaryID) != ($1.1 == primaryID) { return $0.1 == primaryID }
        if $0.0.frame.minX != $1.0.frame.minX { return $0.0.frame.minX < $1.0.frame.minX }
        if $0.0.frame.maxY != $1.0.frame.maxY { return $0.0.frame.maxY > $1.0.frame.maxY }
        return $0.1 < $1.1
    }
    return raw.enumerated().map { index, item in
        let (screen, id) = item
        let visible = screen.visibleFrame
        let work = CGRect(x: visible.minX, y: flipY - visible.maxY, width: visible.width, height: visible.height)
        let frame = screen.frame
        let bounds = CGRect(x: frame.minX, y: flipY - frame.maxY, width: frame.width, height: frame.height)
        let mode = CGDisplayCopyDisplayMode(id)
        let uuid = CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? ""
        return Display(number: index + 1, id: id, uuid: uuid, name: screen.localizedName, bounds: bounds,
                       workArea: work, primary: id == primaryID,
                       pixelWidth: mode?.pixelWidth ?? CGDisplayPixelsWide(id), pixelHeight: mode?.pixelHeight ?? CGDisplayPixelsHigh(id))
    }
}

private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

private func boolAttribute(_ element: AXUIElement, _ name: String) -> Bool {
    (attribute(element, name) as? NSNumber)?.boolValue ?? false
}

private func elementAttribute(_ element: AXUIElement, _ name: String) -> AXUIElement? {
    guard let value = attribute(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}

private func frameOf(_ element: AXUIElement) -> CGRect? {
    guard let p = attribute(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
          let s = attribute(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
    var point = CGPoint.zero
    var size = CGSize.zero
    guard AXValueGetValue(p as! AXValue, .cgPoint, &point),
          AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
    let frame = CGRect(origin: point, size: size)
    return validFrame(frame) ? frame : nil
}

private func canSet(_ element: AXUIElement, _ name: String) -> Bool {
    var flag: DarwinBoolean = false
    return AXUIElementIsAttributeSettable(element, name as CFString, &flag) == .success && flag.boolValue
}

private func setPosition(_ element: AXUIElement, _ point: CGPoint) -> Bool {
    var value = point
    guard let ax = AXValueCreate(.cgPoint, &value) else { return false }
    return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, ax) == .success
}

private func setSize(_ element: AXUIElement, _ size: CGSize) -> Bool {
    var value = size
    guard let ax = AXValueCreate(.cgSize, &value) else { return false }
    return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, ax) == .success
}

private func describeFrame(_ frame: CGRect?) -> String {
    guard let frame else { return "unavailable" }
    return "[x=\(frame.minX), y=\(frame.minY), w=\(frame.width), h=\(frame.height)]"
}

private func visibleWindows() throws -> [VisibleWindow] {
    guard let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
        throw EngineError(message: "Unable to enumerate on-screen windows.")
    }
    return rows.compactMap { row in
        guard (row[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
              let id = row[kCGWindowNumber as String] as? NSNumber,
              let pid = row[kCGWindowOwnerPID as String] as? NSNumber,
              let dictionary = row[kCGWindowBounds as String] as? [String: Any],
              let frame = CGRect(dictionaryRepresentation: dictionary as CFDictionary), validFrame(frame) else { return nil }
        return VisibleWindow(id: id.uint32Value, pid: pid.int32Value, frame: frame)
    }
}

private func visualFrame(windowID: CGWindowID, pid: pid_t) -> CGRect? {
    guard let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow, windowID) as? [[String: Any]],
          let row = rows.first(where: {
              ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value == windowID &&
              ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid
          }),
          (row[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue == true,
          let dictionary = row[kCGWindowBounds as String] as? [String: Any],
          let frame = CGRect(dictionaryRepresentation: dictionary as CFDictionary), validFrame(frame) else { return nil }
    return frame
}

private func owningDisplay(_ frame: CGRect, _ screens: [Display]) -> Display? {
    guard let screen = screens.max(by: { overlapArea(frame, $0.bounds) < overlapArea(frame, $1.bounds) }),
          overlapArea(frame, screen.bounds) > 0 else { return nil }
    return screen
}

private struct WindowHit {
    let element: AXUIElement
    let point: CGPoint
}

private func hitWindow(_ window: VisibleWindow, in visible: [VisibleWindow], screens: [Display],
                       allowed: [AXUIElement]) -> WindowHit? {
    guard let index = visible.firstIndex(where: { $0.id == window.id }),
          let screen = owningDisplay(window.frame, screens) else { return nil }
    let viewport = window.frame.intersection(screen.bounds)
    let regions = exposedRegions(of: viewport, behind: visible.prefix(index).map(\.frame))
    let system = AXUIElementCreateSystemWide()
    for region in regions.prefix(5) {
        let point = CGPoint(x: region.midX, y: region.midY)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
              let hit else { continue }
        let windowElement = (attribute(hit, kAXRoleAttribute) as? String) == kAXWindowRole ? hit : elementAttribute(hit, kAXWindowAttribute)
        guard let windowElement else { continue }
        var pid: pid_t = 0
        guard AXUIElementGetPid(windowElement, &pid) == .success, pid == window.pid,
              allowed.contains(where: { CFEqual($0, windowElement) }) else { continue }
        return WindowHit(element: windowElement, point: point)
    }
    return nil
}

@MainActor private func candidates(_ screens: [Display], sources: Set<Int>, diagnostics: Bool = false, result: inout MoveResult) throws -> [Candidate] {
    let visible = try visibleWindows()
    var found: [Candidate] = []
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isHidden {
        if app.bundleIdentifier == "com.raycast.macos" || app.bundleIdentifier == "com.raycast.macos.beta" { continue }
        let matching = visible.filter { $0.pid == app.processIdentifier }
        let inScope = matching.filter { sources.contains(owningDisplay($0.frame, screens)?.number ?? 0) }
        if inScope.isEmpty { continue }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(application, 0.75)
        var windowValue: CFTypeRef?
        let windowStatus = AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windowValue)
        guard windowStatus == .success, let windows = windowValue as? [AXUIElement] else {
            result.skip("uninspectableApp", count: inScope.count)
            result.details.append("Could not inspect \(app.localizedName ?? "application"); AXWindows status=\(windowStatus.rawValue).")
            continue
        }
        // Same-process CG/AX frame matching limits the operation to on-screen windows.
        // Ambiguous identical windows are excluded, including windows in inactive Spaces.
        let snapshots = windows.compactMap { element -> (AXUIElement, CGRect)? in
            guard let frame = frameOf(element) else { return nil }
            return (element, frame)
        }
        for visibleWindow in inScope {
            let matches = snapshots.filter { framesMatch($0.1, visibleWindow.frame) }
            guard matches.count == 1, let (element, frame) = matches.first else {
                result.skip(matches.isEmpty ? "noAccessibilityMatch" : "ambiguousAccessibilityMatch")
                if diagnostics {
                    func distance(_ frame: CGRect) -> CGFloat {
                        abs(frame.minX - visibleWindow.frame.minX) + abs(frame.minY - visibleWindow.frame.minY) +
                        abs(frame.width - visibleWindow.frame.width) + abs(frame.height - visibleWindow.frame.height)
                    }
                    let nearest = snapshots.min { distance($0.1) < distance($1.1) }?.1
                    let visibleIndex = visible.firstIndex(where: { $0.id == visibleWindow.id }) ?? 0
                    let viewport = visibleWindow.frame.intersection(owningDisplay(visibleWindow.frame, screens)?.bounds ?? visibleWindow.frame)
                    let exposed = exposedRegions(of: viewport, behind: visible.prefix(visibleIndex).map(\.frame))
                    let hit = hitWindow(visibleWindow, in: visible, screens: screens, allowed: windows)
                    let hitDescription = hit.map { "yes at [x=\($0.point.x), y=\($0.point.y)], AX \(describeFrame(frameOf($0.element)))" } ?? "no exposed association"
                    result.details.append("\(app.localizedName ?? "Application"): AX matches=\(matches.count), AX windows=\(snapshots.count); visible \(describeFrame(visibleWindow.frame)); nearest AX \(describeFrame(nearest)); exposed regions=\(exposed.count); public hit match=\(hitDescription).")
                }
                continue
            }
            guard matching.filter({ framesMatch($0.frame, visibleWindow.frame) }).count == 1 else {
                result.skip("ambiguousVisibleMatch")
                continue
            }
            guard (attribute(element, kAXRoleAttribute) as? String) == kAXWindowRole,
                  (attribute(element, kAXSubroleAttribute) as? String) == kAXStandardWindowSubrole else {
                result.skip("nonstandardWindow")
                continue
            }
            guard !boolAttribute(element, kAXMinimizedAttribute) else {
                result.skip("minimizedWindow")
                continue
            }
            guard !screens.contains(where: { isLikelyNativeFullscreen(frame, bounds: $0.bounds, workArea: $0.workArea) }) else {
                result.skip("likelyNativeFullscreen")
                result.details.append("\(app.localizedName ?? "Application"): likely-fullscreen geometry exclusion \(describeFrame(frame)).")
                continue
            }
            guard canSet(element, kAXPositionAttribute), let screen = owningDisplay(frame, screens) else {
                result.skip("notMovable")
                continue
            }
            found.append(Candidate(element: element, windowID: visibleWindow.id, pid: app.processIdentifier,
                                   frame: frame, display: screen, app: app.localizedName ?? "Application"))
        }
    }
    return found
}

@MainActor private func focusedDisplay(_ screens: [Display]) async throws -> Display {
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(system, 0.25)
    // Allow Raycast's closeMainWindow to restore the previous application.
    for _ in 0..<8 {
        if let app = elementAttribute(system, kAXFocusedApplicationAttribute) {
            var pid: pid_t = 0
            if AXUIElementGetPid(app, &pid) == .success,
               let running = NSRunningApplication(processIdentifier: pid),
               running.bundleIdentifier != "com.raycast.macos", running.bundleIdentifier != "com.raycast.macos.beta",
               let window = elementAttribute(app, kAXFocusedWindowAttribute), let frame = frameOf(window),
               let display = owningDisplay(frame, screens) { return display }
        }
        try await Task.sleep(for: .milliseconds(50))
    }
    throw EngineError(message: "No focused application window was found. Focus a window and retry, or use Move All Windows with display numbers.")
}

@MainActor private func requireAccessibility() throws {
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    guard AXIsProcessTrustedWithOptions(options) else {
        throw EngineError(message: "Accessibility access is required. Enable the requesting app in System Settings > Privacy & Security > Accessibility, then retry.")
    }
}

private func operationLock(_ supportPath: String) throws -> Int32 {
    try FileManager.default.createDirectory(atPath: supportPath, withIntermediateDirectories: true)
    let fd = open((supportPath as NSString).appendingPathComponent("operation.lock"), O_CREAT | O_RDWR | O_NOFOLLOW, S_IRUSR | S_IWUSR)
    guard fd >= 0 else { throw EngineError(message: "Unable to open the window-operation lock.") }
    guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
        close(fd)
        throw EngineError(message: "Another window operation is running. Retry after it finishes.")
    }
    return fd
}

@MainActor private func observeTransfer(_ window: Candidate, target: Display, screens: [Display],
                                         desired: CGRect) async throws -> (ax: CGRect?, visual: CGRect?) {
    var actual: CGRect?
    var visual: CGRect?
    var previousVisual: CGRect?
    for _ in 0..<15 {
        try await Task.sleep(for: .milliseconds(40))
        actual = frameOf(window.element)
        visual = visualFrame(windowID: window.windowID, pid: window.pid)
        if let actual, let visual {
            if framesMatch(actual, desired, tolerance: 2), framesMatch(visual, desired, tolerance: 2) { break }
            if let previousVisual, framesMatch(previousVisual, visual, tolerance: 1),
               framesMatch(actual, visual), owningDisplay(visual, screens)?.id == target.id { break }
        }
        previousVisual = visual
    }
    return (actual, visual)
}

@MainActor private func runMove(mode: String, source: Int, destination: Int, relativePosition: Bool,
                                scaleSize: Bool, keepInside: Bool, supportPath: String) async throws -> String {
    let lock = try operationLock(supportPath)
    defer { flock(lock, LOCK_UN); close(lock) }
    let screens = displays()
    guard screens.count >= 2 else { throw EngineError(message: "Connect at least two displays in extended mode.") }
    // Set the timeout for all AX objects in this short-lived helper process.
    AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25)
    try requireAccessibility()
    var routes: [Int: Display] = [:]
    func screen(_ number: Int) throws -> Display {
        guard let result = screens.first(where: { $0.number == number }) else {
            throw EngineError(message: "Display \(number) is not connected. Run List Displays.")
        }
        return result
    }
    switch mode {
    case "move", "swap":
        let from = try screen(source)
        let to = try screen(destination)
        guard from.id != to.id else { throw EngineError(message: "Choose two different displays.") }
        routes[from.number] = to
        if mode == "swap" { routes[to.number] = from }
    case "gather":
        let to = try screen(destination)
        for from in screens where from.id != to.id { routes[from.number] = to }
    case "next", "previous":
        let focused = try await focusedDisplay(screens)
        guard let index = screens.firstIndex(where: { $0.id == focused.id }) else { throw EngineError(message: "The focused display disconnected.") }
        let offset = mode == "next" ? 1 : screens.count - 1
        routes[focused.number] = screens[(index + offset) % screens.count]
    default:
        throw EngineError(message: "Unknown command.")
    }
    var result = MoveResult()
    let snapshot = try candidates(screens, sources: Set(routes.keys), result: &result)
    for (index, window) in snapshot.enumerated() {
        guard let target = routes[window.display.number] else { continue }
        // Stop rather than applying stale geometry after a monitor/work-area change.
        let currentScreens = displays()
        guard currentScreens.count == screens.count,
              zip(currentScreens, screens).allSatisfy({ $0.id == $1.id && $0.bounds == $1.bounds && $0.workArea == $1.workArea }) else {
            result.skip("displayConfigurationChanged", count: snapshot.count - index)
            result.details.append("Display configuration changed; remaining windows were skipped. Run List Displays before retrying.")
            break
        }
        let element = window.element
        guard let current = frameOf(element), framesMatch(current, window.frame),
              !boolAttribute(element, kAXMinimizedAttribute),
              !screens.contains(where: { isLikelyNativeFullscreen(current, bounds: $0.bounds, workArea: $0.workArea) }) else {
            result.skip("windowChanged")
            continue
        }
        let desired = mappedFrame(window.frame, from: window.display.workArea, to: target.workArea,
                                  scaleSize: scaleSize, keepInside: keepInside, relativePosition: relativePosition)
        let positionAccepted = setPosition(element, desired.origin)
        let resizable = canSet(element, kAXSizeAttribute)
        let sizeStatus = resizable ? (setSize(element, desired.size) ? "accepted" : "rejected") : "not requested"
        // Apps may handle the AX request asynchronously and impose minimum sizes.
        try await Task.sleep(for: .milliseconds(80))
        if keepInside, let actual = frameOf(element) {
            _ = setPosition(element, clampedOrigin(desired.origin, size: actual.size, within: target.workArea))
        } else {
            _ = setPosition(element, desired.origin)
        }
        var observation = try await observeTransfer(window, target: target, screens: screens, desired: desired)
        var resizeRetried = false
        var retryAccepted = false
        if resizable, let actual = observation.ax, let visual = observation.visual,
           owningDisplay(actual, screens)?.id == target.id, owningDisplay(visual, screens)?.id == target.id,
           abs(actual.width - desired.width) > 2 || abs(actual.height - desired.height) > 2 ||
           abs(visual.width - desired.width) > 2 || abs(visual.height - desired.height) > 2 {
            // A size request made before the display transition settles can be
            // acknowledged without taking effect. Retry once on the verified display.
            resizeRetried = true
            retryAccepted = setSize(element, desired.size)
            try await Task.sleep(for: .milliseconds(80))
            let position = keepInside ? clampedOrigin(desired.origin, size: frameOf(element)?.size ?? desired.size, within: target.workArea) : desired.origin
            _ = setPosition(element, position)
            observation = try await observeTransfer(window, target: target, screens: screens, desired: desired)
        }
        let actual = observation.ax
        let visual = observation.visual
        // AX readback alone can disagree with WindowServer after a transfer.
        // The public CG window ID is used only inside this operation, not for Undo.
        if let actual, let visual, owningDisplay(actual, screens)?.id == target.id,
           owningDisplay(visual, screens)?.id == target.id {
            result.moved += 1
            if !framesMatch(actual, desired, tolerance: 2) || !framesMatch(visual, desired, tolerance: 2) {
                result.constrained += 1
                result.details.append("\(window.app): transferred \(window.display.number)->\(target.number); before \(describeFrame(window.frame)); requested \(describeFrame(desired)); AX \(describeFrame(actual)); WindowServer \(describeFrame(visual)); initial position accepted=\(positionAccepted), initial resize=\(sizeStatus), size settable=\(resizable), resize retried=\(resizeRetried), retry accepted=\(retryAccepted).")
            }
        } else {
            // Roll back using the same live AX reference, never a title/geometry lookup.
            _ = setPosition(element, window.frame.origin)
            if resizable { _ = setSize(element, window.frame.size) }
            _ = setPosition(element, window.frame.origin)
            try await Task.sleep(for: .milliseconds(80))
            let restored = frameOf(element).map { framesMatch($0, window.frame) } == true &&
                visualFrame(windowID: window.windowID, pid: window.pid).map { framesMatch($0, window.frame) } == true
            result.failed += 1
            result.details.append("\(window.app): transfer \(window.display.number)->\(target.number) failed; before \(describeFrame(window.frame)); requested \(describeFrame(desired)); AX before rollback \(describeFrame(actual)); WindowServer before rollback \(describeFrame(visual)); initial position accepted=\(positionAccepted), initial resize=\(sizeStatus); \(restored ? "original geometry restored" : "rollback could not be verified").")
        }
    }
    return String(decoding: try JSONEncoder().encode(result), as: UTF8.self)
}

@MainActor private func displayJSON() throws -> String {
    let info = displays().map { DisplayInfo(number: $0.number, id: $0.id, uuid: $0.uuid, name: $0.name, primary: $0.primary,
        x: Double($0.bounds.minX), y: Double($0.bounds.minY), width: Double($0.bounds.width), height: Double($0.bounds.height),
        workX: Double($0.workArea.minX), workY: Double($0.workArea.minY), workWidth: Double($0.workArea.width), workHeight: Double($0.workArea.height),
        pixelWidth: $0.pixelWidth, pixelHeight: $0.pixelHeight) }
    return String(decoding: try JSONEncoder().encode(info), as: UTF8.self)
}

private struct InspectionWindow: Encodable {
    let app: String
    let frame: CGRect
}

private struct InspectionDisplay: Encodable {
    let display: Int
    let bounds: CGRect
    let workArea: CGRect
    let eligible: [InspectionWindow]
    let skipped: Int
    let skipReasons: [String: Int]
    let details: [String]
}

@MainActor private func inspectionJSON() throws -> String {
    guard AXIsProcessTrusted() else {
        throw EngineError(message: "Accessibility access is unavailable. This read-only inspection does not request new permissions.")
    }
    AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
    let screens = displays()
    var reports: [InspectionDisplay] = []
    for screen in screens {
        var result = MoveResult()
        let eligible = try candidates(screens, sources: [screen.number], diagnostics: true, result: &result)
        reports.append(InspectionDisplay(display: screen.number, bounds: screen.bounds, workArea: screen.workArea,
            eligible: eligible.map { InspectionWindow(app: $0.app, frame: $0.frame) }, skipped: result.skipped,
            skipReasons: result.skipReasons, details: result.details))
    }
    return String(decoding: try JSONEncoder().encode(reports), as: UTF8.self)
}

#if !ENGINE_TEST
@raycast func inspectWindowEligibility() async throws -> String {
    try await MainActor.run { try inspectionJSON() }
}

@raycast func listDisplays() async throws -> String {
    try await MainActor.run { try displayJSON() }
}

@raycast func moveWindows(mode: String, source: Int, destination: Int, relativePosition: Bool,
                          scaleSize: Bool, keepInside: Bool, supportPath: String) async throws -> String {
    try await runMove(mode: mode, source: source, destination: destination, relativePosition: relativePosition,
                      scaleSize: scaleSize, keepInside: keepInside, supportPath: supportPath)
}
#else
@MainActor func testDisplays() throws -> String { try displayJSON() }
func testAccessibility() -> Bool { AXIsProcessTrusted() }
#endif
