import AppKit

// 설정 창. 색을 쓰지 않는 단순한 모양으로 그린다: 회색조, 가는 선, 넉넉한 여백.
// 쪽마다 두 단으로 나눈다. 값마다 슬라이더와 숫자 입력 칸이 나란히 있고,
// 제스처 쪽에서는 줄에 포인터를 올리면 오른쪽 단에서 그 제스처를 움직임으로 보여 준다.
// 바꾸는 즉시 적용되고 설정 파일에도 저장된다.
// 슬라이더·스위치·탭은 직접 그린다. 시스템 것은 강조색(파랑 등)이 들어가서 쓰지 않는다.

/// 회색조 색. 밝은 모드와 어두운 모드를 시스템이 알아서 맞춘다.
enum Mono {
    static var ink: NSColor { .labelColor }
    static var soft: NSColor { .secondaryLabelColor }
    static var faint: NSColor { .tertiaryLabelColor }
    static var line: NSColor { NSColor.labelColor.withAlphaComponent(0.10) }
    static var fill: NSColor { NSColor.labelColor.withAlphaComponent(0.07) }
}

/// 일반 쪽의 미리보기.
/// 평소에는 밝은 화면과 어두운 화면을 위아래 두 칸으로 따로 두고, 터치 표시가 각각에서 어떻게 보이는지 그린다(실제 표시와 같은 그림).
/// 화면 키보드 설정을 만지면 두 칸이 가운데로 모여 한 칸(위 절반은 밝게, 아래 절반은 어둡게)이 되고, 그 위에 키보드가 떠오른다.
/// 그래서 진하기를 낮추면 밝은 바탕과 어두운 바탕이 각각 어떻게 비치는지 함께 보인다.
final class IndicatorPreview: NSView {
    enum Mode { case touch, keyboard }
    /// 바꾸면 두 모습 사이를 움직이며 넘어간다. animates 를 끄면 바로 바뀐다(확인용 그림).
    var mode = Mode.touch {
        didSet {
            guard mode != oldValue else { return }
            if animates { startAnimating() } else { linear = mode == .keyboard ? 1 : 0; needsDisplay = true }
        }
    }
    var animates = true
    var size: CGFloat = 44 { didSet { needsDisplay = true } }
    var opacity: CGFloat = 1 { didSet { needsDisplay = true } }
    var shown = true { didSet { needsDisplay = true } }
    var keyboardSize: CGFloat = 0.7 { didSet { needsDisplay = true } }       // 화면 너비 대비
    var keyboardOpacity: CGFloat = 0.95 { didSet { needsDisplay = true } }

    static let gap: CGFloat = 40                 // 밝은 칸과 어두운 칸 사이
    static let panelHeight: CGFloat = 180        // 터치 표시를 보여 주는 칸 하나의 높이
    static let height: CGFloat = panelHeight * 2 + gap
    static let keyboardBoxHeight: CGFloat = 250  // 키보드를 보여 주는 칸의 높이. 그림 한가운데에 둔다
    static let duration = 0.34                   // 넘어가는 데 걸리는 시간(초)
    /// 키보드 미리보기는 화면의 절반쯤을 확대해 보여 준다: 이 그림의 너비가 화면 너비의 절반이다.
    /// 그래서 키보드가 크면 양옆이 잘려 보이지만 자판 글자가 읽힐 만큼 크다.
    static let keyboardZoom: CGFloat = 2

    private static let light = CGColor(gray: 0.95, alpha: 1), dark = CGColor(gray: 0.11, alpha: 1)
    private static let corner: CGFloat = 8

    // 넘어가는 정도: 0 이면 터치 표시(두 칸), 1 이면 키보드(한 칸).
    private var linear = 0.0                     // 시간에 비례해 움직이는 값
    private var timer: Timer?
    private var lastTick = 0.0

    private func startAnimating() {
        guard timer == nil else { return }       // 넘어가는 도중에 방향이 바뀌면 지금 자리에서 되돌아간다
        lastTick = CACurrentMediaTime()
        timer = Timer.every(1.0 / 60) { [weak self] in
            guard let self else { return }
            let now = CACurrentMediaTime(), step = (now - self.lastTick) / IndicatorPreview.duration
            self.lastTick = now
            let target = self.mode == .keyboard ? 1.0 : 0.0
            self.linear = target > self.linear ? min(self.linear + step, target) : max(self.linear - step, target)
            self.needsDisplay = true
            if self.linear == target || self.window == nil {
                self.timer?.invalidate()
                self.timer = nil
            }
        }
    }

    /// 넘어가는 정도 t(0...1)에서의 두 칸의 자리. 높이 h 인 그림 안에서, 아래가 0 이다.
    /// 0 에서는 위아래로 떨어진 두 칸이고, 1 에서는 가운데에서 맞닿아 한 칸이 된다.
    static func panels(at t: CGFloat, width: CGFloat, height h: CGFloat) -> (top: NSRect, bottom: NSRect) {
        let t = min(max(t, 0), 1)
        let apart = min(panelHeight, (h - gap) / 2), joined = min(keyboardBoxHeight, h) / 2
        let each = apart + (joined - apart) * t
        let space = gap * (1 - t)
        let mid = h / 2
        return (NSRect(x: 0, y: mid + space / 2, width: width, height: each), NSRect(x: 0, y: mid - space / 2 - each, width: width, height: each))
    }

    /// 키보드 그림. 한 번 그려 두고 크기만 바꿔 쓴다.
    private lazy var keyboard: NSImage? = {
        let view = KeyboardView(model: KeyboardModel())
        view.frame = NSRect(origin: .zero, size: KeyboardController.size(forScreenWidth: 1920, fraction: 0.7))
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(rep)
        return image
    }()

