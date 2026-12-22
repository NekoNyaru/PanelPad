import AppKit

// 배포용 디스크 이미지(.dmg)를 열었을 때 창 바탕에 깔리는 그림을 코드로 그린다.
//   swift tools/make-dmg-background.swift <폴더>
//       <폴더>/dmg-background.png, dmg-background@2x.png 를 만든다.
//       그다음: tiffutil -cathidpicheck <폴더>/dmg-background.png <폴더>/dmg-background@2x.png -out Resources/dmg-background.tiff
//
// 모양은 앱의 권한 안내 창을 따른다: 어두운 바탕, 왼쪽 위의 흰 제목, 둥근 칸 안의 아이콘.
// 왼쪽 칸에 앱, 오른쪽 칸에 응용 프로그램 폴더가 놓이고 그 사이에 화살표가 있다.
// 아이콘과 그 이름은 Finder 가 그린다(자리는 tools/dmg-layout.py 가 정한다). 여기서는 칸과 화살표, 설명만 그린다.
//
// 바탕 그림은 한 장뿐이라 보는 사람의 언어에 따라 바꿀 수 없다. 그래서 설명을 다섯 언어로 함께 적는다.
// 아이콘 이름은 Finder 가 화면 모드에 따라 흰색이나 검은색으로 그리므로, 칸은 두 색이 모두 읽히는 중간 회색으로 칠한다.

enum Layout {
    static let size = CGSize(width: 660, height: 420)        // 창 안쪽 크기(포인트)
    static let app = CGPoint(x: 190, y: 262)                 // 앱 아이콘의 가운데(왼쪽 위가 원점)
    static let folder = CGPoint(x: 470, y: 262)              // 응용 프로그램 폴더 아이콘의 가운데
    static let tile = CGSize(width: 168, height: 178)        // 아이콘과 이름이 들어가는 칸
    static let tileLift: CGFloat = 10                        // 칸이 아이콘 가운데보다 아래로 내려간 정도(이름 자리)
}

let headline = "Drag PanelPad into the Applications folder"
let others = [
    "PanelPad를 응용 프로그램 폴더로 끌어다 놓으세요",
    "PanelPad を「アプリケーション」フォルダにドラッグしてください",
    "将 PanelPad 拖到“应用程序”文件夹",
    "將 PanelPad 拖到「應用程式」檔案夾",
]

func gray(_ white: CGFloat, _ alpha: CGFloat = 1) -> NSColor { NSColor(srgbRed: white, green: white, blue: white, alpha: alpha) }

func draw(scale: CGFloat, to path: String) -> Bool {
    let w = Int(Layout.size.width * scale), h = Int(Layout.size.height * scale)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: rep) else { return false }
    rep.size = Layout.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let ctx = context.cgContext
    // 왼쪽 위를 원점으로 쓴다.
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

    gray(0.118).setFill()
    NSRect(origin: .zero, size: Layout.size).fill()

    // 설명: 영어 제목 한 줄, 그 아래 나머지 네 언어.
    let left: CGFloat = 30
    NSAttributedString(string: headline, attributes: [.font: NSFont.systemFont(ofSize: 19, weight: .bold), .foregroundColor: gray(1)])
        .draw(at: NSPoint(x: left, y: 26))
    for (i, line) in others.enumerated() {
        NSAttributedString(string: line, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .regular), .foregroundColor: gray(0.66)])
            .draw(at: NSPoint(x: left, y: 60 + CGFloat(i) * 18))
    }

    // 아이콘이 놓일 두 칸.
    for center in [Layout.app, Layout.folder] {
        let rect = NSRect(x: center.x - Layout.tile.width / 2, y: center.y - Layout.tile.height / 2 + Layout.tileLift,
                          width: Layout.tile.width, height: Layout.tile.height)
        gray(0.43).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 22, yRadius: 22).fill()
    }

    // 두 칸 사이의 화살표.
    let y = Layout.app.y + Layout.tileLift, x0 = Layout.app.x + Layout.tile.width / 2 + 26, x1 = Layout.folder.x - Layout.tile.width / 2 - 26
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: x0, y: y))
    arrow.line(to: NSPoint(x: x1, y: y))
    arrow.move(to: NSPoint(x: x1 - 15, y: y - 13))
    arrow.line(to: NSPoint(x: x1, y: y))
    arrow.line(to: NSPoint(x: x1 - 15, y: y + 13))
    arrow.lineWidth = 5
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    gray(0.72).setStroke()
    arrow.stroke()

    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else { return false }
    return (try? data.write(to: URL(fileURLWithPath: path))) != nil
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-dmg-background <folder>\n".utf8))
    exit(2)
}
let folder = CommandLine.arguments[1]
exit(draw(scale: 1, to: folder + "/dmg-background.png") && draw(scale: 2, to: folder + "/dmg-background@2x.png") ? 0 : 1)
