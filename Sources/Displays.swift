import AppKit

// 터치 패널이 어느 화면에 붙어 있는지 정하고, 그 화면의 실제 크기를 알아낸다.
//
// 터치 패널(USB 기기)과 화면(영상 신호)은 시스템에서 서로 다른 기기라 번호로 짝지을 수 없다.
// 터치 부품과 화면의 제조사 번호가 다르고, 패널이 알려 주는 자기 크기도 믿을 수 없는 경우가 있다.
// 그래서 이렇게 정한다.
//   1. 설정에서 화면을 골랐으면 그 화면.
//   2. 고르지 않았으면(자동), 터치 화면일 수 있는 화면(내장도 무선도 아닌 화면)이 하나뿐일 때 그 화면.
//   3. 그런 화면이 여럿이면 화면마다 다른 자리에 표시를 띄우고, 터치한 자리로 가려낸다(DisplayPicker).

/// 연결된 화면 하나.
struct DisplayInfo: Equatable {
    var id: CGDirectDisplayID = 0
    var name = ""
    var bounds = CGRect.zero             // 포인트. 전체 화면 좌표(왼쪽 위가 원점)
    var millimeters = CGSize.zero        // 화면이 알려 준 실제 크기. 모르면 0
    var builtIn = false                  // 노트북의 내장 화면
    var wireless = false                 // Sidecar, AirPlay 처럼 무선으로 보내는 화면
    var main = false

    /// 터치 패널이 붙어 있을 수 있는 화면인가.
    var touchCapable: Bool { !builtIn && !wireless }

    /// 1mm 가 몇 포인트인지. 크기를 모르거나 말이 안 되는 값이면 기준 밀도를 쓴다.
    /// 화면이 돌아가 있어도 같은 값이 나오도록 대각선으로 잰다.
    var pointsPerMM: Double {
        guard sizeKnown else { return GestureEngine.referencePointsPerMM }
        return Double(hypot(bounds.width, bounds.height) / hypot(millimeters.width, millimeters.height))
    }

    /// 실제 크기를 믿을 수 있는가. 대각선 5인치~150인치, 1mm 에 1~12포인트 범위만 받아들인다.
    var sizeKnown: Bool {
        let diagonal = Double(hypot(millimeters.width, millimeters.height))
        guard diagonal >= 127, diagonal <= 3810, bounds.width > 0, bounds.height > 0 else { return false }
        let density = Double(hypot(bounds.width, bounds.height)) / diagonal
        return density >= 1 && density <= 12
    }
}

enum Displays {
    /// 무선 화면(Sidecar, AirPlay)이 쓰는 제조사 번호: 글자 "aapl".
    static let wirelessVendor: UInt32 = 0x6161_706C

    /// 지금 연결된 화면들.
    static func current() -> [DisplayInfo] {
        let number = NSDeviceDescriptionKey("NSScreenNumber")
        return NSScreen.screens.compactMap { screen in
            guard let id = (screen.deviceDescription[number] as? NSNumber)?.uint32Value else { return nil }
            return DisplayInfo(id: id, name: screen.localizedName, bounds: CGDisplayBounds(id), millimeters: physicalSize(id),
                               builtIn: CGDisplayIsBuiltin(id) != 0, wireless: CGDisplayVendorNumber(id) == wirelessVendor,
                               main: id == CGMainDisplayID())
        }
    }

    /// 화면이 알려 준 실제 크기(mm). 화면이 크기를 알려 주지 않으면 시스템이 72dpi 로 어림한 값을 주는데,
    /// 그것은 실제 크기가 아니므로 모르는 것으로 친다.
    static func physicalSize(_ id: CGDirectDisplayID) -> CGSize {
        let size = CGDisplayScreenSize(id)
        guard size.width > 0, size.height > 0 else { return .zero }
        var widths = [Double(CGDisplayPixelsWide(id))]
        if let mode = CGDisplayCopyDisplayMode(id) { widths.append(Double(mode.pixelWidth)) }
        return widths.contains(where: { isGuess(millimeters: Double(size.width), pixels: $0) }) ? .zero : size
    }

    /// 시스템이 72dpi(1mm 에 2.835픽셀)로 어림한 값인가.
    static func isGuess(millimeters: Double, pixels: Double) -> Bool {
        pixels > 0 && abs(millimeters - pixels / 2.835) <= max(1, millimeters * 0.005)
    }

    /// 화면을 어떻게 정했는가.
    enum Reason: String {
        case chosen       // 설정에서 고른 화면
        case only         // 터치 화면일 수 있는 화면이 하나뿐이라 그것으로
        case ambiguous    // 여럿이라 정하지 못함: 우선 그 가운데 하나를 쓰고, 터치해서 고르게 한다
        case fallback     // 터치 화면일 수 있는 화면이 없어 주 화면으로
    }

