import AppKit
import QuartzCore

// 손가락이 닿은 자리를 화면에 바로 보여 준다(터치 화면에는 포인터가 없어서 어디가 눌렸는지 알기 어렵다).
// 화면 전체를 덮는 투명한 창에 동그라미를 그리며, 이 창은 클릭을 가로채지 않는다.

final class TouchOverlay {
    var enabled = true { didSet { if !enabled { clear() } } }
    var size: CGFloat = 44
    /// 표시를 그릴 화면(터치 패널이 붙은 화면).
    var displayID = CGMainDisplayID() { didSet { if oldValue != displayID { clear() } } }
    /// 표시의 진하기(0.1...1). 1 이 가장 진하다.
    var opacity: CGFloat = 1 { didSet { window?.alphaValue = opacity } }

    private var window: NSWindow?
    private var marks: [Int: CALayer] = [:]
    private var frame = CGRect.zero          // 덮고 있는 화면(AppKit 좌표)
    private var hideWork: DispatchWorkItem?

    /// 지금 닿아 있는 손가락 전부(0...1 좌표). 빈 목록이면 모두 떨어진 것이다.
    func update(_ touches: [Touch]) {
        guard enabled, !(touches.isEmpty && marks.isEmpty), let root = prepare() else { return }
        var seen = Set<Int>()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for t in touches {
            seen.insert(t.id)
            let p = CGPoint(x: t.x * frame.width, y: (1 - t.y) * frame.height)
            if let mark = marks[t.id] {
                mark.position = p
            } else {
                let mark = Self.makeMark(size: size)
                mark.position = p
                root.addSublayer(mark)
                marks[t.id] = mark
                mark.add(Self.animation(scale: (0.5, 1), opacity: (0, 1), duration: 0.12), forKey: "appear")
            }
        }
        for (id, mark) in marks where !seen.contains(id) {
            marks[id] = nil
            Self.dismiss(mark, scale: (1, 1.5), duration: 0.22)
        }
        CATransaction.commit()
        if marks.isEmpty { scheduleHide() } else { hideWork?.cancel() }
    }

    /// 우클릭처럼 "인식됐다"는 것을 알려야 할 때: 그 자리에서 고리가 퍼진다. point 는 화면 좌표(왼쪽 위 원점).
    func pulse(at point: CGPoint, on screen: CGRect) {
        guard enabled, let root = prepare() else { return }
        let ring = CALayer()
        ring.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        ring.cornerRadius = size / 2
        ring.borderWidth = 3
        ring.borderColor = CGColor(gray: 1, alpha: 0.95)       // 색 없이 흰 고리 + 어두운 그림자
        ring.shadowColor = CGColor(gray: 0, alpha: 1)
        ring.shadowOpacity = 0.7
        ring.shadowRadius = 2
        ring.shadowOffset = .zero
        ring.position = CGPoint(x: point.x - screen.minX, y: frame.height - (point.y - screen.minY))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.addSublayer(ring)
        Self.dismiss(ring, scale: (0.6, 2.4), duration: 0.45)
        CATransaction.commit()
        if marks.isEmpty { scheduleHide() }
    }

    func clear() {
        marks.values.forEach { $0.removeFromSuperlayer() }
        marks = [:]
        window?.orderOut(nil)
    }

    /// 흰 테두리 바깥에 어두운 테두리를 한 겹 더 둔다. 밝은 화면과 어두운 화면 어디서나 보이게 하려는 것이다.
    static func makeMark(size: CGFloat) -> CALayer {
        let mark = CALayer()
        mark.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        let outer = CALayer()
        outer.frame = mark.bounds.insetBy(dx: -1.5, dy: -1.5)
        outer.cornerRadius = outer.bounds.width / 2
        outer.borderColor = CGColor(gray: 0, alpha: 0.55)
        outer.borderWidth = 1.5
        let inner = CALayer()
        inner.frame = mark.bounds
        inner.cornerRadius = size / 2
        inner.backgroundColor = CGColor(gray: 0.5, alpha: 0.28)
        inner.borderColor = CGColor(gray: 1, alpha: 0.95)
        inner.borderWidth = 2.5
        mark.addSublayer(outer)
        mark.addSublayer(inner)
        return mark
    }

    private static func animation(scale: (CGFloat, CGFloat), opacity: (Float, Float), duration: Double) -> CAAnimationGroup {
        let s = CABasicAnimation(keyPath: "transform.scale")
        s.fromValue = scale.0
        s.toValue = scale.1
        let o = CABasicAnimation(keyPath: "opacity")
        o.fromValue = opacity.0
        o.toValue = opacity.1
        let group = CAAnimationGroup()
        group.animations = [s, o]
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        return group
    }

    /// 커지면서 사라진 뒤 지운다.
    private static func dismiss(_ layer: CALayer, scale: (CGFloat, CGFloat), duration: Double) {
        layer.opacity = 0
        layer.add(animation(scale: scale, opacity: (1, 0), duration: duration), forKey: "dismiss")
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { layer.removeFromSuperlayer() }
    }

    /// 창을 준비해 터치 패널이 붙은 화면(주 화면)에 맞춘다.
    private func prepare() -> CALayer? {
        if let window, window.isVisible { return window.contentView?.layer }
        let number = NSDeviceDescriptionKey("NSScreenNumber")
        let main = NSScreen.screens.first { ($0.deviceDescription[number] as? NSNumber)?.uint32Value == displayID }
        guard let screen = main ?? NSScreen.screens.first else { return nil }
        if window == nil {
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.ignoresMouseEvents = true
            w.level = .screenSaver            // 메뉴와 전체 화면 앱 위에도 보이게
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            w.isReleasedWhenClosed = false
            let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.wantsLayer = true
            w.contentView = view
            window = w
        }
        window?.alphaValue = opacity
        window?.setFrame(screen.frame, display: false)
        frame = screen.frame
        window?.orderFrontRegardless()
        return window?.contentView?.layer
    }

    private func scheduleHide() {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.marks.isEmpty else { return }
            self.window?.orderOut(nil)
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    /// 확인용: 밝은 바탕과 어두운 바탕에 손가락 표시 세 개를 그려 저장한다.
    static func snapshot(to path: String) -> Bool {
        let w = 640, h = 220
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        for (i, gray) in [0.96, 0.45, 0.10].enumerated() {
            let ox = CGFloat(i) * CGFloat(w) / 3
            ctx.setFillColor(CGColor(gray: gray, alpha: 1))
            ctx.fill(CGRect(x: ox, y: 0, width: CGFloat(w) / 3, height: CGFloat(h)))
            for (x, y) in [(60.0, 80.0), (110.0, 140.0), (160.0, 90.0)] as [(CGFloat, CGFloat)] {
                let mark = makeMark(size: 44)
                ctx.saveGState()
                ctx.translateBy(x: ox + x - 22, y: y - 22)
                mark.render(in: ctx)
                ctx.restoreGState()
            }
        }
        guard let image = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
}
