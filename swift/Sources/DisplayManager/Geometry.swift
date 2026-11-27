import Foundation
import CoreGraphics

// All rectangles are in global, top-left-origin logical points.
func mappedFrame(_ frame: CGRect, from source: CGRect, to target: CGRect,
                 scaleSize: Bool, keepInside: Bool, relativePosition: Bool = true) -> CGRect {
    guard validFrame(frame), validFrame(source), validFrame(target) else {
        return frame
    }
    let x = target.minX + (frame.minX - source.minX) / source.width * target.width
    let y = target.minY + (frame.minY - source.minY) / source.height * target.height
    var width = scaleSize ? frame.width * target.width / source.width : frame.width
    var height = scaleSize ? frame.height * target.height / source.height : frame.height
    var left = relativePosition ? x : target.midX - width / 2
    var top = relativePosition ? y : target.midY - height / 2
    if keepInside {
        width = min(width, target.width)
        height = min(height, target.height)
        left = max(target.minX, min(left, target.maxX - width))
        top = max(target.minY, min(top, target.maxY - height))
    }
    return CGRect(x: left.rounded(), y: top.rounded(), width: width.rounded(), height: height.rounded())
}

func overlapArea(_ a: CGRect, _ b: CGRect) -> CGFloat {
    let intersection = a.intersection(b)
    return intersection.isNull ? 0 : intersection.width * intersection.height
}

func framesMatch(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 3) -> Bool {
    abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance &&
    abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
}

func validFrame(_ frame: CGRect) -> Bool {
    frame.origin.x.isFinite && frame.origin.y.isFinite && frame.width.isFinite && frame.height.isFinite && frame.width > 0 && frame.height > 0
}

// Oversized app-constrained windows retain an accessible top-left corner.
func clampedOrigin(_ point: CGPoint, size: CGSize, within area: CGRect) -> CGPoint {
    CGPoint(x: max(area.minX, min(point.x, area.maxX - size.width)),
            y: max(area.minY, min(point.y, area.maxY - size.height)))
}

// Public geometry cannot identify fullscreen state exactly. Ordinary maximized
// windows match the work area and remain eligible, including with auto-hidden UI.
func isLikelyNativeFullscreen(_ frame: CGRect, bounds: CGRect, workArea: CGRect,
                              tolerance: CGFloat = 2) -> Bool {
    guard validFrame(frame), validFrame(bounds), validFrame(workArea) else { return false }
    return framesMatch(frame, bounds, tolerance: tolerance) &&
           !framesMatch(frame, workArea, tolerance: tolerance)
}

// Subtract front-window rectangles without reading pixels or window contents.
// Keeping only the largest regions can omit a narrow exposed area, but never
// invents an exposed point. The cap bounds work on heavily overlapped desktops.
func exposedRegions(of frame: CGRect, behind occluders: [CGRect]) -> [CGRect] {
    guard validFrame(frame) else { return [] }
    var regions = [frame]
    for blocker in occluders where validFrame(blocker) {
        var next: [CGRect] = []
        for region in regions {
            let intersection = region.intersection(blocker)
            if intersection.isNull || intersection.width <= 0 || intersection.height <= 0 {
                next.append(region)
                continue
            }
            let pieces = [
                CGRect(x: region.minX, y: region.minY, width: region.width, height: intersection.minY - region.minY),
                CGRect(x: region.minX, y: intersection.maxY, width: region.width, height: region.maxY - intersection.maxY),
                CGRect(x: region.minX, y: intersection.minY, width: intersection.minX - region.minX, height: intersection.height),
                CGRect(x: intersection.maxX, y: intersection.minY, width: region.maxX - intersection.maxX, height: intersection.height)
            ]
            next.append(contentsOf: pieces.filter { validFrame($0) && $0.width >= 4 && $0.height >= 4 })
        }
        regions = Array(next.sorted { $0.width * $0.height > $1.width * $1.height }.prefix(128))
        if regions.isEmpty { break }
    }
    return regions
}
