#!/bin/bash
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d /private/tmp/Leaf.XXXXXXXX); A="$stage/译叶.app/Contents"
E="$A/PlugIns/Letterleaf.appex/Contents"
mkdir -p "$A/MacOS" "$E/MacOS" "$A/Resources"
function bundle(){
cat > "$1/Info.plist" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.letterleaf.reader$2</string>
<key>CFBundleName</key><string>译叶</string>
<key>CFBundleDisplayName</key><string>译叶</string>
<key>CFBundleExecutable</key><string>$3</string>
<key>CFBundlePackageType</key><string>$4</string>
<key>CFBundleShortVersionString</key><string>2.0.0</string>
<key>CFBundleVersion</key><string>10</string>
<key>LSMinimumSystemVersion</key><string>27.3</string>
$5
</dict></plist>
XML
}
bundle "$E" .mail LeafMail 'XPC!' '<key>NSExtension</key><dict>
<key>NSExtensionAttributes</key><dict><key>MEExtensionCapabilities</key><array><string>MEMessageSecurityHandler</string></array></dict>
<key>NSExtensionPointIdentifier</key><string>com.apple.email.extension</string>
<key>NSExtensionPrincipalClass</key><string>LeafExtension</string></dict>'
bundle "$A" '' Letterleaf APPL '<key>LSUIElement</key><true/><key>NSAccessibilityUsageDescription</key><string>切换译文时恢复邮件正文的阅读位置。</string><key>NSAppleEventsUsageDescription</key><string>仅在你点按翻译时读取邮件 App 中选中的邮件，用于本机翻译。</string><key>NSPrincipalClass</key><string>NSApplication</string><key>CFBundleIconFile</key><string>Leaf</string>'
swiftc -O -import-objc-header Notify.h -application-extension -parse-as-library -module-name LeafMail Core.swift Extension.swift -Xlinker -e -Xlinker _NSExtensionMain -framework Foundation -o "$E/MacOS/LeafMail"
codesign -fs - --entitlements sandbox.plist "${E%/Contents}"
swiftc -O -import-objc-header Notify.h Core.swift Position.swift App.swift -o "$A/MacOS/Letterleaf"
if [ -f Leaf.icns ];then cp Leaf.icns "$A/Resources/";fi
codesign -fs - "${A%/Contents}"
codesign --verify --deep --strict "${A%/Contents}"
echo "$stage"
ditto "$stage/译叶.app" "../译叶.app"
