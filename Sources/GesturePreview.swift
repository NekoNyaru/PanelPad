import AppKit

// 설정 창의 제스처 미리보기. 실제 화면에 뜨는 터치 표시와 같은 그림을 써서, 그 제스처를 어떻게 하는지 움직임으로 보여 준다.
// 움직임 계산(GestureDemo)은 그리기와 떼어 두어 자체 시험으로 확인한다.

enum GestureDemo {
    /// 손가락 표시 하나. x, y 는 화면 가운데가 0 이고 단위는 화면 높이다(오른쪽·아래가 +).
    struct Mark: Equatable {
        var x: Double
        var y: Double
        var alpha: Double
    }

    /// 한 번 보여 주는 데 걸리는 시간(초). 끝에 잠깐 쉬었다가 되풀이한다.
    static let period = 2.4

    /// 손 모양으로 놓인 손가락 자리.
    static func hand(_ fingers: Int) -> [(x: Double, y: Double)] {
        switch fingers {
        case 3: return [(-0.16, 0.03), (0, -0.05), (0.16, 0.02)]
        case 4: return [(-0.24, 0.06), (-0.08, -0.04), (0.08, -0.06), (0.24, 0.01)]
        default: return [(0, 0)]
        }
    }

    /// 오므리기·벌리기를 할 때의 손 모양: 엄지와 세 손가락.
    static let grip: [(x: Double, y: Double)] = [(-0.26, 0.22), (-0.17, -0.16), (0.04, -0.25), (0.25, -0.12)]

    private static func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }

    /// 닿기 → 움직이기 → 머무르기 → 떼기 → 쉬기. phase 는 0..<1.
    private static func slide(_ phase: Double) -> (alpha: Double, move: Double) {
        let alpha = min(clamp((phase - 0.06) / 0.1), clamp((0.86 - phase) / 0.1))
        let m = clamp((phase - 0.2) / 0.42)
        return (alpha, m * m * (3 - 2 * m))       // 천천히 출발해 천천히 멈춘다
    }

    /// 톡: 잠깐 닿았다 떨어진다.
    private static func tap(_ phase: Double) -> Double {
        min(clamp((phase - 0.2) / 0.05), clamp((0.44 - phase) / 0.08))
    }

    /// 그 순간의 손가락 표시와, 움직임을 알려 줄 출발 자리(움직이지 않는 제스처는 비어 있다).
    /// aspect 는 화면의 가로세로 비(가로 ÷ 세로).
    static func marks(for gesture: Gesture, phase: Double, aspect: Double = 16.0 / 9) -> (marks: [Mark], starts: [Mark]) {
        let (alpha, move) = slide(phase)
        func shifted(_ base: [(x: Double, y: Double)], dx: Double, dy: Double) -> (marks: [Mark], starts: [Mark]) {
            let from = base.map { Mark(x: $0.x - dx / 2, y: $0.y - dy / 2, alpha: alpha) }
            return (from.map { Mark(x: $0.x + dx * move, y: $0.y + dy * move, alpha: alpha) }, from)
        }
        func scaled(from a: Double, to b: Double) -> (marks: [Mark], starts: [Mark]) {
            let k = a + (b - a) * move
            return (grip.map { Mark(x: $0.x * k, y: $0.y * k, alpha: alpha) }, grip.map { Mark(x: $0.x * a, y: $0.y * a, alpha: alpha) })
        }
        func still(_ fingers: Int) -> (marks: [Mark], starts: [Mark]) {
            (hand(fingers).map { Mark(x: $0.x, y: $0.y, alpha: tap(phase)) }, [])
        }
        func inward(fromX x: Double, fromY y: Double, dx: Double, dy: Double) -> (marks: [Mark], starts: [Mark]) {
            ([Mark(x: x + dx * move, y: y + dy * move, alpha: alpha)], [Mark(x: x, y: y, alpha: alpha)])
        }
        let travel = 0.34, half = aspect / 2
        switch gesture {
        case .swipe3left: return shifted(hand(3), dx: -travel, dy: 0)
        case .swipe3right: return shifted(hand(3), dx: travel, dy: 0)
        case .swipe3up: return shifted(hand(3), dx: 0, dy: -travel)
        case .swipe3down: return shifted(hand(3), dx: 0, dy: travel)
        case .swipe4left: return shifted(hand(4), dx: -travel, dy: 0)
        case .swipe4right: return shifted(hand(4), dx: travel, dy: 0)
        case .swipe4up: return shifted(hand(4), dx: 0, dy: -travel)
        case .swipe4down: return shifted(hand(4), dx: 0, dy: travel)
        case .pinchIn: return scaled(from: 1, to: 0.42)
        case .pinchOut: return scaled(from: 0.42, to: 1)
        case .tap3: return still(3)
        case .tap4: return still(4)
        case .edgeLeft: return inward(fromX: -half + 0.03, fromY: 0, dx: 0.42, dy: 0)
        case .edgeRight: return inward(fromX: half - 0.03, fromY: 0, dx: -0.42, dy: 0)
        case .edgeTop: return inward(fromX: 0, fromY: -0.47, dx: 0, dy: 0.36)
        case .edgeBottom: return inward(fromX: 0, fromY: 0.47, dx: 0, dy: -0.36)
        }
    }
}

