import AppKit

// 배포용 디스크 이미지(.dmg)를 열었을 때 창에 보이는 그림 두 가지를 코드로 그린다.
//   swift tools/make-dmg-background.swift <폴더>
//       <폴더>/dmg-background.png, dmg-background@2x.png   창 바탕
//       <폴더>/dmg-link.png                                 GitHub 바로가기의 아이콘(작은 유리 단추)
//   그다음:
//       tiffutil -cathidpicheck <폴더>/dmg-background.png <폴더>/dmg-background@2x.png -out Resources/dmg-background.tiff
//       cp <폴더>/dmg-link.png Resources/dmg-link.png
//
// 모양: 색 없는 짙은 바탕에 뒤가 비치는 평평한 칸(광택 없이 가는 테두리만). 가운데 위에 앱 이름, 왼쪽 칸에 앱, 오른쪽 칸에 응용 프로그램 폴더,
// 그 사이에 화살표. 아래 왼쪽에 라이선스, 아래 오른쪽에 GitHub 단추가 같은 줄에 놓인다.
// 아이콘과 그 이름은 Finder 가 그린다(자리는 tools/dmg-layout.py 가 정한다). 숫자를 바꾸면 그쪽도 함께 바꾼다.
//
// 바탕 그림은 한 장뿐이라 보는 사람의 언어에 따라 바꿀 수 없다. 그래서 글은 앱 이름과 라이선스만 둔다.

enum Layout {
    static let size = CGSize(width: 620, height: 380)        // 창 안쪽 크기(포인트)
    static let icon: CGFloat = 84                            // Finder 가 그리는 아이콘의 크기
    static let app = CGPoint(x: 188, y: 162)                 // 앱 아이콘의 가운데(왼쪽 위가 원점)
    static let folder = CGPoint(x: 432, y: 162)              // 응용 프로그램 폴더 아이콘의 가운데
    static let tile = CGSize(width: 132, height: 142)        // 아이콘과 이름이 들어가는 칸
    static let tileTop: CGFloat = 58                         // 칸의 위쪽 끝이 아이콘 가운데보다 이만큼 위
    // 구석 여백: 창 가장자리에서 GitHub 바로가기의 아이콘 판(Layout.icon 크기의 네모)까지.
    // 단추는 그 판의 한가운데에 있다. Finder 는 바로가기를 고르면 판 전체에 테두리를 그리므로, 단추가 가운데에 있어야 테두리가 단추를 고르게 감싼다.
    // 판을 창 구석으로 더 밀 수는 없다. 판 둘레에 Finder 가 여백을 두고, 아래에는 (빈) 이름 자리도 잡아 두는데(이름 글자 11포인트일 때 약 37포인트),
    // 그 자리가 창 밖으로 나가면 창이 스크롤된다.
    static let side: CGFloat = 24
    static let bottom: CGFloat = 39
    /// 그림은 창보다 이만큼 길게 그린다. 제목 막대의 높이가 macOS 판마다 달라(28~32) 창 아래로 몇 포인트가 더 보일 수 있다.
    static let spare: CGFloat = 16
    static let button: CGFloat = 38                          // GitHub 단추의 지름
    /// 단추의 가운데(= 아이콘 판의 가운데). 라이선스 글도 이 높이에 맞춘다.
    static var buttonCenter: CGPoint { CGPoint(x: size.width - side - icon / 2, y: size.height - bottom - icon / 2) }
    /// 창의 옆 가장자리에서 단추까지. 라이선스 글도 왼쪽에서 이만큼 떨어뜨려 양쪽을 맞춘다.
    static var edge: CGFloat { side + (icon - button) / 2 }
}

let license = "MIT License  ·  © 2026 NekoNyaru"

