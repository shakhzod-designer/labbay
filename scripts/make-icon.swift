#!/usr/bin/env swift
// SPDX-License-Identifier: GPL-3.0-or-later
// Draws Labbay's app icon (a key with the capsule's seven bars on it) at every size macOS
// asks for, and writes the asset catalog entry.
//
//   swift scripts/make-icon.swift Labbay/Resources/Assets.xcassets/AppIcon.appiconset

import AppKit

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <AppIcon.appiconset>\n".utf8))
    exit(2)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func drawIcon(pixels: Int) -> Data {
    let size = CGFloat(pixels)
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else {
        fatalError("cannot create a \(pixels) px bitmap")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let context = graphics.cgContext
    context.clear(CGRect(x: 0, y: 0, width: size, height: size))

    // The macOS icon grid: an 824 pt rounded square inside a 1024 pt canvas.
    let unit = size / 1024
    func color(_ hex: UInt32) -> CGColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1).cgColor
    }
    func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    // The side of the key, with a soft shadow under it.
    let plate = CGRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 24 * unit,
                      color: NSColor.black.withAlphaComponent(0.30).cgColor)
    context.addPath(rounded(plate, 186 * unit))
    context.setFillColor(color(0x064340))
    context.fillPath()
    context.restoreGState()

    // Its top.
    let top = CGRect(x: plate.minX, y: plate.minY + 64 * unit, width: plate.width, height: plate.height - 64 * unit)
    context.addPath(rounded(top, 186 * unit))
    context.setFillColor(color(0x0B726E))
    context.fillPath()

    // The legend: the capsule's seven bars, tallest in the middle.
    let heights: [CGFloat] = [0.26, 0.50, 0.76, 1.0, 0.76, 0.50, 0.26]
    let barWidth = 54 * unit
    let gap = 36 * unit
    let total = CGFloat(heights.count) * barWidth + CGFloat(heights.count - 1) * gap
    var x = top.midX - total / 2
    for height in heights {
        let barHeight = max(barWidth, 400 * unit * height)
        context.addPath(rounded(CGRect(x: x, y: top.midY - barHeight / 2, width: barWidth, height: barHeight), barWidth / 2))
        x += barWidth + gap
    }
    context.setFillColor(color(0xC9F4EE))
    context.fillPath()

    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("cannot encode PNG")
    }
    return png
}

// (points, scale) pairs of a macOS app icon.
let variants: [(points: Int, scale: Int)] = [
    (16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2),
]

var images: [[String: String]] = []
for variant in variants {
    let pixels = variant.points * variant.scale
    let name = "icon_\(variant.points)x\(variant.points)\(variant.scale == 2 ? "@2x" : "").png"
    try drawIcon(pixels: pixels).write(to: output.appendingPathComponent(name))
    images.append([
        "filename": name,
        "idiom": "mac",
        "scale": "\(variant.scale)x",
        "size": "\(variant.points)x\(variant.points)",
    ])
}

let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: output.appendingPathComponent("Contents.json"))
print("Wrote \(variants.count) icons to \(output.path)")