/// 화면 모양의 네모 안에서 터치 표시를 움직여 제스처를 보여 준다.
final class GesturePreviewView: NSView {
    var gesture: Gesture = .swipe3left {
        didSet {
            guard gesture != oldValue else { return }
            started = CACurrentMediaTime()        // 새 제스처는 처음부터 보여 준다
            needsDisplay = true
        }
    }
    /// 확인용 그림을 뽑을 때: 시간과 상관없이 이 순간을 그린다.
    var fixedPhase: Double?
    private var started = CACurrentMediaTime()
    private let aspect: CGFloat = 16.0 / 9

    override var isFlipped: Bool { true }

    private var screenRect: NSRect {
        let area = bounds.insetBy(dx: 1, dy: 1)
        var w = area.width, h = w / aspect
        if h > area.height { h = area.height; w = h * aspect }
        return NSRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let rect = screenRect
        let shape = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        NSColor(white: 0.11, alpha: 1).setFill()       // 실제 화면처럼 어둡게. 터치 표시는 흰 테두리라 잘 보인다
        shape.fill()

        let phase = fixedPhase ?? ((CACurrentMediaTime() - started) / GestureDemo.period).truncatingRemainder(dividingBy: 1)
        let demo = GestureDemo.marks(for: gesture, phase: phase, aspect: Double(aspect))
        func place(_ m: GestureDemo.Mark) -> NSPoint {
            NSPoint(x: rect.midX + CGFloat(m.x) * rect.height, y: rect.midY + CGFloat(m.y) * rect.height)
        }

        ctx.saveGState()
        shape.addClip()
        // 가장자리 쓸기는 어느 가장자리인지 밝은 줄로 알려 준다.
        if let edge = gesture.edge {
            NSColor(white: 1, alpha: 0.45).setFill()
            switch edge {
            case .left: NSRect(x: rect.minX, y: rect.minY, width: 3, height: rect.height).fill()
            case .right: NSRect(x: rect.maxX - 3, y: rect.minY, width: 3, height: rect.height).fill()
            case .top: NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 3).fill()
            case .bottom: NSRect(x: rect.minX, y: rect.maxY - 3, width: rect.width, height: 3).fill()
            }
        }
        let size: CGFloat = max(rect.height * 0.105, 18)
        // 지나온 길을 흐린 줄로 남긴다. 줄은 손가락 표시의 테두리에서 멈춘다(표시 안이 비쳐 보여서).
        for (start, now) in zip(demo.starts, demo.marks) where now.alpha > 0 {
            let from = place(start), to = place(now)
            let length = hypot(to.x - from.x, to.y - from.y)
            guard length > size / 2 + 2 else { continue }
            let k = (length - size / 2 - 1) / length
            let path = NSBezierPath()
            path.move(to: from)
            path.line(to: NSPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k))
            path.lineWidth = 3
            path.lineCapStyle = .round
            NSColor(white: 1, alpha: 0.22 * CGFloat(now.alpha)).setStroke()
            path.stroke()
        }
        for m in demo.marks where m.alpha > 0 {
            let p = place(m)
            ctx.saveGState()
            ctx.setAlpha(CGFloat(m.alpha))
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            // 닿는 순간 살짝 커졌다가 제 크기가 된다.
            let grow = 1 + 0.25 * CGFloat(1 - m.alpha)
            ctx.translateBy(x: p.x, y: p.y)
            ctx.scaleBy(x: grow, y: grow)
            ctx.translateBy(x: -size / 2, y: -size / 2)
            TouchOverlay.makeMark(size: size).render(in: ctx)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        ctx.restoreGState()

        Mono.line.setStroke()
        shape.lineWidth = 1
        shape.stroke()
    }
}

/// 포인터가 올라오면 알려 주는 한 줄. 제스처 줄에 쓴다. 고른 줄은 옅은 바탕으로 표시한다.
final class HoverRow: NSStackView {
    var onHover: (() -> Void)?
    var highlighted = false { didSet { if highlighted != oldValue { needsDisplay = true } } }
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let fresh = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(fresh)
        area = fresh
    }

    override func mouseEntered(with event: NSEvent) { onHover?() }

    override func draw(_ dirtyRect: NSRect) {
        guard highlighted else { return }
        Mono.fill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }
}