    /// 위쪽 두 모서리와 아래쪽 두 모서리의 둥글기를 따로 줄 수 있는 네모.
    private func shape(_ r: NSRect, top: CGFloat, bottom: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: r.midX, y: r.minY))
        path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: bottom)
        path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: top)
        path.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: top)
        path.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: bottom)
        path.closeSubpath()
        return path
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let t = CGFloat(linear * linear * (3 - 2 * linear))        // 천천히 출발해 천천히 멈춘다
        let (top, bottom) = IndicatorPreview.panels(at: t, width: bounds.width, height: bounds.height)
        let r = IndicatorPreview.corner, inner = r * (1 - t)       // 맞닿는 쪽 모서리는 붙으면서 각이 진다
        let topShape = shape(top, top: r, bottom: inner), bottomShape = shape(bottom, top: inner, bottom: r)

        // 두 칸의 바탕과, 그 안의 터치 표시(넘어가면서 먼저 사라진다)
        let markAlpha = opacity * max(0, 1 - t * 2.5)
        for (rect, path, color) in [(top, topShape, IndicatorPreview.light), (bottom, bottomShape, IndicatorPreview.dark)] {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            ctx.setFillColor(color)
            ctx.fill(rect)
            if shown && markAlpha > 0 {
                ctx.setAlpha(markAlpha)
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                ctx.translateBy(x: rect.midX - size / 2, y: rect.midY - size / 2)
                TouchOverlay.makeMark(size: size).render(in: ctx)
                ctx.endTransparencyLayer()
            }
            ctx.restoreGState()
        }

        // 키보드: 두 칸이 거의 붙은 뒤에 조금 작게 시작해 제 크기로 떠오른다. 두 칸 밖으로는 그리지 않는다.
        let rise = min(max((t - 0.45) / 0.55, 0), 1)
        if rise > 0, let keyboard, keyboard.size.width > 0 {
            ctx.saveGState()
            ctx.addPath(topShape)
            ctx.addPath(bottomShape)
            ctx.clip()
            let grow = 0.9 + 0.1 * rise
            let w = bounds.width * min(max(keyboardSize, 0.1), 1) * IndicatorPreview.keyboardZoom * grow
            let h = w * keyboard.size.height / keyboard.size.width
            keyboard.draw(in: NSRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h),
                          from: .zero, operation: .sourceOver, fraction: min(max(keyboardOpacity, 0), 1) * rise)
            ctx.restoreGState()
        }

        // 테두리. 붙어 있을 때는 맞닿은 변에 줄이 생기지 않게 바깥 둘레만 긋는다.
        ctx.setStrokeColor(Mono.line.cgColor)
        ctx.setLineWidth(1)
        if t >= 1 {
            ctx.addPath(shape(top.union(bottom).insetBy(dx: 0.5, dy: 0.5), top: r, bottom: r))
        } else {
            ctx.addPath(shape(top.insetBy(dx: 0.5, dy: 0.5), top: r, bottom: inner))
            ctx.addPath(shape(bottom.insetBy(dx: 0.5, dy: 0.5), top: inner, bottom: r))
        }
        ctx.strokePath()
    }

    /// 확인용: 넘어가는 도중의 한 장면을 그리게 한다.
    func freeze(at progress: Double) {
        timer?.invalidate()
        timer = nil
        linear = min(max(progress, 0), 1)
        needsDisplay = true
    }
}

// MARK: 직접 그리는 조작 요소

/// 가는 선과 동그란 손잡이만 있는 슬라이더.
final class MonoSlider: NSView {
    var minValue = 0.0, maxValue = 1.0
    var value = 0.0 { didSet { needsDisplay = true } }
    var isEnabled = true { didSet { needsDisplay = true } }
    var onChange: ((Double) -> Void)?
    private let knob: CGFloat = 7

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 24) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let dim: CGFloat = isEnabled ? 1 : 0.3
        let left = knob, right = bounds.width - knob, y = bounds.midY
        let t = maxValue > minValue ? CGFloat((value - minValue) / (maxValue - minValue)) : 0
        let x = left + (right - left) * min(max(t, 0), 1)
        Mono.ink.withAlphaComponent(0.16 * dim).setFill()
        NSRect(x: left, y: y - 1, width: right - left, height: 2).fill()
        Mono.ink.withAlphaComponent(0.9 * dim).setFill()
        NSRect(x: left, y: y - 1, width: x - left, height: 2).fill()
        NSBezierPath(ovalIn: NSRect(x: x - knob, y: y - knob, width: knob * 2, height: knob * 2)).fill()
    }

    private func track(_ event: NSEvent) {
        guard isEnabled else { return }
        let p = convert(event.locationInWindow, from: nil)
        let t = Double((p.x - knob) / max(bounds.width - knob * 2, 1))
        value = minValue + min(max(t, 0), 1) * (maxValue - minValue)
        onChange?(value)
    }

    override func mouseDown(with event: NSEvent) { track(event) }
    override func mouseDragged(with event: NSEvent) { track(event) }
}

/// 알약 모양 스위치. 켜면 진한 색으로 채워진다.
final class MonoSwitch: NSView {
    var isOn = false { didSet { needsDisplay = true } }
    var onChange: ((Bool) -> Void)?

    override var intrinsicContentSize: NSSize { NSSize(width: 38, height: 22) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let pill = NSRect(x: 0, y: bounds.midY - 11, width: 38, height: 22)
        (isOn ? Mono.ink.withAlphaComponent(0.9) : Mono.ink.withAlphaComponent(0.16)).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 11, yRadius: 11).fill()
        (isOn ? NSColor.windowBackgroundColor : Mono.ink.withAlphaComponent(0.6)).setFill()
        NSBezierPath(ovalIn: NSRect(x: isOn ? pill.maxX - 19 : pill.minX + 3, y: pill.minY + 3, width: 16, height: 16)).fill()
    }

    override func mouseDown(with event: NSEvent) {
        isOn.toggle()
        onChange?(isOn)
    }
}

/// 글자만 있는 탭. 고른 것은 진하게 쓰고 밑줄을 긋는다.
final class MonoTabs: NSView {
    private let titles: [String]
    var selected = 0 { didSet { needsDisplay = true } }
    /// 켜면 마지막 탭을 오른쪽 끝에 붙인다(다른 탭들과 떨어뜨려 두는 "정보" 탭).
    var trailingLast = false { didSet { needsDisplay = true } }
    var onSelect: ((Int) -> Void)?
    private let font = NSFont.systemFont(ofSize: 13, weight: .medium)
    private let gap: CGFloat = 26

