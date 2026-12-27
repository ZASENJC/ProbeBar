#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ProbeBar"
BUNDLE_ID="me.probebar.app"
VERSION="1.0.0"
UNIVERSAL=false
PACKAGE_DIST=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --universal)
      UNIVERSAL=true
      shift
      ;;
    --package)
      PACKAGE_DIST=true
      shift
      ;;
    --version)
      VERSION="${2#v}"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      echo "Usage: $0 [--universal] [--package] [--version 1.0.0]" >&2
      exit 1
      ;;
  esac
done

BUILD_DIR="$ROOT_DIR/build"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$ROOT_DIR"

SDK_VER="$(xcrun --show-sdk-version 2>/dev/null || echo 15.0)"

stamp_sdk_version() {
  local bin="$1"
  if lipo -archs "$bin" 2>/dev/null | grep -q ' '; then
    local archs tmp_slices=()
    archs="$(lipo -archs "$bin")"
    for arch in $archs; do
      local slice="${bin}.${arch}"
      lipo "$bin" -thin "$arch" -output "$slice"
      vtool -set-build-version macos 14.0 "$SDK_VER" -replace -output "$slice" "$slice"
      tmp_slices+=("$slice")
    done
    lipo -create "${tmp_slices[@]}" -output "$bin"
    rm -f "${tmp_slices[@]}"
  else
    vtool -set-build-version macos 14.0 "$SDK_VER" -replace -output "$bin" "$bin"
  fi
}

if [[ "$UNIVERSAL" == "true" ]]; then
  echo "==> Building universal release binary (arm64 + x86_64)..."
  swift build -c release --arch arm64 --arch x86_64
  BIN_PATH="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/${APP_NAME}"
  ARCH_TAG="universal"
else
  echo "==> Building release binary (${APP_NAME})..."
  swift build -c release
  BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
  ARCH_TAG="$(uname -m)"
fi

if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: release binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "==> Assembling ${APP_BUNDLE} (version ${VERSION}, SDK ${SDK_VER})..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/${APP_NAME}"
strip -x "$MACOS_DIR/${APP_NAME}" 2>/dev/null || true

# SwiftPM stamps LC_BUILD_VERSION.sdk with the package deployment target (14.0),
# which makes macOS 26+ run the binary in legacy compatibility mode without
# Liquid Glass. Stamp the actual macOS SDK version on each architecture slice.
stamp_sdk_version "$MACOS_DIR/${APP_NAME}"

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

    // Monochrome black/charcoal gradient squircle
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: corner, yRadius: corner)
    let grad = NSGradient(colors: [
        NSColor(calibratedWhite: 0.16, alpha: 1.0),
        NSColor(calibratedWhite: 0.04, alpha: 1.0),
    ])!
    grad.draw(in: bgPath, angle: -90)

    // Subtle monochrome inner rim highlight
    NSColor.white.withAlphaComponent(0.16).setStroke()
    bgPath.lineWidth = max(1, s * 0.012)
    bgPath.stroke()

    // Centered monitor frame (no stand)
    let bezelW = s * 0.62
    let bezelH = s * 0.45
    let bezelX = (s - bezelW) / 2
    let bezelY = (s - bezelH) / 2
    let bezelRect = NSRect(x: bezelX, y: bezelY, width: bezelW, height: bezelH)
    let bezelPath = NSBezierPath(roundedRect: bezelRect, xRadius: s * 0.075, yRadius: s * 0.075)
    NSColor.white.withAlphaComponent(0.06).setFill()
    bezelPath.fill()
    NSColor.white.withAlphaComponent(0.95).setStroke()
    bezelPath.lineWidth = max(1.5, s * 0.044)
    bezelPath.stroke()

    // Pure white cloud centered inside the monitor screen
    let cx = s * 0.5
    let cloud = NSBezierPath()
    let baseY = bezelY + bezelH * 0.27
    cloud.appendOval(in: NSRect(x: cx - s * 0.155, y: baseY, width: s * 0.132, height: s * 0.132))
    cloud.appendOval(in: NSRect(x: cx - s * 0.085, y: baseY + s * 0.032, width: s * 0.175, height: s * 0.175))
    cloud.appendOval(in: NSRect(x: cx + s * 0.032, y: baseY, width: s * 0.122, height: s * 0.122))
    cloud.appendRect(NSRect(x: cx - s * 0.09, y: baseY, width: s * 0.185, height: s * 0.075))
    NSColor.white.setFill()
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
  <key>DTPlatformName</key>
  <string>macosx</string>
  <key>DTPlatformVersion</key>
  <string>${SDK_VER}</string>
  <key>DTSDKName</key>
  <string>macosx${SDK_VER}</string>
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
echo "==> Built: ${APP_BUNDLE} (${SIZE}, archs: $(lipo -archs "$MACOS_DIR/${APP_NAME}"))"

if [[ "$PACKAGE_DIST" == "true" ]]; then
  mkdir -p "$DIST_DIR"
  ZIP_PATH="$DIST_DIR/${APP_NAME}-${VERSION}-macOS-${ARCH_TAG}.zip"
  DMG_PATH="$DIST_DIR/${APP_NAME}-${VERSION}-macOS-${ARCH_TAG}.dmg"
  DMG_STAGE="$BUILD_DIR/dmg-stage"

  echo "==> Packaging ZIP: ${ZIP_PATH}"
  rm -f "$ZIP_PATH"
  ditto -c -k --keepParent "$APP_BUNDLE" "$ZIP_PATH"

  echo "==> Packaging DMG: ${DMG_PATH}"
  rm -rf "$DMG_STAGE" "$DMG_PATH"
  mkdir -p "$DMG_STAGE"
  cp -R "$APP_BUNDLE" "$DMG_STAGE/"
  ln -s /Applications "$DMG_STAGE/Applications"
  hdiutil create \
    -volname "${APP_NAME} ${VERSION}" \
    -srcfolder "$DMG_STAGE" \
    -ov -format UDZO \
    "$DMG_PATH" >/dev/null
  rm -rf "$DMG_STAGE"

  ls -lh "$ZIP_PATH" "$DMG_PATH"
fi
