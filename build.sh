#!/bin/bash
# build/PanelPad.app 을 만든다. Xcode 없이 명령줄 개발 도구만 쓴다.
#   ./build.sh            빌드하고 자체 시험을 돌린다
#   ./build.sh --install  위에 더해 ~/Applications 로 복사한다 (실행 중이면 먼저 종료해야 한다)
#   ./build.sh --dmg      위에 더해 배포용 dist/PanelPad-<버전>-<종류>.dmg 를 만든다
# 빌드하는 Mac 의 종류(Apple Silicon 이면 arm64, Intel 이면 x86_64)에 맞춰, macOS 13 부터 실행되게 빌드한다.
# 배포하는 것은 Apple Silicon 용뿐이다. Intel 용은 실제 Intel Mac 에서 시험하지 못해 올리지 않는다.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/PanelPad.app
VERSION=0.1.0
MIN_OS=13.0
ARCH=$(uname -m)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# 아이콘은 tools/make-icon.swift 로 그린 것을 iconutil 로 묶어 Resources/AppIcon.icns 에 넣어 두었다.
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# 대상 버전을 적지 않으면 빌드하는 Mac 의 macOS 버전이 최소 버전이 되어 버린다.
swiftc -O -swift-version 5 -module-name PanelPad -target "$ARCH-apple-macos$MIN_OS" -o "$APP/Contents/MacOS/PanelPad" Sources/*.swift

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
    <string>$MIN_OS</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
PLIST

# 이 Mac 에서만 쓰는 임시 서명. 다시 빌드하면 서명이 바뀌어 권한을 다시 허용해야 한다.
codesign --force --sign - "$APP"
echo "빌드 완료: $APP"

"$APP/Contents/MacOS/PanelPad" --selftest

if [[ "${1:-}" == "--dmg" ]]; then
    # 받은 사람이 앱을 응용 프로그램 폴더로 끌어다 놓을 수 있게, 앱과 그 폴더의 바로가기를 함께 담는다.
    # 창의 모양(바탕 그림, 아이콘 자리)을 적어 넣어야 하므로 먼저 쓸 수 있는 이미지에 담았다가 압축한다.
    DMG="dist/PanelPad-$VERSION-$ARCH.dmg"
    VOLUME="PanelPad $VERSION"          # 창의 제목 막대에 이 이름이 보인다
    RW=build/rw.dmg
    rm -rf "$RW" "$DMG"
    mkdir -p dist
    # 외장 디스크 안의 폴더에는 붙이지 못하는 경우가 있어 임시 폴더에 붙인다.
    MOUNT=$(mktemp -d "${TMPDIR:-/tmp}/panelpad-dmg.XXXXXX")
    hdiutil create -quiet -size 16m -fs HFS+ -volname "$VOLUME" "$RW"
    hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$MOUNT" "$RW"
    cp -R "$APP" "$MOUNT/PanelPad.app"
    ln -s /Applications "$MOUNT/Applications"
    mkdir "$MOUNT/.background"
    # 바탕 그림과 바로가기 아이콘은 tools/make-dmg-background.swift 로 그려 Resources 에 넣어 두었다.
    cp Resources/dmg-background.tiff "$MOUNT/.background/background.tiff"
    # 아래 오른쪽 구석의 GitHub 단추: 이름이 빈칸 하나인 인터넷 바로가기.
    swift tools/dmg-link.swift "$MOUNT/ " "https://github.com/NekoNyaru/PanelPad" Resources/dmg-link.png
    python3 tools/dmg-layout.py "$MOUNT" "$VOLUME"
    rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes"
    hdiutil detach -quiet "$MOUNT"
    hdiutil convert -quiet "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG"
    rm -f "$RW"
    rmdir "$MOUNT"
    echo "배포 파일: $DMG"
    shasum -a 256 "$DMG"
fi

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