    init(_ titles: [String]) {
        self.titles = titles
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var cells: [NSRect] {
        var x: CGFloat = 0
        var rects = titles.map { title -> NSRect in
            let w = ceil((title as NSString).size(withAttributes: [.font: font]).width)
            defer { x += w + gap }
            return NSRect(x: x, y: 0, width: w, height: 28)
        }
        if trailingLast, let last = rects.indices.last, bounds.width > rects[last].maxX {
            rects[last].origin.x = bounds.width - rects[last].width
        }
        return rects
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true          // 너비가 바뀌면 오른쪽 끝 탭의 자리도 바뀐다
    }

    /// 왼쪽에 모여 있는 탭들이 차지하는 너비(오른쪽 끝에 붙인 탭은 뺀다).
    var leadingWidth: CGFloat {
        let widths = titles.map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) }
        let count = trailingLast ? max(widths.count - 1, 0) : widths.count
        return widths.prefix(count).reduce(0, +) + gap * CGFloat(max(count - 1, 0))
    }

    override var intrinsicContentSize: NSSize { NSSize(width: (cells.last?.maxX ?? 0), height: 28) }

    override func draw(_ dirtyRect: NSRect) {
        for (i, cell) in cells.enumerated() {
            let on = i == selected
            (titles[i] as NSString).draw(at: NSPoint(x: cell.minX, y: 4), withAttributes: [.font: font, .foregroundColor: on ? Mono.ink : Mono.faint])
            if on {
                Mono.ink.setFill()
                NSRect(x: cell.minX, y: 25, width: cell.width, height: 1.5).fill()
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let i = cells.firstIndex(where: { $0.insetBy(dx: -gap / 2, dy: -6).contains(p) }), i != selected else { return }
        selected = i
        onSelect?(i)
    }
}

/// 가는 테두리만 있는 단추.
final class MonoButton: NSView {
    private let title: String
    var onClick: (() -> Void)?
    var isEnabled = true { didSet { if isEnabled != oldValue { needsDisplay = true } } }
    private var down = false { didSet { needsDisplay = true } }
    private let font = NSFont.systemFont(ofSize: 12)

    init(_ title: String) {
        self.title = title
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var intrinsicContentSize: NSSize {
        let s = (title as NSString).size(withAttributes: [.font: font])
        return NSSize(width: ceil(s.width) + 26, height: 26)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        if down {
            Mono.fill.setFill()
            path.fill()
        }
        Mono.ink.withAlphaComponent(isEnabled ? 0.28 : 0.12).setStroke()
        path.lineWidth = 1
        path.stroke()
        let s = (title as NSString).size(withAttributes: [.font: font])
        (title as NSString).draw(at: NSPoint(x: bounds.midX - s.width / 2, y: bounds.midY - s.height / 2),
                                 withAttributes: [.font: font, .foregroundColor: isEnabled ? Mono.ink : Mono.faint])
    }

    override func mouseDown(with event: NSEvent) { if isEnabled { down = true } }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        let was = down
        down = false
        if inside && was { onClick?() }
    }
}

/// 옅은 바탕만 있는 상자. 숫자 입력 칸과 고르기 단추를 담는다.
final class MonoBox: NSView {
    init(_ content: NSView, width: CGFloat, inset: CGFloat = 6) {
        super.init(frame: .zero)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: 24),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func draw(_ dirtyRect: NSRect) {
        Mono.fill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).fill()
    }
}

private func plainField(_ alignment: NSTextAlignment) -> NSTextField {
    let field = NSTextField(string: "")
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    field.alignment = alignment
    field.lineBreakMode = .byTruncatingTail
    return field
}

private func plainPopup(_ titles: [String]) -> NSPopUpButton {
    let popup = NSPopUpButton()
    popup.isBordered = false
    popup.font = .systemFont(ofSize: 12)
    titles.forEach { popup.addItem(withTitle: $0) }
    return popup
}

private func text(_ string: String, size: CGFloat = 13, color: NSColor = Mono.ink) -> NSTextField {
    let t = NSTextField(labelWithString: string)
    t.font = .systemFont(ofSize: size)
    t.textColor = color
    return t
}

// MARK: 줄

/// 슬라이더 + 숫자 입력 칸 한 줄. 화면에 보이는 값 = 저장 값 × scale.
private final class SliderRow: NSObject {
    let keyPath: WritableKeyPath<Config, Double>
    let range: ClosedRange<Double>
    let scale: Double
    let decimals: Int
    let title: String
    let unit: String
    let slider = MonoSlider()
    let field = plainField(.right)
    var onChange: ((Double) -> Void)?    // 저장 값으로 알려 준다

    init(_ title: String, _ keyPath: WritableKeyPath<Config, Double>, range: ClosedRange<Double>, scale: Double = 1,
         decimals: Int, unit: String) {
        self.title = title
        self.keyPath = keyPath
        self.range = range
        self.scale = scale
        self.decimals = decimals
        self.unit = unit
        super.init()
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.onChange = { [weak self] in self?.commit($0) }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = decimals
        field.formatter = formatter
        field.target = self
        field.action = #selector(typed)
    }

    func setEnabled(_ on: Bool) {
        slider.isEnabled = on
        field.isEnabled = on
        field.textColor = on ? Mono.ink : Mono.faint
    }

    private func rounded(_ v: Double) -> Double {
        let p = pow(10.0, Double(decimals))
        return (min(max(v, range.lowerBound), range.upperBound) * p).rounded() / p
    }

    /// 저장 값을 받아 슬라이더와 숫자 칸에 보여 준다.
    func show(_ stored: Double) {
        let v = rounded(stored * scale)
        slider.value = v
        field.doubleValue = v
    }

    @objc private func typed() { commit(field.doubleValue) }

    private func commit(_ shown: Double) {
        let v = rounded(shown)
        slider.value = v
        field.doubleValue = v
        onChange?(v / scale)
    }
}

/// 제스처 한 줄: 이름, 동작 고르기, (단축키를 고르면) 단축키 입력 칸.
private final class GestureRow: NSObject {
    let gesture: Gesture
    let popup = plainPopup(GestureAction.presets.map(\.title))
    let field = plainField(.left)
    lazy var fieldBox = MonoBox(field, width: 112)
    var onChange: ((String) -> Void)?    // 동작 이름("spaceLeft", "shortcut:cmd+opt+d" …)

    init(_ gesture: Gesture) {
        self.gesture = gesture
        super.init()
        popup.target = self
        popup.action = #selector(changed)
        field.placeholderString = L("예: cmd+opt+d")
        field.target = self
        field.action = #selector(changed)
    }

    func show(_ action: String) {
        let kind = GestureAction.kind(of: action)
        popup.selectItem(at: GestureAction.presets.firstIndex { $0.id == kind } ?? 0)
        fieldBox.isHidden = kind != "shortcut"
        field.stringValue = kind == "shortcut" ? String(action.dropFirst("shortcut:".count)) : ""
        markValidity()
    }

    /// 해석할 수 없는 단축키는 흐리게 보여 준다(색을 쓰지 않으므로 빨강 대신).
    private func markValidity() {
        let bad = !fieldBox.isHidden && !field.stringValue.isEmpty && Keys.parse(field.stringValue) == nil
        field.textColor = bad ? Mono.faint : Mono.ink
    }

    @objc private func changed() {
        let id = GestureAction.presets[max(popup.indexOfSelectedItem, 0)].id
        fieldBox.isHidden = id != "shortcut"
        markValidity()
        onChange?(id == "shortcut" ? "shortcut:" + field.stringValue.trimmingCharacters(in: .whitespaces) : id)
    }
}

