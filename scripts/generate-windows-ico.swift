#!/usr/bin/env swift
import AppKit
import Foundation

// Generates a multi-resolution Windows .ico file (16, 24, 32, 48, 64, 128, 256 px PNG frames)
// matching ProbeBar's monochrome frameless monitor-with-cloud AppIcon.

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.ico"
let sizes = [16, 24, 32, 48, 64, 128, 256]

func renderIconPNG(px: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(px)
    let inset = s * 0.06
    let bgRect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = bgRect.width * 0.225

    // Monochrome charcoal/black rounded squircle
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: corner, yRadius: corner)
    let grad = NSGradient(colors: [
        NSColor(calibratedWhite: 0.16, alpha: 1.0),
        NSColor(calibratedWhite: 0.04, alpha: 1.0),
    ])!
    grad.draw(in: bgPath, angle: -90)

    NSColor.white.withAlphaComponent(0.18).setStroke()
    bgPath.lineWidth = max(0.75, s * 0.015)
    bgPath.stroke()

    // Centered frameless monitor outline (no stand)
    let bezelW = s * 0.64
    let bezelH = s * 0.46
    let bezelX = (s - bezelW) / 2
    let bezelY = (s - bezelH) / 2
    let bezelRect = NSRect(x: bezelX, y: bezelY, width: bezelW, height: bezelH)
    let bezelPath = NSBezierPath(roundedRect: bezelRect, xRadius: max(1.5, s * 0.075), yRadius: max(1.5, s * 0.075))
    NSColor.white.withAlphaComponent(0.06).setFill()
    bezelPath.fill()
    NSColor.white.withAlphaComponent(0.95).setStroke()
    bezelPath.lineWidth = max(1.2, s * 0.05)
    bezelPath.stroke()

    // Centered pure white cloud
    let cx = s * 0.5
    let cloud = NSBezierPath()
    let baseY = bezelY + bezelH * 0.27
    cloud.appendOval(in: NSRect(x: cx - s * 0.16, y: baseY, width: s * 0.136, height: s * 0.136))
    cloud.appendOval(in: NSRect(x: cx - s * 0.088, y: baseY + s * 0.032, width: s * 0.18, height: s * 0.18))
    cloud.appendOval(in: NSRect(x: cx + s * 0.032, y: baseY, width: s * 0.126, height: s * 0.126))
    cloud.appendRect(NSRect(x: cx - s * 0.092, y: baseY, width: s * 0.19, height: s * 0.078))
    NSColor.white.setFill()
    cloud.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var frames: [(size: Int, data: Data)] = []
for sz in sizes {
    frames.append((sz, renderIconPNG(px: sz)))
}

// ICO format (ICONDIR + ICONDIRENTRY[] + PNG payloads)
var ico = Data()
func appendUInt16LE(_ v: UInt16) {
    var le = v.littleEndian
    withUnsafeBytes(of: &le) { ico.append(contentsOf: $0) }
}
func appendUInt32LE(_ v: UInt32) {
    var le = v.littleEndian
    withUnsafeBytes(of: &le) { ico.append(contentsOf: $0) }
}

appendUInt16LE(0) // reserved
appendUInt16LE(1) // type = 1 (ICO)
appendUInt16LE(UInt16(frames.count))

var offset = UInt32(6 + frames.count * 16)
for f in frames {
    ico.append(UInt8(f.size >= 256 ? 0 : f.size)) // width (0 = 256)
    ico.append(UInt8(f.size >= 256 ? 0 : f.size)) // height (0 = 256)
    ico.append(0) // color count
    ico.append(0) // reserved
    appendUInt16LE(1) // planes
    appendUInt16LE(32) // bit count
    appendUInt32LE(UInt32(f.data.count))
    appendUInt32LE(offset)
    offset += UInt32(f.data.count)
}
for f in frames {
    ico.append(f.data)
}

let url = URL(fileURLWithPath: outPath)
try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
try ico.write(to: url)
print("Generated \(outPath) (\(frames.count) sizes, \(ico.count / 1024) KB)")
