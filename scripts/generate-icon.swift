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

let inset: CGFloat = 80
let tile = canvas.insetBy(dx: inset, dy: inset)
let radius: CGFloat = 196
let tilePath = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)

NSColor(srgbRed: 0.043, green: 0.047, blue: 0.055, alpha: 1).setFill()
tilePath.fill()

NSGraphicsContext.restoreGraphicsState()
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: representation)

guard let font = NSFont(name: "JetBrainsMonoNFM-Bold", size: 204) else {
    fatalError("JetBrainsMono Nerd Font Bold is not installed")
}

let word = "slate"
let attributes: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: NSColor(srgbRed: 0.925, green: 0.937, blue: 0.953, alpha: 1)
]
let text = NSAttributedString(string: word, attributes: attributes)
let textSize = text.size()
let textRect = NSRect(
    x: tile.midX - textSize.width / 2,
    y: tile.midY - textSize.height / 2,
    width: textSize.width,
    height: textSize.height
)
text.draw(in: textRect)

NSGraphicsContext.restoreGraphicsState()

guard let data = representation.representation(using: .png, properties: [:]) else {
    fatalError("Unable to encode icon PNG")
}
try data.write(to: URL(fileURLWithPath: outputPath), options: .atomic)
print("Wrote \(outputPath)")
