#!/bin/bash
# build/PanelPad.app 을 만든다. Xcode 없이 명령줄 개발 도구만 쓴다.
#   ./build.sh            빌드하고 자체 시험을 돌린다
#   ./build.sh --install  위에 더해 ~/Applications 로 복사한다 (실행 중이면 먼저 종료해야 한다)
set -euo pipefail
cd "$(dirname "$0")"
APP=build/PanelPad.app
VERSION=0.1.0

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# 아이콘은 tools/make-icon.swift 로 그린 것을 iconutil 로 묶어 Resources/AppIcon.icns 에 넣어 두었다.
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
swiftc -O -swift-version 5 -o "$APP/Contents/MacOS/PanelPad" Sources/*.swift

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>io.github.nekonyaru.panelpad</string>
    <key>CFBundleName</key>
    <string>PanelPad</string>
    <key>CFBundleExecutable</key>
    <string>PanelPad</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
PLIST

# 이 Mac 에서만 쓰는 임시 서명. 다시 빌드하면 서명이 바뀌어 권한을 다시 허용해야 한다.
codesign --force --sign - "$APP"
echo "빌드 완료: $APP"

"$APP/Contents/MacOS/PanelPad" --selftest

if [[ "${1:-}" == "--install" ]]; then
    DEST="$HOME/Applications/PanelPad.app"
    if pgrep -x PanelPad >/dev/null; then
        echo "PanelPad 가 실행 중입니다. 메뉴에서 종료한 뒤 다시 실행하세요." >&2
        exit 1
    fi
    rm -rf "$DEST"
    cp -R "$APP" "$DEST"
    echo "설치 완료: $DEST"
fi