/// 확인용: 그 뷰 안에서 글자가 제 칸에 다 들어가지 못하는 곳을 찾는다. 언어마다 글 길이가 달라 생기는 잘림을 잡는다.
func clippedTexts(in root: NSView) -> [String] {
    var found: [String] = []
    func visit(_ view: NSView) {
        guard !view.isHidden else { return }
        if let field = view as? NSTextField, !field.isEditable, !field.stringValue.isEmpty {
            let short = String(field.stringValue.prefix(28))
            if field.cell?.wraps == true {
                // 줄을 바꾸는 글: 주어진 너비에서 필요한 높이가 실제 높이보다 크면 아래가 잘린다.
                let need = field.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: field.bounds.width, height: 10_000)).height ?? 0
                if need > field.bounds.height + 1 { found.append("‘\(short)’ 아래가 잘림 (필요 \(Int(need)), 실제 \(Int(field.bounds.height)))") }
            } else if field.intrinsicContentSize.width > field.bounds.width + 1 {
                found.append("‘\(short)’ 옆이 잘림 (필요 \(Int(field.intrinsicContentSize.width)), 실제 \(Int(field.bounds.width)))")
            }
        }
        if let popup = view as? NSPopUpButton {
            let font = popup.font ?? .systemFont(ofSize: 12)
            for title in popup.itemTitles {
                let need = (title as NSString).size(withAttributes: [.font: font]).width + 34      // 화살표와 여백
                if need > popup.bounds.width + 1 { found.append("고르기 ‘\(title)’ 옆이 잘림 (필요 \(Int(need)), 실제 \(Int(popup.bounds.width)))") }
            }
        }
        view.subviews.forEach(visit)
    }
    visit(root)
    return found
}

/// 위쪽이 기준인 바탕. 창의 내용을 여기에 올린다.
/// 창 높이가 줄거나 늘 때 내용은 위에 붙은 채 그대로 있고 아래쪽 가장자리만 움직인다.
/// (기준이 아래쪽이면 창 높이가 바뀌는 동안 내용이 따라 올라가거나 내려가 보인다.)
final class TopAnchoredView: NSView {
    override var isFlipped: Bool { true }
}

/// 정보 쪽에 적는 내용. 이름·주소가 바뀌면 여기만 고친다.
enum About {
    static let name = "PanelPad"
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0" }
    static let author = "NekoNyaru"
    static let assistant = "Claude Fable 5.2 · Anthropic"
    static let language = "Swift · AppKit"
    static let tool = "Claude Code"
    static let license = "MIT"
    static let copyright = "© 2026 NekoNyaru"
    static let repository = "https://github.com/NekoNyaru/PanelPad"
}

// MARK: 창

final class SettingsWindowController: NSObject {
    /// 값이 바뀔 때마다 새 설정 전체를 알려 준다.
    var onChange: ((Config) -> Void)?
    /// 언어를 바꿨을 때("auto", "ko", "en", "ja", "zh", "zh-Hant").
    var onLanguageChange: ((String) -> Void)?

    private var config = Config()
    private var window: NSWindow?
    private var root: NSStackView?
    // 아래 것들은 build() 에서 지금 언어로 새로 만든다.
    private var tabs = MonoTabs([])
    private var pages: [NSView] = []
    private var preview = IndicatorPreview()
    private var rows: [SliderRow] = []
    private var gestureRows: [GestureRow] = []
    private var showSwitch = MonoSwitch()
    private let languages = ["auto"] + Language.allCases.map(\.rawValue)
    private var languagePopup = NSPopUpButton()
    private var displayPopup = NSPopUpButton()
    // 셋째 쪽(검증)
    static let verifyTab = 2
    /// "진단 내용 복사"를 눌렀을 때 클립보드에 담을 글을 만들어 준다.
    var diagnostics: (() -> String)?
    private var map = TouchMapView()
    private var eventList = EventListView()
    private var logSwitch = MonoSwitch()
    private var openLogButton = MonoButton("")
    private var copiedLabel = NSTextField(labelWithString: "")
    private var verifyValues: [NSTextField] = []      // 기기, 최대 손가락 수, 여러 손가락 방식, 보고 빈도, 연결된 화면
    /// "터치로 화면 찾기"를 눌렀을 때.
    var onFindDisplay: (() -> Void)?
    private var displayNames: [String] = []           // 화면 목록에 보이는 화면 이름(맨 위의 "자동" 다음부터)
    // 둘째 쪽(제스처)의 미리보기
    static let gesturesTab = 1
    private var gesturePreview = GesturePreviewView()
    private var gestureCaption = NSTextField(labelWithString: "")
    private var hoverRows: [Gesture: HoverRow] = [:]
    private var resetButtons: [NSView] = []           // 쪽마다의 "처음으로 되돌리기" 단추(쪽 순서대로)
    private var previewTimer: Timer?
    private let width: CGFloat = 980
    private let gutter: CGFloat = 36                  // 두 단 사이
    private var inner: CGFloat { (width - 56 - gutter) / 2 }     // 한 단의 너비

    func show(_ current: Config, tab: Int? = nil) {
        if window == nil { build() }
        sync(current)
        if let tab { selectTab(tab, animated: window?.isVisible == true) }
        if window?.isVisible != true { window?.center() }      // 이미 떠 있으면 사용자가 둔 자리를 건드리지 않는다
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        updatePreviewTimer()
    }

    // 제스처 미리보기

    /// 그 제스처를 미리보기에 올리고, 아래에 "제스처 → 동작"을 적는다.
    private func preview(_ gesture: Gesture) {
        gesturePreview.gesture = gesture
        gestureCaption.stringValue = "\(gesture.title)  →  \(GestureAction.title(for: config.action(for: gesture)))"
        for (g, row) in hoverRows { row.highlighted = g == gesture }
    }

    /// 제스처 쪽이 보이는 동안만 미리보기를 움직인다.
    private func updatePreviewTimer() {
        let showing = window?.isVisible == true && tabs.selected == SettingsWindowController.gesturesTab
        if showing, previewTimer == nil {
            previewTimer = Timer.every(1.0 / 30) { [weak self] in
                guard let self else { return }
                if self.window?.isVisible == true && self.tabs.selected == SettingsWindowController.gesturesTab {
                    self.gesturePreview.needsDisplay = true
                } else {
                    self.previewTimer?.invalidate()
                    self.previewTimer = nil
                }
            }
        } else if !showing {
            previewTimer?.invalidate()
            previewTimer = nil
        }
    }

    /// 언어가 바뀌었다: 창을 새 언어로 다시 만든다. 열려 있었으면 같은 자리, 같은 쪽으로 다시 연다.
    func rebuild(_ current: Config) {
        config = current
        guard let old = window else { return }
        let visible = old.isVisible, tab = tabs.selected, topLeft = NSPoint(x: old.frame.minX, y: old.frame.maxY)
        old.orderOut(nil)
        window = nil
        root = nil
        pages = []
        rows = []
        gestureRows = []
        hoverRows = [:]
        previewTimer?.invalidate()
        previewTimer = nil
        let shown = gesturePreview.gesture
        guard visible else { return }
        defer { preview(shown); updatePreviewTimer() }
        build()
        sync(current)
        selectTab(tab)
        if let w = window {
            w.setFrameTopLeftPoint(topLeft)
            w.makeKeyAndOrderFront(nil)
        }
    }

