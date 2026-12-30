#!/usr/bin/env swift
// SPDX-License-Identifier: GPL-3.0-or-later
// Draws Labbay's app icon (an L made of a text cursor and a line of text) at every size macOS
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

    let plate = CGRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 24 * unit,
                      color: NSColor.black.withAlphaComponent(0.30).cgColor)
    context.addPath(CGPath(roundedRect: plate, cornerWidth: 186 * unit, cornerHeight: 186 * unit, transform: nil))
    context.setFillColor(color(0xB8322F))
    context.fillPath()
    context.restoreGState()

    // The mark, as in Labbay/UI/Logo.swift: a text cursor and the line it has just written.
    let scale = 5.4 * unit
    let origin = CGPoint(x: plate.midX - 50 * scale, y: plate.midY - 50 * scale)
    context.setFillColor(color(0xFBF1E4))
    for bar in [CGRect(x: 21, y: 12, width: 18, height: 76), CGRect(x: 47, y: 12, width: 32, height: 18)] {
        context.fill(CGRect(x: origin.x + bar.minX * scale, y: origin.y + bar.minY * scale,
                            width: bar.width * scale, height: bar.height * scale))
    }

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
