#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ProbeBar"
BUNDLE_ID="me.probebar.app"
VERSION="1.0.0"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$ROOT_DIR"

echo "==> Building release binary (${APP_NAME})..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: release binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/${APP_NAME}"
strip -x "$MACOS_DIR/${APP_NAME}" 2>/dev/null || true

echo "==> Generating macOS AppIcon.icns..."
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" <<'SWIFT'
import AppKit
import Foundation

let iconsetDir = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

func renderIcon(px: Int) -> Data {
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
    let inset = s * 0.08
    let bgRect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = bgRect.width * 0.225

    // Deep ocean-slate gradient squircle
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: corner, yRadius: corner)
    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.07, green: 0.13, blue: 0.24, alpha: 1.0),
        NSColor(calibratedRed: 0.04, green: 0.07, blue: 0.14, alpha: 1.0),
    ])!
    grad.draw(in: bgPath, angle: -90)

    // Subtle inner rim highlight
    NSColor.white.withAlphaComponent(0.14).setStroke()
    bgPath.lineWidth = max(1, s * 0.012)
    bgPath.stroke()

    // Monitor bezel
    let bezelW = s * 0.60
    let bezelH = s * 0.40
    let bezelX = (s - bezelW) / 2
    let bezelY = s * 0.36
    let bezelRect = NSRect(x: bezelX, y: bezelY, width: bezelW, height: bezelH)
    let bezelPath = NSBezierPath(roundedRect: bezelRect, xRadius: s * 0.055, yRadius: s * 0.055)
    NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.14).setFill()
    bezelPath.fill()
    NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.95).setStroke()
    bezelPath.lineWidth = max(1.5, s * 0.042)
    bezelPath.stroke()

    // Monitor stand neck + base
    let cx = s * 0.5
    let stand = NSBezierPath()
    stand.move(to: NSPoint(x: cx, y: bezelY))
    stand.line(to: NSPoint(x: cx, y: s * 0.25))
    stand.move(to: NSPoint(x: cx - s * 0.13, y: s * 0.24))
    stand.line(to: NSPoint(x: cx + s * 0.13, y: s * 0.24))
    stand.lineWidth = max(1.5, s * 0.042)
    stand.lineCapStyle = .round
    stand.stroke()

    // Cloud inside the monitor screen
    let cloud = NSBezierPath()
    let baseY = bezelY + bezelH * 0.27
    cloud.appendOval(in: NSRect(x: cx - s * 0.145, y: baseY, width: s * 0.125, height: s * 0.125))
    cloud.appendOval(in: NSRect(x: cx - s * 0.08, y: baseY + s * 0.03, width: s * 0.165, height: s * 0.165))
    cloud.appendOval(in: NSRect(x: cx + s * 0.03, y: baseY, width: s * 0.115, height: s * 0.115))
    cloud.appendRect(NSRect(x: cx - s * 0.085, y: baseY, width: s * 0.175, height: s * 0.07))
    NSColor(calibratedRed: 0.20, green: 0.83, blue: 0.60, alpha: 1.0).setFill()
    cloud.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (px, name) in sizes {
    let url = URL(fileURLWithPath: iconsetDir).appendingPathComponent(name)
    try renderIcon(px: px).write(to: url)
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleExecutable</key>
  <string>${APP_NAME}</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundleDisplayName</key>
  <string>${APP_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
EOF

echo "==> Ad-hoc signing ${APP_BUNDLE}..."
codesign --force --deep --sign - "$APP_BUNDLE"

SIZE="$(du -sh "$APP_BUNDLE" | awk '{print $1}')"
echo "==> Done: ${APP_BUNDLE} (${SIZE})"
