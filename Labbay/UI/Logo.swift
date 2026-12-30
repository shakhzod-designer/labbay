// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// Labbay's mark: an L made of a text cursor and the line it has just written.
/// `scripts/make-icon.swift` draws the same two bars on the app icon.
enum Logo {
    /// The bars in a square of 100 points, with the origin at the bottom left.
    private static let bars = [CGRect(x: 21, y: 12, width: 18, height: 76), CGRect(x: 47, y: 12, width: 32, height: 18)]

    /// For the menu bar, which colours it: the mark alone, or cut out of a filled plate while
    /// the microphone is open.
    static func menuBarImage(filled: Bool) -> NSImage {
        let side: CGFloat = 18
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { bounds in
            // Filled, the mark is smaller, to leave the plate a margin.
            let scale = (filled ? 0.13 : 0.17)
            let inset = (side - 100 * scale) / 2
            let path = NSBezierPath()
            if filled { path.appendRoundedRect(bounds.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4) }
            for bar in bars {
                path.appendRect(CGRect(
                    x: inset + bar.minX * scale, y: inset + bar.minY * scale,
                    width: bar.width * scale, height: bar.height * scale))
            }
            path.windingRule = .evenOdd
            NSColor.black.setFill()
            path.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Labbay"
        return image
    }
}