    /// 메뉴나 설정 파일에서 바뀐 값을 창에 반영한다.
    func sync(_ current: Config) {
        config = current
        guard window != nil else { return }
        rows.forEach { $0.show(config[keyPath: $0.keyPath]) }
        gestureRows.forEach { $0.show(config.action(for: $0.gesture)) }
        preview(gesturePreview.gesture)
        showSwitch.isOn = config.showTouches
        logSwitch.isOn = config.logging
        languagePopup.selectItem(at: languages.firstIndex(of: config.language) ?? 0)
        displaysChanged()
        updatePreview()
    }

    // 검증 쪽

    /// 검증 쪽이 지금 화면에 보이는가. 보일 때만 값을 새로 채운다.
    var verifyVisible: Bool { window?.isVisible == true && tabs.selected == SettingsWindowController.verifyTab }

    func showTouches(_ touches: [Touch]) {
        guard verifyVisible || !map.touches.isEmpty else { return }
        map.touches = verifyVisible ? touches : []
    }

    func eventsChanged() {
        guard verifyVisible else { return }
        eventList.events = Recent.events
    }

    /// 화면 목록을 지금 연결된 화면으로 다시 채운다. 맨 위는 "자동"이고, 자동으로 정해진 화면의 이름을 옆에 적는다.
    func displaysChanged() {
        guard window != nil else { return }
        let all = Displays.current()
        let automatic = Displays.pick(all, saved: "").map { L("자동") + " · " + $0.display.name } ?? L("자동")
        displayNames = all.map(\.name)
        displayPopup.removeAllItems()
        displayPopup.addItems(withTitles: [automatic] + displayNames)      // 이름이 같은 화면은 시스템이 (1), (2)를 붙여 구분해 준다
        displayPopup.selectItem(at: displayNames.firstIndex(of: config.display).map { $0 + 1 } ?? 0)
    }

    func showVerify(_ info: VerifyInfo) {
        guard verifyValues.count == 5 else { return }
        map.aspect = info.aspect
        eventList.events = Recent.events
        openLogButton.isEnabled = info.logExists
        let dash = "—"
        verifyValues[0].stringValue = info.panel?.label ?? L("터치 패널을 찾지 못함")
        verifyValues[1].stringValue = info.panel?.maxContacts.map { "\($0)" } ?? dash
        if let panel = info.panel {
            verifyValues[2].stringValue = panel.multiTouch.map { $0 ? L("켜짐") : L("꺼짐") } ?? L("설정 없음")
        } else {
            verifyValues[2].stringValue = dash
        }
        verifyValues[3].stringValue = info.rate > 0 ? L("초당 %d회", info.rate) : dash
        verifyValues[4].stringValue = info.screen.isEmpty ? dash : info.screen
    }

