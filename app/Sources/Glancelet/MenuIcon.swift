import SwiftUI

/// What the eyes in the menu bar tell about the device.
enum DeviceMood { case ready, paused, problem, offline }

struct MenuIcon: View {
    @ObservedObject var model: AppModel
    var body: some View { Image(nsImage: model.mood.image).accessibilityLabel("Glancelet") }
}

extension DeviceMood {
    /// A template, so macOS colors it to suit the menu bar.
    var image: NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: true) { _ in draw(); return true }
        image.isTemplate = true
        return image
    }

    private func draw() {
        NSColor.black.set()
        let eyes = [CGFloat(1.5), 12].map { NSRect(x: $0, y: 2, width: 8.5, height: 12) }
        switch self {
        case .ready:
            for eye in eyes {
                let path = NSBezierPath(roundedRect: eye, xRadius: 3.6, yRadius: 3.6)
                path.appendOval(in: NSRect(x: eye.minX + 3.4, y: eye.minY + 1.9, width: 4, height: 4))
                path.windingRule = .evenOdd
                path.fill()
            }
        case .paused:  // asleep
            for eye in eyes {
                let path = NSBezierPath()
                path.appendArc(withCenter: NSPoint(x: eye.midX, y: 6), radius: 3.6, startAngle: 15, endAngle: 165)
                stroke(path, 1.8)
            }
        case .problem:
            for eye in eyes {
                let path = NSBezierPath(), x = eye.midX, r: CGFloat = 3
                path.move(to: NSPoint(x: x - r, y: 8 - r)); path.line(to: NSPoint(x: x + r, y: 8 + r))
                path.move(to: NSPoint(x: x + r, y: 8 - r)); path.line(to: NSPoint(x: x - r, y: 8 + r))
                stroke(path, 2)
            }
        case .offline:  // empty outlines
            for eye in eyes { stroke(NSBezierPath(roundedRect: eye.insetBy(dx: 0.7, dy: 0.7), xRadius: 3, yRadius: 3), 1.4) }
        }
    }

    private func stroke(_ path: NSBezierPath, _ width: CGFloat) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.stroke()
    }
}