    /// 터치 패널이 붙은 화면을 정한다. saved 는 설정에서 고른 화면 이름(비어 있으면 자동).
    static func pick(_ all: [DisplayInfo], saved: String) -> (display: DisplayInfo, reason: Reason)? {
        guard let main = all.first(where: \.main) ?? all.first else { return nil }
        if !saved.isEmpty, let chosen = all.first(where: { $0.name == saved }) { return (chosen, .chosen) }
        let candidates = all.filter(\.touchCapable)
        switch candidates.count {
        case 0: return (main, .fallback)
        case 1: return (candidates[0], .only)
        default: return (candidates.first(where: \.main) ?? candidates[0], .ambiguous)
        }
    }

    /// 터치해서 고를 때 표시를 띄울 화면들: 터치 화면일 수 있는 화면이 둘 이상이면 그것들, 아니면 전부.
    static func pickerTargets(_ all: [DisplayInfo]) -> [DisplayInfo] {
        let candidates = all.filter(\.touchCapable)
        return candidates.count >= 2 ? candidates : all
    }

    /// 검증 쪽과 진단 내용에 적을 크기: "409 × 230 mm". 모르면 nil.
    static func sizeText(_ d: DisplayInfo) -> String? {
        d.sizeKnown ? "\(Int(d.millimeters.width.rounded())) × \(Int(d.millimeters.height.rounded())) mm" : nil
    }
}

// MARK: 터치해서 고르기

/// 화면마다 다른 자리에 동그라미를 띄운다. 터치 패널은 자기가 붙은 화면 위의 자리만 알려 주므로,
/// 터치한 자리가 어느 화면의 동그라미와 맞는지 보면 패널이 붙은 화면을 알 수 있다.
/// 터치가 되지 않는 화면의 동그라미는 눌러도 아무 보고가 오지 않으니 잘못 고를 일이 없다.
enum DisplayPicker {
    static let radius: CGFloat = 64          // 동그라미의 반지름(포인트)

    /// index 번째 화면의 동그라미 자리(0...1, 왼쪽 위가 0,0). 화면마다 가로 자리가 다르다.
    static func target(index: Int, count: Int) -> CGPoint {
        CGPoint(x: Double(index + 1) / Double(max(count, 1) + 1), y: 0.5)
    }

    /// 터치한 자리가 몇 번째 화면의 동그라미인지. 어느 동그라미에서도 멀면 nil.
    static func match(_ touch: Touch, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let reach = 0.4 / Double(count + 1)      // 옆 동그라미와의 간격의 0.4배까지
        let best = (0..<count).min { abs(touch.x - Double(target(index: $0, count: count).x)) < abs(touch.x - Double(target(index: $1, count: count).x)) }
        guard let best, abs(touch.x - Double(target(index: best, count: count).x)) <= reach, abs(touch.y - 0.5) <= 0.22 else { return nil }
        return best
    }
}

/// 한 화면을 덮는 고르기 화면: 어둡게 가린 위에 동그라미와 안내 글.
final class DisplayPickerView: NSView {
    var target = CGPoint(x: 0.5, y: 0.5)      // 동그라미 자리(0...1, 왼쪽 위가 0,0)
    var name = ""
    var status = "" { didSet { needsDisplay = true } }     // 동그라미 아래의 상태 글(터치 패널을 찾지 못함 등)
    var chosen = false { didSet { needsDisplay = true; cancel.isHidden = chosen } }  // 이 화면으로 정해졌다
    var onCancel: (() -> Void)?
    private let cancel = NSButton(title: "", target: nil, action: nil)

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        cancel.title = L("취소")
        cancel.bezelStyle = .rounded
        cancel.controlSize = .large
        cancel.keyEquivalent = "\u{1b}"
        cancel.target = self
        cancel.action = #selector(cancelled)
        addSubview(cancel)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func cancelled() { onCancel?() }

    override func layout() {
        super.layout()
        cancel.sizeToFit()
        let w = max(cancel.frame.width, 110)
        cancel.frame = NSRect(x: bounds.midX - w / 2, y: bounds.height * 0.86, width: w, height: cancel.frame.height)
    }

