#!/usr/bin/env swift
import AppKit
import Foundation

let outputPath = CommandLine.arguments.dropFirst().first ?? "icon_1024x1024.png"
let size = CGFloat(1024)
let canvas = NSRect(x: 0, y: 0, width: size, height: size)

guard let representation = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fatalError("Unable to allocate icon bitmap")
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: representation)

let inset: CGFloat = 108
let tile = canvas.insetBy(dx: inset, dy: inset)
let radius: CGFloat = 186
let tilePath = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)

let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.shadowBlurRadius = 26
shadow.shadowOffset = NSSize(width: 0, height: -16)
shadow.set()

let top = NSColor(srgbRed: 0.565, green: 0.573, blue: 0.996, alpha: 1)
let bottom = NSColor(srgbRed: 0.376, green: 0.392, blue: 0.902, alpha: 1)
let gradient = NSGradient(starting: top, ending: bottom)
gradient?.draw(in: tilePath, angle: -90)

NSGraphicsContext.restoreGraphicsState()
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: representation)

NSColor.white.withAlphaComponent(0.18).setStroke()
tilePath.lineWidth = 3
tilePath.stroke()

func bar(width: CGFloat, y: CGFloat, alpha: CGFloat) {
    let x = tile.midX - 196
    let rect = NSRect(x: x, y: y, width: width, height: 64)
    NSColor.white.withAlphaComponent(alpha).setFill()
    NSBezierPath(roundedRect: rect, xRadius: 32, yRadius: 32).fill()
}

bar(width: 392, y: 612, alpha: 0.96)
bar(width: 278, y: 480, alpha: 0.60)
bar(width: 164, y: 348, alpha: 0.32)

NSGraphicsContext.restoreGraphicsState()

guard let data = representation.representation(using: .png, properties: [:]) else {
    fatalError("Unable to encode icon PNG")
}
try data.write(to: URL(fileURLWithPath: outputPath), options: .atomic)
print("Wrote \(outputPath)")
