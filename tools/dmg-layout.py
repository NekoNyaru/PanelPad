#!/usr/bin/env python3
"""배포용 디스크 이미지를 열었을 때의 창 모양을 정한다: 창 크기, 바탕 그림, 아이콘 자리.

    python3 tools/dmg-layout.py <마운트한 폴더> <볼륨 이름>

Finder 는 창 모양을 폴더 안의 .DS_Store 파일에 적어 둔다. 보통은 Finder 를 스크립트로 조종해 그 파일을
만들게 하지만, 그러려면 Finder 제어 권한이 필요하고 창이 화면에 뜬다. 여기서는 그 파일을 직접 쓴다.
macOS 에 들어 있는 python3 의 기본 모듈만 쓴다.

아이콘 자리는 tools/make-dmg-background.swift 의 Layout 과 맞춰야 한다.
"""
import os
import plistlib
import struct
import sys

WINDOW = (620, 380)                 # 창 안쪽 크기. 바탕 그림은 아래로 조금 더 길다
TITLE_BAR = 32                      # 창 크기에는 제목 막대가 들어간다. macOS 판에 따라 28~32 이고, 모자라면 창이 스크롤될 수 있어 큰 쪽을 쓴다
ORIGIN = (220, 140)                 # 창이 뜨는 자리
ICON_SIZE = 84
TEXT_SIZE = 11                      # 10~16 만 된다. 이 밖의 값을 적으면 Finder 가 창 모양 전체를 무시한다
LINK = " "                          # GitHub 바로가기. 이름이 빈칸 하나라 창에서는 아이콘만 보인다(tools/dmg-link.swift)
SIDE, BOTTOM = 24, 39               # 창 구석에서 바로가기의 아이콘 판까지(바탕 그림의 Layout.side, Layout.bottom 과 같다)
# 아이콘의 가운데. 바로가기의 아이콘은 판 한가운데에 작은 단추가 그려져 있다. 판을 창 구석으로 더 밀면 창이 스크롤된다.
ICONS = {"PanelPad.app": (188, 162), "Applications": (432, 162),
         LINK: (WINDOW[0] - SIDE - ICON_SIZE // 2, WINDOW[1] - BOTTOM - ICON_SIZE // 2)}
BACKGROUND = ".background/background.tiff"

MAC_EPOCH = 2082844800              # 1904-01-01 부터 1970-01-01 까지의 초


def tag(number, data):
    """별칭 레코드의 덧붙임 항목 하나. 길이가 홀수면 0 하나로 채운다."""
    return struct.pack(">hH", number, len(data)) + data + (b"\0" if len(data) % 2 else b"")


def alias(root, volume, relative):
    """root(마운트한 폴더) 안의 파일 relative 를 가리키는 별칭 레코드(version 2).

    Finder 는 바탕 그림을 경로가 아니라 이 레코드로 기억한다.
    """
    path = os.path.join(root, relative)
    folder, name = os.path.split(relative)
    st, parent, vol = os.stat(path), os.stat(os.path.dirname(path)), os.stat(root)
    vol_date, file_date = vol.st_birthtime + MAC_EPOCH, st.st_birthtime + MAC_EPOCH
    body = struct.pack(
        ">h28pI2shI64pII4s4shhI2s10s",
        0,                                   # 파일
        volume.encode("mac_roman"), int(vol_date), b"H+", 0,
        parent.st_ino, name.encode("mac_roman"), st.st_ino, int(file_date),
        b"\0\0\0\0", b"\0\0\0\0", -1, -1, 0, b"\0\0", b"\0" * 10)
    body += tag(0, os.path.basename(folder).encode("mac_roman"))
    body += tag(16, struct.pack(">Q", int(vol_date * 65536)))
    body += tag(17, struct.pack(">Q", int(file_date * 65536)))
    body += tag(1, struct.pack(">I", parent.st_ino))
    body += tag(2, ":".join([volume] + relative.split("/")).encode("mac_roman"))
    body += tag(14, struct.pack(">H", len(name)) + name.encode("utf-16-be"))
    body += tag(15, struct.pack(">H", len(volume)) + volume.encode("utf-16-be"))
    body += tag(18, ("/" + relative).encode("utf-8"))
    body += tag(19, ("/Volumes/" + volume).encode("utf-8"))
    body += struct.pack(">hH", -1, 0)
    return struct.pack(">4sHH", b"\0\0\0\0", len(body) + 8, 2) + body


def record(name, code, kind, data):
    """.DS_Store 의 레코드 하나: 파일 이름, 항목 이름(4글자), 값의 종류, 값."""
    out = struct.pack(">I", len(name)) + name.encode("utf-16-be") + code + kind
    if kind == b"blob":
        return out + struct.pack(">I", len(data)) + data
    if kind == b"long":
        return out + struct.pack(">I", data)
    if kind == b"type":
        return out + data
    raise ValueError(kind)


def ds_store(records):
    """레코드 몇 개가 든 .DS_Store 파일. 블록 셋으로 이루어진다: 0 = 블록 목록, 1 = 나무의 머리, 2 = 레코드가 든 잎.

    파일은 크기가 2의 거듭제곱인 블록으로 나뉘고, 블록의 주소는 (자리 | 크기의 지수)로 적는다.
    자리는 파일 맨 앞 4바이트 뒤부터 센다.
    """
    records = sorted(records, key=lambda r: (r[0].lower(), r[1]))
    leaf = struct.pack(">II", 0, len(records)) + b"".join(record(*r) for r in records)
    if len(leaf) > 0x1000:
        raise ValueError("records do not fit in one node")
    head = struct.pack(">IIIII", 2, 0, len(records), 1, 0x1000)          # 뿌리 블록 번호, 높이, 레코드 수, 마디 수, 마디 크기

    root_at, root_bits = 0x2000, 11
    addresses = [root_at | root_bits, 0x20 | 5, 0x1000 | 12]
    # 쓰지 않는 자리: 크기별 목록. 위의 세 블록과 머리말(0x00~0x20)을 뺀 나머지.
    free = {n: [] for n in range(32)}
    for n in range(6, 11):
        free[n] = [1 << n]
    free[11] = [0x800, 0x2800]
    free[12] = [0x3000]
    for n in range(14, 31):
        free[n] = [1 << n]
    root = struct.pack(">II", len(addresses), 0)
    root += b"".join(struct.pack(">I", a) for a in addresses) + b"\0" * (4 * (256 - len(addresses)))
    root += struct.pack(">I", 1) + bytes([4]) + b"DSDB" + struct.pack(">I", 1)
    for n in range(32):
        root += struct.pack(">I", len(free[n])) + b"".join(struct.pack(">I", a) for a in free[n])
    if len(root) > 1 << root_bits:
        raise ValueError("block list too large")

    body = bytearray(root_at + (1 << root_bits))
    body[0:32] = struct.pack(">4sIII16s", b"Bud1", root_at, 1 << root_bits, root_at, b"\0" * 16)
    body[0x20:0x20 + len(head)] = head
    body[0x1000:0x1000 + len(leaf)] = leaf
    body[root_at:root_at + len(root)] = root
    return struct.pack(">I", 1) + bytes(body)


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: dmg-layout.py <mounted folder> <volume name>")
    root, volume = sys.argv[1], sys.argv[2]
    for name in list(ICONS) + [BACKGROUND]:
        if not os.path.lexists(os.path.join(root, name)):
            sys.exit("missing in the image: " + name)

    binary = plistlib.FMT_BINARY
    window = plistlib.dumps({
        "ContainerShowSidebar": False, "PreviewPaneVisibility": False, "ShowPathbar": False, "ShowSidebar": False,
        "ShowStatusBar": False, "ShowTabView": False, "ShowToolbar": False, "SidebarWidth": 0,
        "WindowBounds": "{{%d, %d}, {%d, %d}}" % (ORIGIN[0], ORIGIN[1], WINDOW[0], WINDOW[1] + TITLE_BAR),
    }, fmt=binary)
    view = plistlib.dumps({
        "viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": float(ICON_SIZE), "textSize": float(TEXT_SIZE),
        "labelOnBottom": True, "showIconPreview": False, "showItemInfo": False,
        "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 1.0,          # 간격이 크면 아이콘 둘레의 여백도 커져 창이 스크롤된다 "scrollPositionX": 0.0, "scrollPositionY": 0.0,
        "backgroundType": 2, "backgroundColorRed": 0.118, "backgroundColorGreen": 0.118, "backgroundColorBlue": 0.118,
        "backgroundImageAlias": alias(root, volume, BACKGROUND),
    }, fmt=binary)
    records = [
        (".", b"bwsp", b"blob", window),
        (".", b"icvl", b"type", b"icnv"),          # 아이콘 보기로 연다
        (".", b"icvp", b"blob", view),
        (".", b"vSrn", b"long", 1),
    ]
    for name, (x, y) in ICONS.items():
        records.append((name, b"Iloc", b"blob", struct.pack(">IIII", x, y, 0xFFFFFFFF, 0xFFFF0000)))
    with open(os.path.join(root, ".DS_Store"), "wb") as out:
        out.write(ds_store(records))


if __name__ == "__main__":
    main()
