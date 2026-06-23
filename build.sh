#!/bin/bash
# 编译 SwiftUI 源码并打包成 macOS .app
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="PDF翻译器"
EXEC_NAME="PDFTranslator"
BUNDLE_ID="com.local.pdftranslator"
BUILD_DIR="build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"

echo "==> 清理"
rm -rf "$BUILD_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

echo "==> 编译 Swift"
SDK="$(xcrun --show-sdk-path --sdk macosx)"
xcrun swiftc \
    -O \
    -parse-as-library \
    -sdk "$SDK" \
    -target arm64-apple-macos14.0 \
    -framework SwiftUI -framework AppKit \
    -o "$APP_DIR/Contents/MacOS/$EXEC_NAME" \
    src/App.swift

echo "==> 写 Info.plist"
cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>     <string>$APP_NAME</string>
    <key>CFBundleExecutable</key>      <string>$EXEC_NAME</string>
    <key>CFBundleIdentifier</key>      <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>         <string>1.0</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>LSMinimumSystemVersion</key>  <string>14.0</string>
    <key>NSHighResolutionCapable</key> <true/>
    <key>NSPrincipalClass</key>        <string>NSApplication</string>
    <key>CFBundleIconFile</key>        <string>AppIcon</string>
</dict>
</plist>
PLIST

echo "==> 拷贝图标"
if [ -f AppIcon.icns ]; then
    cp AppIcon.icns "$APP_DIR/Contents/Resources/AppIcon.icns"
else
    echo "  (未找到 AppIcon.icns，使用系统默认图标)"
fi

echo "==> 代码签名（ad-hoc，便于本机直接运行）"
codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || echo "  (跳过签名)"

echo "==> 完成: $APP_DIR"
