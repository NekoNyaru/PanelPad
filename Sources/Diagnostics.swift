import AppKit

// 터치가 제대로 인식되는지 확인하는 데 쓰는 것들. 설정 창의 "검증" 쪽이 보여 준다.
// 여기 담는 것은 메모리에만 있고 앱을 끄면 사라진다. 파일로 남기는 기록(Log)은 따로이며 기본으로 꺼져 있다.

/// 최근에 인식한 동작. 화면에 보이는 언어로 적는다.
enum Recent {
    struct Event {
        let time: Date
        let text: String
    }

    static let limit = 40
    private(set) static var events: [Event] = []      // 오래된 것이 앞
    static var onChange: (() -> Void)?

    static func add(_ text: String) {
        events.append(Event(time: Date(), text: text))
        if events.count > limit { events.removeFirst(events.count - limit) }
        onChange?()
    }

    static func clear() { events = [] }

    static let clock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

/// 지금 쓰는 터치 화면의 상태.
struct PanelStatus {
    var label = ""                 // 이름 (제조사:제품)
    var slots = 0                  // 보고 하나에 담기는 손가락 수
    var maxContacts: Int?          // 기기가 알려 준 최대 손가락 수
    var multiTouch: Bool?          // 여러 손가락 방식으로 바꿨는가. nil 이면 바꾸는 설정이 없는 기기
}

/// "검증" 쪽에 보여 줄 값 한 묶음.
struct VerifyInfo {
    var panel: PanelStatus?        // nil 이면 터치 화면을 찾지 못함
    var rate = 0                   // 초당 받은 보고 수
    var aspect: CGFloat = 16.0 / 9 // 터치 화면의 가로세로 비
    var screen = ""                // 터치 패널이 붙은 화면: 이름과 실제 크기
    var logExists = false
}

/// 닿아 있는 손가락을 화면 모양의 네모 안에 그린다.
final class TouchMapView: NSView {
    var touches: [Touch] = [] { didSet { if touches != oldValue { needsDisplay = true } } }
    var aspect: CGFloat = 16.0 / 9 { didSet { if aspect != oldValue { needsDisplay = true } } }

    override var isFlipped: Bool { true }

    /// 화면과 같은 비율로, 이 뷰 안에 들어가는 가장 큰 네모.
    private var screenRect: NSRect {
        let area = bounds.insetBy(dx: 1, dy: 1)
        var w = area.width, h = w / max(aspect, 0.1)
        if h > area.height { h = area.height; w = h * aspect }
        return NSRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = screenRect
        let shape = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        Mono.fill.setFill()
        shape.fill()
        Mono.line.setStroke()
        shape.lineWidth = 1
        shape.stroke()

        let small = NSFont.systemFont(ofSize: 11)
        if touches.isEmpty {
            let hint = L("화면을 터치해 보세요") as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: Mono.faint]
            let s = hint.size(withAttributes: attrs)
            hint.draw(at: NSPoint(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2), withAttributes: attrs)
            return
        }
        (L("손가락 %d개", touches.count) as NSString).draw(at: NSPoint(x: rect.minX + 12, y: rect.minY + 9),
                                                        withAttributes: [.font: small, .foregroundColor: Mono.soft])
        let r: CGFloat = 13
        let digits = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        for t in touches {
            let c = NSPoint(x: rect.minX + rect.width * CGFloat(t.x), y: rect.minY + rect.height * CGFloat(t.y))
            let ring = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            Mono.ink.withAlphaComponent(0.12).setFill()
            ring.fill()
            Mono.ink.withAlphaComponent(0.9).setStroke()
            ring.lineWidth = 1.5
            ring.stroke()
            let label = "\(t.id + 1)" as NSString      // 기기는 0번부터 세지만 사람이 보기에는 1번부터가 자연스럽다
            let attrs: [NSAttributedString.Key: Any] = [.font: digits, .foregroundColor: Mono.ink]
            let s = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: c.x - s.width / 2, y: c.y - s.height / 2), withAttributes: attrs)
        }
    }
}

/// 최근에 인식한 동작을 새것부터 몇 줄 보여 준다. 오래된 줄일수록 흐리다.
final class EventListView: NSView {
    static let lines = 6
    static let lineHeight: CGFloat = 19
    var events: [Recent.Event] = [] { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: CGFloat(EventListView.lines) * EventListView.lineHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        let shown = events.suffix(EventListView.lines).reversed()
        if shown.isEmpty {
            (L("아직 인식된 동작이 없습니다") as NSString).draw(at: NSPoint(x: 0, y: 2), withAttributes: [
                .font: NSFont.systemFont(ofSize: 12), .foregroundColor: Mono.faint,
            ])
            return
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        for (i, event) in shown.enumerated() {
            let y = CGFloat(i) * EventListView.lineHeight
            let fade = 1 - CGFloat(i) * 0.13
            (Recent.clock.string(from: event.time) as NSString).draw(at: NSPoint(x: 0, y: y + 3), withAttributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                .foregroundColor: Mono.ink.withAlphaComponent(0.35 * fade),
            ])
            (event.text as NSString).draw(in: NSRect(x: 66, y: y + 2, width: bounds.width - 66, height: EventListView.lineHeight), withAttributes: [
                .font: NSFont.systemFont(ofSize: 12), .foregroundColor: Mono.ink.withAlphaComponent(0.9 * fade), .paragraphStyle: style,
            ])
        }
    }
}