    private func draw(_ string: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat, centerX: CGFloat, top: CGFloat) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        let text = NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(white: 1, alpha: alpha), .paragraphStyle: style,
        ])
        let width = min(bounds.width - 80, 900)
        let height = text.boundingRect(with: NSSize(width: width, height: 1000), options: [.usesLineFragmentOrigin]).height.rounded(.up)
        text.draw(with: NSRect(x: centerX - width / 2, y: top, width: width, height: height), options: [.usesLineFragmentOrigin])
        return top + height
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0, alpha: 0.72).setFill()
        bounds.fill()
        let scale = min(1, bounds.width / 1200)            // 작은 화면에서는 글을 조금 줄인다
        var y = bounds.height * 0.12
        y = draw(name, size: 15 * scale, weight: .medium, alpha: 0.6, centerX: bounds.midX, top: y) + 10
        y = draw(chosen ? L("이 화면을 터치 화면으로 정했습니다") : L("이 화면이 터치 화면이면 동그라미를 터치하세요"),
                 size: 30 * scale, weight: .semibold, alpha: 1, centerX: bounds.midX, top: y) + 12
        if !chosen {
            _ = draw(L("터치가 되지 않는 화면은 그대로 두면 됩니다."), size: 16 * scale, weight: .regular, alpha: 0.7, centerX: bounds.midX, top: y)
        }

        let c = CGPoint(x: target.x * bounds.width, y: target.y * bounds.height)
        let r = DisplayPicker.radius
        let ring = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        NSColor(white: 1, alpha: chosen ? 1 : 0.16).setFill()
        ring.fill()
        NSColor.white.setStroke()
        ring.lineWidth = 4
        ring.stroke()
        if chosen {       // 정해졌다는 표시: 동그라미 안의 체크
            let check = NSBezierPath()
            check.move(to: NSPoint(x: c.x - r * 0.42, y: c.y + r * 0.02))
            check.line(to: NSPoint(x: c.x - r * 0.1, y: c.y + r * 0.34))
            check.line(to: NSPoint(x: c.x + r * 0.46, y: c.y - r * 0.3))
            check.lineWidth = 9
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            NSColor(white: 0.1, alpha: 1).setStroke()
            check.stroke()
        } else {
            let dot = NSBezierPath(ovalIn: NSRect(x: c.x - 7, y: c.y - 7, width: 14, height: 14))
            NSColor.white.setFill()
            dot.fill()
        }
        if !status.isEmpty {
            _ = draw(status, size: 15 * scale, weight: .medium, alpha: 0.85, centerX: c.x, top: c.y + r + 18)
        }
    }

    /// 화면 위에 그린 글 가운데 화면 밖으로 나가는 것이 없는지 보려고, 글마다 필요한 너비를 돌려준다.
    static func widestLine(scale: CGFloat = 1) -> CGFloat {
        let lines: [(String, CGFloat, NSFont.Weight)] = [
            (L("이 화면이 터치 화면이면 동그라미를 터치하세요"), 30, .semibold), (L("이 화면을 터치 화면으로 정했습니다"), 30, .semibold),
            (L("터치가 되지 않는 화면은 그대로 두면 됩니다."), 16, .regular), (L("동그라미 안을 터치해 주세요"), 15, .medium),
        ]
        return lines.map { NSAttributedString(string: $0.0, attributes: [.font: NSFont.systemFont(ofSize: $0.1 * scale, weight: $0.2)]).size().width }.max() ?? 0
    }
}

/// 고르기 화면을 띄우고, 터치가 들어오면 어느 화면인지 알려 준다.
final class DisplayPickerController {
    private var windows: [NSWindow] = []
    private var views: [DisplayPickerView] = []
    private var targets: [DisplayInfo] = []
    private var decided = false
    private var touching = false
    /// 화면이 정해졌거나(이름), 그만두었을 때(nil).
    var onFinish: ((DisplayInfo?) -> Void)?

    var isOpen: Bool { !windows.isEmpty }

    /// status: 터치를 받을 수 없는 상태일 때 동그라미 아래에 적을 글.
    func open(_ all: [DisplayInfo], status: String) {
        guard !isOpen else { return }
        targets = Displays.pickerTargets(all)
        decided = false
        touching = false
        let number = NSDeviceDescriptionKey("NSScreenNumber")
        for (i, display) in targets.enumerated() {
            guard let screen = NSScreen.screens.first(where: { ($0.deviceDescription[number] as? NSNumber)?.uint32Value == display.id }) else { continue }
            let window = KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .modalPanel
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            window.isReleasedWhenClosed = false
            let view = DisplayPickerView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.target = DisplayPicker.target(index: i, count: targets.count)
            view.name = display.name
            view.status = status
            view.onCancel = { [weak self] in self?.finish(nil) }
            window.contentView = view
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            windows.append(window)
            views.append(view)
        }
        if windows.isEmpty { onFinish?(nil); return }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
    }

    func setStatus(_ status: String) {
        guard !decided else { return }
        views.forEach { $0.status = status }
    }

    /// 패널에서 온 손가락들. 손가락이 닿는 순간의 자리만 본다.
    func touches(_ touches: [Touch]) {
        guard let first = touches.first else { touching = false; return }
        guard !touching, !decided else { return }
        touching = true
        guard let index = DisplayPicker.match(first, count: views.count) else {
            views.forEach { $0.status = L("동그라미 안을 터치해 주세요") }
            return
        }
        decided = true
        for (i, view) in views.enumerated() {
            view.status = ""
            view.chosen = i == index
        }
        let display = targets[index]
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in self?.finish(display) }
    }

    private func finish(_ display: DisplayInfo?) {
        guard isOpen else { return }
        windows.forEach { $0.orderOut(nil) }
        windows = []
        views = []
        decided = true
        onFinish?(display)
    }

    func close() { finish(nil) }

    /// 테두리 없는 창은 기본으로 키 입력을 받지 못한다. Esc 로 닫을 수 있게 받도록 한다.
    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }

    /// 확인용: 화면 둘 가운데 첫째 화면의 고르기 화면을 그림으로 저장한다.
    static func snapshot(to path: String, chosen: Bool = false) -> Bool {
        let view = DisplayPickerView(frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
        view.target = DisplayPicker.target(index: 0, count: 2)
        view.name = "TYPE-C"
        view.chosen = chosen
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }
}