/// GitHub 마크(Invertocat). 16×16 좌표의 한 줄짜리 그림이다.
let githubMark = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" width="512" height="512"><path fill="#ffffff" d="M8 0c4.42 0 8 3.58 8 8a8.013 8.013 0 0 1-5.45 7.59c-.4.08-.55-.17-.55-.38 0-.27.01-1.13.01-2.2 0-.75-.25-1.23-.54-1.48 1.78-.2 3.65-.88 3.65-3.95 0-.88-.31-1.59-.82-2.15.08-.2.36-1.02-.08-2.12 0 0-.67-.22-2.2.82-.64-.18-1.32-.27-2-.27-.68 0-1.36.09-2 .27-1.53-1.03-2.2-.82-2.2-.82-.44 1.1-.16 1.92-.08 2.12-.51.56-.82 1.28-.82 2.15 0 3.06 1.86 3.75 3.64 3.95-.23.2-.44.55-.51 1.07-.46.21-1.61.55-2.33-.66-.15-.24-.6-.83-1.23-.82-.67.01-.27.38.01.53.34.19.73.9.82 1.13.16.45.68 1.31 2.69.94 0 .67.01 1.3.01 1.49 0 .21-.15.45-.55.38A7.995 7.995 0 0 1 0 8c0-4.42 3.58-8 8-8Z"/></svg>
"""

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func gray(_ white: CGFloat, _ alpha: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [white, white, white, alpha])! }
func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient { CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)! }

/// 칸 하나: 뒤가 비치는 평평한 면에 가는 테두리. 광택, 그라데이션, 그림자는 쓰지 않는다.
/// white 는 면에 흰색을 얼마나 섞는지(0~1).
func pane(_ ctx: CGContext, white: CGFloat, _ path: (CGFloat) -> CGPath) {
    ctx.addPath(path(0))
    ctx.setFillColor(gray(1, white))
    ctx.fillPath()
    ctx.addPath(path(0.5))
    ctx.setStrokeColor(gray(1, 0.16))
    ctx.setLineWidth(1)
    ctx.strokePath()
}

/// 왼쪽 위가 원점인 그림판을 만들어 그리고 PNG 로 저장한다.
func render(width: CGFloat, height: CGFloat, scale: CGFloat, to path: String, _ body: (CGContext) -> Void) -> Bool {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: rep) else { return false }
    let ctx = context.cgContext
    ctx.translateBy(x: 0, y: height * scale)
    ctx.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    body(ctx)
    NSGraphicsContext.restoreGraphicsState()
    rep.size = NSSize(width: width, height: height)      // 다 그린 뒤에 정한다. 먼저 정하면 그림판이 배율을 한 번 더 곱한다.
    guard let data = rep.representation(using: .png, properties: [:]) else { return false }
    return (try? data.write(to: URL(fileURLWithPath: path))) != nil
}

func background(_ ctx: CGContext) {
    let size = CGSize(width: Layout.size.width, height: Layout.size.height + Layout.spare)
    // 바탕: 위 왼쪽이 아주 조금 밝은 짙은 회색. 칸 뒤로 은은하게 비칠 만큼만 변화를 준다.
    ctx.drawLinearGradient(gradient([gray(0.155), gray(0.095)], [0, 1]), start: .zero, end: CGPoint(x: size.width, y: size.height),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    // 아이콘이 놓일 두 칸.
    for center in [Layout.app, Layout.folder] {
        let r = CGRect(x: center.x - Layout.tile.width / 2, y: center.y - Layout.tileTop, width: Layout.tile.width, height: Layout.tile.height)
        // 아이콘의 이름은 Finder 가 그리는데, 바탕을 따로 정한 창에서는 화면 모드나 바탕 밝기와 상관없이 검은색이다
        // (macOS 27.2 에서 확인). 그 색은 바꿀 수 없어서, 검은 글씨가 또렷이 읽히도록 칸을 밝게 둔다.
        pane(ctx, white: 0.58) { CGPath(roundedRect: r.insetBy(dx: $0, dy: $0), cornerWidth: 24 - $0, cornerHeight: 24 - $0, transform: nil) }
    }

    // 두 칸 사이의 화살표(칸의 가운데 높이).
    let y = Layout.app.y - Layout.tileTop + Layout.tile.height / 2
    let x0 = Layout.app.x + Layout.tile.width / 2 + 26, x1 = Layout.folder.x - Layout.tile.width / 2 - 26
    ctx.setStrokeColor(gray(1, 0.62))
    ctx.setLineWidth(3)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: x0, y: y))
    ctx.addLine(to: CGPoint(x: x1, y: y))
    ctx.move(to: CGPoint(x: x1 - 11, y: y - 10))
    ctx.addLine(to: CGPoint(x: x1, y: y))
    ctx.addLine(to: CGPoint(x: x1 - 11, y: y + 10))
    ctx.strokePath()

    // 가운데 위: 앱 이름.
    let centered = NSMutableParagraphStyle()
    centered.alignment = .center
    NSAttributedString(string: "PanelPad", attributes: [.font: NSFont.systemFont(ofSize: 22, weight: .semibold), .kern: 0.2, .paragraphStyle: centered,
                                                        .foregroundColor: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)])
        .draw(in: NSRect(x: 0, y: 34, width: Layout.size.width, height: 30))

    // 아래 왼쪽: 라이선스. 오른쪽의 단추와 가운데 높이, 가장자리 여백을 맞춘다.
    let text = NSAttributedString(string: license, attributes: [.font: NSFont.systemFont(ofSize: 12),
                                                                .foregroundColor: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.52)])
    text.draw(at: NSPoint(x: Layout.edge, y: Layout.buttonCenter.y - text.size().height / 2))
}

/// GitHub 바로가기의 아이콘. Finder 는 창 안의 아이콘을 모두 같은 크기(Layout.icon)로 그리므로,
/// 그 크기의 투명한 판 한가운데에 작은 단추를 그린다.
/// (구석에 붙여 그리면 창 구석에 더 가까이 둘 수 있지만, 바로가기를 골랐을 때 Finder 가 판 전체에 그리는 테두리가 단추와 어긋나 보인다.)
func linkIcon(_ ctx: CGContext) {
    let d = Layout.button, canvas = Layout.icon
    let r = CGRect(x: (canvas - d) / 2, y: (canvas - d) / 2, width: d, height: d)
    pane(ctx, white: 0.30) { CGPath(ellipseIn: r.insetBy(dx: $0, dy: $0), transform: nil) }      // 흰 마크가 잘 보이게 칸보다 어둡게
    guard let mark = NSImage(data: Data(githubMark.utf8)) else { return }
    let m = d * 0.58
    mark.draw(in: NSRect(x: r.midX - m / 2, y: r.midY - m / 2, width: m, height: m), from: .zero, operation: .sourceOver, fraction: 1,
              respectFlipped: true, hints: nil)
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-dmg-background <folder>\n".utf8))
    exit(2)
}
let folder = CommandLine.arguments[1]
let ok = render(width: Layout.size.width, height: Layout.size.height + Layout.spare, scale: 1, to: folder + "/dmg-background.png", background)
    && render(width: Layout.size.width, height: Layout.size.height + Layout.spare, scale: 2, to: folder + "/dmg-background@2x.png", background)
    && render(width: Layout.icon, height: Layout.icon, scale: 1024 / Layout.icon, to: folder + "/dmg-link.png", linkIcon)
exit(ok ? 0 : 1)