    private func copyDiagnostics() {
        guard let body = diagnostics?() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(body, forType: .string)
        copiedLabel.stringValue = L("복사했습니다")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.copiedLabel.stringValue = "" }
    }

    private func updatePreview() {
        preview.size = CGFloat(config.touchIndicatorSize)
        preview.opacity = CGFloat(config.touchIndicatorOpacity)
        preview.shown = config.showTouches
        preview.keyboardSize = CGFloat(config.keyboardSize)
        preview.keyboardOpacity = CGFloat(config.keyboardOpacity)
        for row in rows where row.keyPath == \Config.touchIndicatorSize || row.keyPath == \Config.touchIndicatorOpacity {
            row.setEnabled(config.showTouches)
        }
    }

    private func changed() {
        updatePreview()
        onChange?(config)
    }

    private func resetDefaults() {
        let d = Config()
        rows.forEach { config[keyPath: $0.keyPath] = d[keyPath: $0.keyPath] }
        config.showTouches = d.showTouches
        sync(config)
        onChange?(config)
    }

    private func resetActions() {
        config.actions = [:]
        sync(config)
        onChange?(config)
    }

    /// 터치 패널이 붙은 화면을 골랐다. 맨 위 항목은 "자동"이고 설정에는 빈 값으로 적는다.
    @objc private func displayChosen() {
        let index = displayPopup.indexOfSelectedItem
        config.display = index <= 0 || index > displayNames.count ? "" : displayNames[index - 1]
        changed()
    }

    @objc private func languageChosen() {
        onLanguageChange?(languages[max(languagePopup.indexOfSelectedItem, 0)])
    }

    private var tabChange = 0        // 쪽을 바꿀 때마다 올린다. 넘어가는 도중에 또 바꾸면 앞의 것은 그만둔다

    /// 쪽을 바꾼다. animated 면 지금 쪽이 흐려지며 사라지고, 창 높이가 부드럽게 바뀌면서 새 쪽이 나타난다.
    private func selectTab(_ index: Int, animated: Bool = false) {
        tabs.selected = index
        tabChange += 1
        let change = tabChange
        let shown = pages.first { !$0.isHidden }
        let swap = { [self] in
            for (i, page) in pages.enumerated() { page.isHidden = i != index }
            for (i, button) in resetButtons.enumerated() { button.isHidden = i != index }     // 일반 쪽과 제스처 쪽에만 있다
            updatePreviewTimer()
        }
        guard animated, window?.isVisible == true, let shown, index < pages.count, shown !== pages[index] else {
            swap()
            pages.forEach { $0.alphaValue = 1 }
            fitWindow(animated: false)
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            shown.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, change == self.tabChange else { return }
            swap()
            let fresh = self.pages[index]
            self.pages.forEach { $0.alphaValue = $0 === fresh ? 0 : 1 }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.24
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                fresh.animator().alphaValue = 1
                self.fitWindow(animated: true)
            }
        })
    }

    /// 지금 보이는 쪽의 높이에 창을 맞춘다. 창 위쪽은 그대로 두고 아래로 늘이거나 줄인다.
    private func fitWindow(animated: Bool) {
        guard let window, let root, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let size = NSSize(width: width, height: root.fittingSize.height)
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        if animated { window.animator().setFrame(frame, display: true) } else { window.setFrame(frame, display: true) }
    }

    // 조립에 쓰는 작은 조각들

    /// 구역 머리: 가는 선 아래에 작고 흐린 글씨.
    private func section(_ title: String) -> NSView {
        let line = NSBox()
        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = Mono.line
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        line.widthAnchor.constraint(equalToConstant: inner).isActive = true
        let label = NSTextField(labelWithAttributedString: NSAttributedString(string: title.uppercased(), attributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold), .foregroundColor: Mono.faint, .kern: 0.8,
        ]))
        let stack = NSStackView(views: [line, label])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        // 두 단 가운데 짧은 쪽을 긴 쪽 높이에 맞추려고 구역 머리가 늘어나는 일이 없게 한다.
        stack.setHuggingPriority(.required, for: .vertical)
        return stack
    }

    /// 한 줄: 왼쪽에 이름, 오른쪽에 조작 요소들. gesture 를 주면 포인터가 올라올 때 그 제스처를 미리 보여 준다.
    /// hover 를 주면 포인터가 올라올 때 그것을 부른다(일반 쪽에서 미리보기를 터치 표시와 키보드 사이에서 바꾸는 데 쓴다).
    private func row(_ title: String, _ controls: [NSView], gesture: Gesture? = nil, hover action: (() -> Void)? = nil) -> NSView {
        let label = text(title)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.lineBreakMode = .byTruncatingTail
        let stack: NSStackView
        if let gesture {
            let hover = HoverRow(views: [label] + controls)
            hover.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 0)     // 고른 줄의 바탕이 글자에 붙지 않게
            hover.onHover = { [weak self] in self?.preview(gesture) }
            hoverRows[gesture] = hover
            stack = hover
        } else if let action {
            let hover = HoverRow(views: [label] + controls)
            hover.onHover = action
            stack = hover
        } else {
            stack = NSStackView(views: [label] + controls)
        }
        stack.distribution = .fill
        stack.spacing = 10
        stack.alignment = .centerY
        stack.widthAnchor.constraint(equalToConstant: inner).isActive = true
        stack.heightAnchor.constraint(equalToConstant: 24).isActive = true
        return stack
    }

    private func sliderRow(_ r: SliderRow, hover: (() -> Void)? = nil) -> NSView {
        r.slider.widthAnchor.constraint(equalToConstant: 210).isActive = true
        let unit = text(r.unit, size: 11, color: Mono.faint)
        unit.widthAnchor.constraint(equalToConstant: 18).isActive = true
        return row(r.title, [r.slider, MonoBox(r.field, width: 52), unit], hover: hover)
    }

    private func note(_ string: String) -> NSTextField {
        let t = NSTextField(wrappingLabelWithString: string)
        t.font = .systemFont(ofSize: 11)
        t.textColor = Mono.faint
        t.widthAnchor.constraint(equalToConstant: inner).isActive = true
        return t
    }

    /// 한 단: 위에서 아래로 쌓는다.
    private func column(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.widthAnchor.constraint(equalToConstant: inner).isActive = true
        // 옆 단이 더 길어도 늘어나지 않고 제 내용만큼만 차지한다(늘어나면 줄 사이가 벌어진다).
        stack.setHuggingPriority(.required, for: .vertical)
        return stack
    }

    /// 한 쪽: 두 단을 나란히 둔다.
    private func page(_ left: NSStackView, _ right: NSStackView, alignment: NSLayoutConstraint.Attribute = .top) -> NSStackView {
        let stack = NSStackView(views: [left, right])
        stack.orientation = .horizontal
        stack.alignment = alignment
        stack.spacing = gutter
        return stack
    }

    private func build() {
        tabs = MonoTabs([L("일반"), L("제스처"), L("검증"), L("정보")])
        preview = IndicatorPreview()
        showSwitch = MonoSwitch()
        languagePopup = plainPopup([L("자동")] + Language.allCases.map(\.nativeName))
        displayPopup = plainPopup([L("자동")])       // 화면 이름은 displaysChanged() 가 채운다
        displayPopup.target = self
        displayPopup.action = #selector(displayChosen)
        // 첫째 쪽: 터치 표시, 값 조정, 화면 키보드, 언어
        let look = [
            SliderRow(L("크기"), \.touchIndicatorSize, range: 20...120, decimals: 0, unit: "pt"),
            SliderRow(L("진하기"), \.touchIndicatorOpacity, range: 10...100, scale: 100, decimals: 0, unit: "%"),
        ]
        let feel = [
            SliderRow(L("길게 누르기"), \.longPressSeconds, range: 0.3...1.5, decimals: 2, unit: L("초")),
            SliderRow(L("스크롤 빠르기"), \.scrollSpeed, range: 0.3...3, decimals: 1, unit: L("배")),
            SliderRow(L("확대 빠르기"), \.zoomSpeed, range: 0.3...3, decimals: 1, unit: L("배")),
            SliderRow(L("스와이프 거리"), \.swipeDistanceMM, range: 10...60, decimals: 0, unit: "mm"),
        ]
        let board = [
            SliderRow(L("크기"), \.keyboardSize, range: 40...100, scale: 100, decimals: 0, unit: "%"),
            SliderRow(L("진하기"), \.keyboardOpacity, range: 30...100, scale: 100, decimals: 0, unit: "%"),
        ]
        rows = look + feel + board
        // 미리보기는 터치 표시와 키보드 가운데 지금 만지는 쪽을 보여 준다. 터치로 쓸 때는 포인터를 올릴 수 없으니 값을 바꿀 때도 바꾼다.
        let showTouch: () -> Void = { [weak self] in self?.preview.mode = .touch }
        let showKeyboard: () -> Void = { [weak self] in self?.preview.mode = .keyboard }
        for r in rows {
            let isLook = look.contains { $0 === r }, isBoard = board.contains { $0 === r }
            r.onChange = { [weak self, weak r] value in
                guard let self, let r else { return }
                self.config[keyPath: r.keyPath] = value
                if isLook { showTouch() } else if isBoard { showKeyboard() }
                self.changed()
            }
        }
        showSwitch.onChange = { [weak self] on in
            self?.config.showTouches = on
            showTouch()
            self?.changed()
        }
        languagePopup.target = self
        languagePopup.action = #selector(languageChosen)
        let reset = MonoButton(L("기본값으로"))
        reset.onClick = { [weak self] in self?.resetDefaults() }

        // 첫째 쪽: 왼쪽 단에 설정, 오른쪽 단에 미리보기(제스처 쪽과 같은 자리, 같은 크기)
        preview.widthAnchor.constraint(equalToConstant: inner).isActive = true
        preview.heightAnchor.constraint(equalToConstant: IndicatorPreview.height).isActive = true
        var firstLeft: [NSView] = [section(L("터치 표시")), row(L("손가락이 닿은 자리 표시"), [showSwitch], hover: showTouch)]
        firstLeft += look.map { sliderRow($0, hover: showTouch) }
        firstLeft += [section(L("동작 조정"))] + feel.map { sliderRow($0) }
        firstLeft += [section(L("화면 키보드"))] + board.map { sliderRow($0, hover: showKeyboard) }
        let find = MonoButton(L("찾기"))
        find.onClick = { [weak self] in self?.onFindDisplay?() }
        firstLeft += [section(L("터치 패널")), row(L("연결된 화면"), [MonoBox(displayPopup, width: 190, inset: 2)]),
                      row(L("터치로 화면 찾기"), [find])]
        firstLeft += [section(L("언어")), row(L("언어"), [MonoBox(languagePopup, width: 190, inset: 2)])]
        let firstNote = note(L("바꾸는 즉시 적용됩니다. 거리는 화면의 실제 크기(mm)로 재고, 키보드 크기는 화면 너비 대비입니다."))
        firstNote.alignment = .center
        // 오른쪽 단(미리보기와 안내 글)은 왼쪽 단의 높이 한가운데에 둔다.
        let firstColumns = [column(firstLeft), column([preview, firstNote])]
        let first = page(firstColumns[0], firstColumns[1], alignment: .centerY)

        // 둘째 쪽: 왼쪽 단에 제스처마다 할 동작, 오른쪽 단에 미리보기
        gesturePreview = GesturePreviewView()
        gestureCaption = text("", color: Mono.ink)
        gestureCaption.font = .systemFont(ofSize: 13, weight: .medium)
        gestureCaption.lineBreakMode = .byTruncatingTail
        gestureCaption.widthAnchor.constraint(equalToConstant: inner).isActive = true
        gesturePreview.widthAnchor.constraint(equalToConstant: inner).isActive = true
        gesturePreview.heightAnchor.constraint(equalToConstant: (inner * 9 / 16).rounded()).isActive = true
        var secondViews: [NSView] = []
        for group in Gesture.groups {
            secondViews.append(section(group.title))
            for gesture in group.gestures {
                let r = GestureRow(gesture)
                r.onChange = { [weak self, weak r] action in
                    guard let self, let r else { return }
                    // 기본 동작과 같으면 설정 파일에 따로 적지 않는다.
                    self.config.actions[r.gesture.rawValue] = action == r.gesture.defaultAction ? nil : action
                    self.changed()
                    self.preview(r.gesture)
                }
                gestureRows.append(r)
                secondViews.append(row(gesture.title, [r.fieldBox, MonoBox(r.popup, width: 190, inset: 2)], gesture: gesture))
            }
        }
        let secondNote = note(L("기본 동작은 Mac 트랙패드의 기본 제스처와 같습니다. 가장자리 쓸기는 동작을 고른 가장자리에서만 켜집니다. 데스크톱 전환은 시스템 설정의 ‘왼쪽/오른쪽 Space로 이동’ 단축키가 켜져 있어야 합니다. 단축키는 cmd, opt, ctrl, shift 와 키 하나를 + 로 이어 적습니다."))
        let resetGestures = MonoButton(L("기본값으로"))      // 일반 쪽의 단추와 같은 말, 같은 크기
        resetGestures.onClick = { [weak self] in self?.resetActions() }
        let previewNote = note(L("제스처에 포인터를 올리면 어떻게 하는 동작인지 보여 줍니다."))
        let secondColumns = [column(secondViews), column([gesturePreview, gestureCaption, previewNote, secondNote])]
        let second = page(secondColumns[0], secondColumns[1])

        // 셋째 쪽: 터치가 제대로 인식되는지 눈으로 확인한다.
        map = TouchMapView()
        eventList = EventListView()
        logSwitch = MonoSwitch()
        logSwitch.onChange = { [weak self] on in
            self?.config.logging = on
            self?.changed()
        }
        map.widthAnchor.constraint(equalToConstant: inner).isActive = true
        map.heightAnchor.constraint(equalToConstant: 222).isActive = true
        eventList.widthAnchor.constraint(equalToConstant: inner).isActive = true
        eventList.setContentHuggingPriority(.required, for: .vertical)
        verifyValues = (0..<5).map { _ in
            let value = text("—", color: Mono.soft)
            value.alignment = .right
            value.lineBreakMode = .byTruncatingMiddle
            value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            return value
        }
        openLogButton = MonoButton(L("기록 열기"))
        openLogButton.onClick = { NSWorkspace.shared.open(URL(fileURLWithPath: Log.path)) }
        let copy = MonoButton(L("진단 내용 복사"))
        copy.onClick = { [weak self] in self?.copyDiagnostics() }
        copiedLabel = text("", size: 11, color: Mono.faint)
        let buttons = NSStackView(views: [copy, openLogButton, copiedLabel])
        buttons.spacing = 10
        let thirdNote = note(L("기록 파일은 문제를 알릴 때만 켜세요. 터치한 좌표와 인식된 동작이 이 Mac의 파일에 적히며, 다른 곳으로 보내지 않습니다. ‘진단 내용 복사’는 기기 정보와 위 목록을 클립보드에 담습니다."))
        var thirdLeft: [NSView] = [map, section(L("터치 패널"))]
        thirdLeft += zip([L("기기"), L("최대 손가락 수"), L("여러 손가락 방식"), L("보고 빈도"), L("연결된 화면")], verifyValues).map { row($0, [$1]) }
        let thirdRight: [NSView] = [section(L("인식된 동작")), eventList,
                                    section(L("기록")), row(L("기록 파일 남기기"), [logSwitch]), thirdNote, buttons]
        let thirdColumns = [column(thirdLeft), column(thirdRight)]
        let third = page(thirdColumns[0], thirdColumns[1])

        // 구역 머리 앞, 쪽 끝의 안내 글 앞은 더 띄운다. 단의 맨 위에 오는 구역 머리는 띄울 것이 없다.
        for stack in firstColumns + secondColumns + thirdColumns {
            let views = stack.views
            for (i, v) in views.enumerated() where i + 1 < views.count {
                let next = views[i + 1]
                if next is NSStackView, (next as? NSStackView)?.orientation == .vertical { stack.setCustomSpacing(18, after: v) }
                if next === firstNote || next === secondNote { stack.setCustomSpacing(20, after: v) }
                if next === thirdNote { stack.setCustomSpacing(10, after: v) }
                if v === firstNote || v === secondNote || v === thirdNote { stack.setCustomSpacing(14, after: v) }
            }
        }
        firstColumns[1].setCustomSpacing(44, after: preview)
        thirdColumns[0].setCustomSpacing(22, after: map)
        secondColumns[1].setCustomSpacing(14, after: gesturePreview)
        secondColumns[1].setCustomSpacing(10, after: gestureCaption)
        secondColumns[1].setCustomSpacing(18, after: previewNote)

        // 넷째 쪽: 이 앱에 대하여. 왼쪽에 아이콘과 이름, 오른쪽에 만든 사람·도구·라이선스.
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 128).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 128).isActive = true
        let appName = text(About.name, size: 28)
        appName.font = .systemFont(ofSize: 28, weight: .semibold)
        let versionLabel = text(L("버전 %@", About.version), size: 12, color: Mono.soft)
        let tagline = NSTextField(wrappingLabelWithString: L("외장 터치 화면에서 쓰는 Mac 트랙패드 제스처"))
        tagline.font = .systemFont(ofSize: 13)
        tagline.textColor = Mono.soft
        tagline.alignment = .center
        tagline.widthAnchor.constraint(lessThanOrEqualToConstant: inner - 80).isActive = true
        let identity = NSStackView(views: [icon, appName, versionLabel, tagline])
        identity.orientation = .vertical
        identity.alignment = .centerX
        identity.spacing = 6
        identity.setCustomSpacing(16, after: icon)
        identity.setCustomSpacing(14, after: versionLabel)
        identity.widthAnchor.constraint(equalToConstant: inner).isActive = true
        identity.setHuggingPriority(.required, for: .vertical)
        func value(_ string: String) -> NSTextField {
            let v = text(string, color: Mono.soft)
            v.alignment = .right
            v.lineBreakMode = .byTruncatingMiddle
            v.isSelectable = true
            return v
        }
        let licenseNote = note(L("누구나 자유롭게 쓰고, 고치고, 나눌 수 있는 MIT 라이선스 소프트웨어입니다."))
        let source = MonoButton(L("GitHub에서 보기"))
        source.onClick = { if let url = URL(string: About.repository) { NSWorkspace.shared.open(url) } }
        let fourthRight: [NSView] = [
            section(L("만든 사람")), row(L("제작"), [value(About.author)]), row(L("함께 만든 AI"), [value(About.assistant)]),
            section(L("만든 도구")), row(L("개발 언어"), [value(About.language)]), row(L("개발 도구"), [value(About.tool)]),
            section(L("라이선스")), row(L("라이선스"), [value(About.license)]), row(L("저작권"), [value(About.copyright)]),
            section(L("소스 코드")), row("GitHub", [value(About.repository.replacingOccurrences(of: "https://", with: ""))]),
            licenseNote, source,
        ]
        let fourthColumns = [identity, column(fourthRight)]
        let fourth = page(fourthColumns[0], fourthColumns[1], alignment: .centerY)
        // 구역 머리 앞과 안내 글 앞뒤는 다른 쪽들과 같은 간격으로 띄운다.
        for (i, v) in fourthRight.enumerated() where i + 1 < fourthRight.count {
            let next = fourthRight[i + 1]
            if (next as? NSStackView)?.orientation == .vertical { fourthColumns[1].setCustomSpacing(18, after: v) }
            if next === licenseNote { fourthColumns[1].setCustomSpacing(20, after: v) }
            if v === licenseNote { fourthColumns[1].setCustomSpacing(14, after: v) }
        }

        pages = [first, second, third, fourth]
        fourth.isHidden = true
        tabs.onSelect = { [weak self] in self?.selectTab($0, animated: true) }
        second.isHidden = true
        third.isHidden = true

        // 맨 윗줄: 왼쪽에 탭, 왼쪽 단의 오른쪽 끝에 그 쪽의 값을 처음으로 되돌리는 단추, 창의 오른쪽 끝에 "정보" 탭.
        tabs.trailingLast = true
        let header = NSView()
        for view in [tabs, reset, resetGestures] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(view)        // 단추를 탭 뒤에 올려, 탭 줄 위에서도 단추가 눌리게 한다
        }
        NSLayoutConstraint.activate([
            header.widthAnchor.constraint(equalToConstant: width - 56),
            header.heightAnchor.constraint(equalToConstant: 28),
            tabs.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            tabs.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            tabs.topAnchor.constraint(equalTo: header.topAnchor),
            tabs.bottomAnchor.constraint(equalTo: header.bottomAnchor),
            reset.trailingAnchor.constraint(equalTo: header.leadingAnchor, constant: inner),
            reset.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            resetGestures.trailingAnchor.constraint(equalTo: header.leadingAnchor, constant: inner),
            resetGestures.centerYAnchor.constraint(equalTo: header.centerYAnchor),
        ])
        resetButtons = [reset, resetGestures]

        let root = NSStackView(views: [header, first, second, third, fourth])
        self.root = root
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 20
        root.edgeInsets = NSEdgeInsets(top: 14, left: 28, bottom: 26, right: 28)
        root.translatesAutoresizingMaskIntoConstraints = false

        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 480),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = L("PanelPad 설정")
        w.titlebarAppearsTransparent = true      // 제목 줄과 내용을 한 면으로
        w.isReleasedWhenClosed = false
        let content = TopAnchoredView()
        content.wantsLayer = true            // 쪽이 흐려졌다 나타나는 전환에 필요하다
        content.addSubview(root)
        // 내용은 위에만 묶고 아래는 묶지 않는다. 쪽을 바꾸며 창 높이가 움직이는 동안 내용은 제자리에 있고
        // 창의 아래쪽 가장자리만 올라오거나 내려간다. 창 높이는 fitWindow 가 내용 높이에 맞춘다.
        root.setHuggingPriority(.required, for: .vertical)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: content.topAnchor),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            root.widthAnchor.constraint(equalToConstant: width),
        ])
        w.contentView = content
        window = w
        selectTab(0)
    }

    /// 확인용: 쪽마다 글자가 잘리는 곳과, 탭 줄에서 탭이 단추와 겹치는 곳을 찾는다.
    func clippedTexts(config sample: Config) -> [String] {
        if window == nil { build() }
        sync(sample)
        var found: [String] = []
        for tab in pages.indices {
            selectTab(tab)
            guard let content = window?.contentView else { continue }
            content.layoutSubtreeIfNeeded()
            found += PanelPad.clippedTexts(in: content).map { "쪽 \(tab + 1): \($0)" }
            if tab < resetButtons.count {
                let room = inner - resetButtons[tab].intrinsicContentSize.width - 12
                if tabs.leadingWidth > room { found.append("쪽 \(tab + 1): 탭 줄이 단추와 겹침 (탭 \(Int(tabs.leadingWidth)), 자리 \(Int(room)))") }
            }
        }
        return found
    }

    /// 확인용: 창을 띄우지 않고 그림으로 저장한다.
    func snapshot(to path: String, config sample: Config, tab: Int, verify: VerifyInfo? = nil, touches: [Touch] = [],
                  keyboardPreview: Bool = false, transition: Double? = nil) -> Bool {
        if window == nil { build() }
        sync(sample)
        selectTab(tab)
        preview.animates = false
        if keyboardPreview { preview.mode = .keyboard }
        if let transition { preview.freeze(at: transition) }      // 두 칸이 모이는 도중의 장면
        if let verify {
            showVerify(verify)
            map.touches = touches
        }
        gesturePreview.fixedPhase = 0.5        // 움직이는 도중의 한 장면
        preview(.swipe3up)
        guard let view = window?.contentView else { return false }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ctx
            view.effectiveAppearance.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                NSRect(origin: .zero, size: view.bounds.size).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }
}
