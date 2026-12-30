#!/usr/bin/env swift
// Draws the placeholder app icon (a "鍵" key cap) into the asset catalogue.
// Usage: swift Scripts/make-icon.swift
import AppKit

let size = 1024
let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first
    ?? "App/Assets.xcassets/AppIcon.appiconset/icon-1024.png")

let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let canvas = NSRect(x: 0, y: 0, width: size, height: size)

NSGradient(colors: [
    NSColor(srgbRed: 0.93, green: 0.33, blue: 0.27, alpha: 1),
    NSColor(srgbRed: 0.72, green: 0.13, blue: 0.16, alpha: 1),
])!.draw(in: canvas, angle: -90)

// Key cap with a soft drop shadow.
let cap = NSRect(x: 192, y: 212, width: 640, height: 640)
let shadow = NSShadow()
shadow.shadowColor = NSColor(white: 0, alpha: 0.35)
shadow.shadowOffset = NSSize(width: 0, height: -26)
shadow.shadowBlurRadius = 40
NSGraphicsContext.saveGraphicsState()
shadow.set()
NSColor(white: 1, alpha: 1).setFill()
NSBezierPath(roundedRect: cap, xRadius: 132, yRadius: 132).fill()
NSGraphicsContext.restoreGraphicsState()

let glyph = NSAttributedString(string: "鍵", attributes: [
    .font: NSFont(name: "PingFangHK-Semibold", size: 430) ?? NSFont.systemFont(ofSize: 430, weight: .semibold),
    .foregroundColor: NSColor(srgbRed: 0.72, green: 0.13, blue: 0.16, alpha: 1),
])
let glyphSize = glyph.size()
glyph.draw(at: NSPoint(x: cap.midX - glyphSize.width / 2, y: cap.midY - glyphSize.height / 2 + 8))

NSGraphicsContext.current?.flushGraphics()
/// App Store icons must be opaque: flatten to RGB.
let flattened = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 3,
    hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: flattened)
bitmap.draw(in: canvas)
NSGraphicsContext.current?.flushGraphics()
try flattened.representation(using: .png, properties: [:])!.write(to: output)
print("wrote \(output.path)")
