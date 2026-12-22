import AppKit

// 앱 아이콘을 코드로 그린다. 그림 파일이나 시스템 기호를 쓰지 않으므로 누구나 다시 만들 수 있다.
//   make-icon iconset A <폴더>   iconutil 에 넣을 .iconset 폴더를 만든다
//       그다음: iconutil -c icns -o Resources/AppIcon.icns <폴더>
//   make-icon mockups <폴더>     큰 그림과, Dock·목록 크기에서 어떻게 보이는지 한 장에 모은 그림을 만든다
// 좌표는 1024×1024 기준이고 원점은 왼쪽 아래다.

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
var pixelScale: CGFloat = 1   // 그리는 크기 / 1024. 그림자는 좌표 변환을 따르지 않아 직접 곱해 준다.

func hex(_ v: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: sRGB, components: [CGFloat((v >> 16) & 0xFF) / 255, CGFloat((v >> 8) & 0xFF) / 255, CGFloat(v & 0xFF) / 255, alpha])!
}

func linear(_ ctx: CGContext, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    let g = CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

/// macOS 아이콘 모양의 바탕(둥근 사각형 824, 그림자 포함). 위에서 아래로 색이 변한다.
func body(_ ctx: CGContext, top: CGColor, bottom: CGColor) {
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let path = CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * pixelScale), blur: 24 * pixelScale, color: hex(0x000000, 0.32))
    ctx.addPath(path)
    ctx.setFillColor(bottom)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    linear(ctx, [top, bottom], from: CGPoint(x: 0, y: 924), to: CGPoint(x: 0, y: 100))
    ctx.restoreGState()
}

func tip(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: CGColor) {
    ctx.setFillColor(color)
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

/// 손끝에서 아래로 사라지는 자국(위로 쓸어 올린 느낌).
func trail(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, length: CGFloat, _ rgb: UInt32, alpha: CGFloat) {
    let rect = CGRect(x: x - r, y: y - length, width: r * 2, height: length + r)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
    ctx.clip()
    linear(ctx, [hex(rgb, alpha), hex(rgb, 0)], from: CGPoint(x: x, y: y), to: CGPoint(x: x, y: y - length))
    ctx.restoreGState()
}

func ring(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, width: CGFloat, _ color: CGColor) {
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

let variants: [(key: String, name: String, draw: (CGContext) -> Void)] = [
    ("A", "스와이프", { ctx in
        body(ctx, top: hex(0x5B8FF9), bottom: hex(0x2438B0))
        for (x, y) in [(342.0, 610.0), (512.0, 700.0), (682.0, 610.0)] {
            trail(ctx, x, y, 70, length: 360, 0xFFFFFF, alpha: 0.55)
            tip(ctx, x, y, 70, hex(0xFFFFFF))
        }
    }),
]

func render(_ key: String, size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    pixelScale = CGFloat(size) / 1024
    ctx.scaleBy(x: pixelScale, y: pixelScale)
    variants.first { $0.key == key }!.draw(ctx)
    return ctx.makeImage()!
}

func write(_ image: CGImage, _ path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("저장 실패: \(path)") }
}

func text(_ ctx: CGContext, _ string: String, at point: CGPoint, size: CGFloat, bold: Bool = false, color: NSColor = .black) {
    let previous = NSGraphicsContext.current
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    let font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
    NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color]).draw(at: point)
    NSGraphicsContext.current = previous
}

/// 시안을 한 장에 모은다: 큰 그림, 그 아래 Dock·목록 크기(64, 32)를 밝은 바탕과 어두운 바탕에서.
func sheet() -> CGImage {
    let cell = 330, margin = 30, height = 560
    let width = margin * 2 + cell * variants.count
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(hex(0xECEEF2))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for (i, v) in variants.enumerated() {
        let x = margin + cell * i
        ctx.draw(render(v.key, size: 300), in: CGRect(x: x + 15, y: 230, width: 300, height: 300))
        text(ctx, "\(v.key)  \(v.name)", at: CGPoint(x: CGFloat(x + 30), y: 188), size: 24, bold: true, color: NSColor(white: 0.12, alpha: 1))
        // 작은 크기: 밝은 바탕 / 어두운 바탕
        ctx.setFillColor(hex(0xFFFFFF))
        ctx.fill(CGRect(x: x + 25, y: 40, width: 135, height: 120))
        ctx.setFillColor(hex(0x1E1F24))
        ctx.fill(CGRect(x: x + 165, y: 40, width: 135, height: 120))
        for bx in [x + 25, x + 165] {
            ctx.draw(render(v.key, size: 64), in: CGRect(x: bx + 14, y: 68, width: 64, height: 64))
            ctx.draw(render(v.key, size: 32), in: CGRect(x: bx + 90, y: 84, width: 32, height: 32))
        }
    }
    return ctx.makeImage()!
}

let args = CommandLine.arguments
if args.count == 3, args[1] == "mockups" {
    try? FileManager.default.createDirectory(atPath: args[2], withIntermediateDirectories: true)
    for v in variants { write(render(v.key, size: 512), "\(args[2])/icon-\(v.key).png") }
    write(sheet(), "\(args[2])/icon-mockups.png")
} else if args.count == 4, args[1] == "iconset", variants.contains(where: { $0.key == args[2] }) {
    try? FileManager.default.createDirectory(atPath: args[3], withIntermediateDirectories: true)
    for base in [16, 32, 128, 256, 512] {
        write(render(args[2], size: base), "\(args[3])/icon_\(base)x\(base).png")
        write(render(args[2], size: base * 2), "\(args[3])/icon_\(base)x\(base)@2x.png")
    }
} else {
    print("사용법: make-icon iconset A <폴더> | make-icon mockups <폴더>")
    exit(2)
}
