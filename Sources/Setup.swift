import AppKit
import IOKit.hid
import ApplicationServices

// 처음 실행했을 때(또는 권한이 꺼져 있을 때) 뜨는 안내 창.
// 시스템 설정의 권한 목록을 열어 주고, 앱 아이콘을 그 목록으로 끌어다 놓을 수 있게 한다.

enum Permission: CaseIterable {
    // 안내 창에 나오는 순서. 입력 모니터링은 켜는 순간 시스템이 앱을 다시 열자고 하므로 마지막에 둔다.
    case accessibility, input

    var title: String {
        switch self {
        case .input: return L("입력 모니터링")
        case .accessibility: return L("손쉬운 사용")
        }
    }

    var reason: String {
        switch self {
        case .input: return L("터치 패널이 보내는 신호를 읽는 데 씁니다.")
        case .accessibility: return L("스크롤·클릭·단축키를 보내는 데 씁니다.")
        }
    }

    var granted: Bool {
        switch self {
        case .input: return IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        case .accessibility: return AXIsProcessTrusted()
        }
    }

    /// 시스템 설정 > 개인정보 보호 및 보안의 해당 목록.
    var paneURL: URL {
        let anchor = self == .input ? "Privacy_ListenEvent" : "Privacy_Accessibility"
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!
    }

    /// 시스템에 요청해 목록에 이 앱을 올린다. 이 요청에는 시스템의 확인 창이 따라 뜨므로,
    /// 아이콘을 끌어다 놓을 수 없을 때만 쓴다. 켜는 것은 사용자가 한다.
    func register() {
        switch self {
        case .input:
            _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        case .accessibility:
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        }
    }

    static var allGranted: Bool { allCases.allSatisfy(\.granted) }
}

/// 끌어다 놓을 수 있는 앱 아이콘. 끌면 이 앱 자체(.app)가 따라간다.
final class DragIconView: NSView, NSDraggingSource {
    private let appURL = Bundle.main.bundleURL
    private let icon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    private var downPoint: NSPoint?

    override var intrinsicContentSize: NSSize { NSSize(width: 96, height: 96) }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 14, yRadius: 14)
        NSColor.quaternaryLabelColor.setFill()
        box.fill()
        icon.draw(in: bounds.insetBy(dx: 12, dy: 12))
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { downPoint = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let start = downPoint else { return }
        let p = event.locationInWindow
        guard hypot(p.x - start.x, p.y - start.y) > 3 else { return }
        downPoint = nil
        let item = NSDraggingItem(pasteboardWriter: appURL as NSURL)
        item.setDraggingFrame(bounds.insetBy(dx: 12, dy: 12), contents: icon)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        [.copy, .link, .generic]
    }
}

final class SetupWindowController: NSObject, NSWindowDelegate {
    /// 필요한 권한이 모두 켜진 순간 한 번 불린다.
    var onAllGranted: (() -> Void)?

    private var window: NSWindow?
    private var marks: [Permission: NSImageView] = [:]
    private var states: [Permission: NSTextField] = [:]
    private var rowViews: [Permission: NSView] = [:]
    private var root: NSStackView?
    private let footer = NSTextField(wrappingLabelWithString: "")
    private var timer: Timer?
    private var reported = false

    // 입력 모니터링은 켠 뒤에도 실행 중인 앱에는 "꺼짐"으로 보인다(시스템이 "나중에"를 고르게 해 준 경우).
    // 그래서 이 앱을 잠깐 하나 더 띄워 새로 물어보게 하고, 켜졌으면 "다시 시작하면 적용" 상태로 본다.
    private var inputPending = false
    private var probing = false
    // 손쉬운 사용을 켠 직후에는 입력 모니터링이 아직 "꺼짐"으로 읽히는 짧은 틈이 있다(곧 함께 허용된 것으로 바뀐다).
    // 그 틈에 입력 모니터링 줄이 잠깐 나타났다 사라져 창이 출렁이지 않도록, 얼마 동안 기다린 뒤에도 꺼져 있을 때만 보여 준다.
    private var accessibilitySince: Double?
    private let inputPatience = 4.0

    private func granted(_ p: Permission) -> Bool { p.granted || (p == .input && inputPending) }

    private func probeInput() {
        guard !probing, !Permission.input.granted, let path = Bundle.main.executablePath else { return }
        probing = true
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = ["--check-input"]
        task.terminationHandler = { [weak self] done in
            let ok = done.terminationStatus == 0
            DispatchQueue.main.async {
                guard let self else { return }
                self.probing = false
                if ok != self.inputPending {
                    self.inputPending = ok
                    self.refresh()
                }
            }
        }
        do { try task.run() } catch { probing = false }
    }

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        if window == nil { build() }
        reported = false
        refresh()
        window?.center()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        timer?.invalidate()
        timer = Timer.every(1) { [weak self] in self?.refresh() }
    }

    /// 언어가 바뀌었다: 열려 있으면 새 언어로 다시 만든다.
    func rebuild() {
        guard let old = window else { return }
        let visible = old.isVisible, topLeft = NSPoint(x: old.frame.minX, y: old.frame.maxY)
        timer?.invalidate()
        timer = nil
        old.orderOut(nil)
        window = nil
        root = nil
        marks = [:]
        states = [:]
        rowViews = [:]
        guard visible else { return }
        show()
        window?.setFrameTopLeftPoint(topLeft)
    }

    func close() {
        timer?.invalidate()
        timer = nil
        window?.orderOut(nil)
    }

    func setFooter(_ text: String) { footer.stringValue = text }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        probeInput()
        for p in Permission.allCases {
            let ok = granted(p)
            marks[p]?.image = NSImage(systemSymbolName: ok ? "checkmark.circle.fill" : "circle", accessibilityDescription: nil)
            marks[p]?.contentTintColor = ok ? .labelColor : .tertiaryLabelColor
            // 허용됐지만 다시 시작해야 적용되는 경우에도 "허용됨"이라고만 적는다. 곧 앱이 알아서 다시 시작하고,
            // 긴 설명은 이름 옆 자리에 들어가지 않는 언어가 있다.
            states[p]?.stringValue = ok ? L("허용됨") : L("아직 꺼져 있음")
            states[p]?.textColor = ok ? .labelColor : .secondaryLabelColor
        }
        if Permission.allCases.allSatisfy(granted) {
            if !reported {
                reported = true
                onAllGranted?()
            }
        }
        // 입력 모니터링은 보통 손쉬운 사용에 딸려 허용된다. 따로 켜야 할 때만, 그것도 잠깐 기다려 본 뒤에 그 줄을 보여 준다.
        let now = ProcessInfo.processInfo.systemUptime
        if granted(.accessibility) { accessibilitySince = accessibilitySince ?? now } else { accessibilitySince = nil }
        let waited = accessibilitySince.map { now - $0 >= inputPatience } ?? false
        let needInput = granted(.accessibility) && !granted(.input) && waited
        if !Permission.allCases.allSatisfy(granted) {
            reported = false
            footer.stringValue = needInput
                ? L("입력 모니터링도 따로 켜야 합니다. 같은 방법으로 추가해 주세요. 시스템이 앱을 다시 열지 물으면 어느 쪽을 골라도 됩니다.")
                : L("권한이 켜지면 앱이 알아서 시작합니다.")
        }
        if let row = rowViews[.input], row.isHidden == needInput {
            row.isHidden = !needInput
            fit()
        }
    }

    /// 시스템 설정의 목록만 연다. 시스템의 확인 창은 띄우지 않는다.
    @objc private func openPane(_ sender: NSButton) {
        NSWorkspace.shared.open(Permission.allCases[sender.tag].paneURL)
    }

    /// 끌어다 놓기가 안 될 때: 아직 꺼져 있는 권한을 시스템에 요청해 목록에 올린다(시스템의 확인 창이 뜬다).
    @objc private func registerInstead() {
        guard let p = Permission.allCases.first(where: { !granted($0) }) else { return }
        p.register()
        NSWorkspace.shared.open(p.paneURL)
    }

    private func fit() {
        guard let window, let root, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        window.setContentSize(NSSize(width: 520, height: root.fittingSize.height))
    }

    /// 자체 시험용: 상태 글자와 맨 아래 문구를 여러 가지로 바꿔 가며, 창 안 요소들의 자리를 잰다.
    /// 글자가 바뀌어도 아이콘·표시·이름·단추의 자리와 창 크기는 그대로여야 한다.
    func layoutFrames(state: String, footer text: String, granted: Bool) -> [String: NSRect] {
        if window == nil { build() }
        marks[.accessibility]?.image = NSImage(systemSymbolName: granted ? "checkmark.circle.fill" : "circle", accessibilityDescription: nil)
        states[.accessibility]?.stringValue = state
        footer.stringValue = text
        rowViews[.input]?.isHidden = true
        guard let content = window?.contentView else { return [:] }
        content.layoutSubtreeIfNeeded()
        var frames: [String: NSRect] = ["window": NSRect(origin: .zero, size: content.fittingSize)]
        for (name, view) in probes { frames[name] = view.convert(view.bounds, to: content) }
        return frames
    }
    private var probes: [String: NSView] = [:]

    /// 확인용: 안내 창에서 글자가 잘리는 곳. 평소에는 숨겨 두는 입력 모니터링 줄도 보이게 해서 함께 본다.
    func clippedTexts() -> [String] {
        if window == nil { build() }
        guard let content = window?.contentView else { return [] }
        let hidden = rowViews[.input]?.isHidden ?? true
        defer { rowViews[.input]?.isHidden = hidden }
        var found: [String] = []
        for state in [L("아직 꺼져 있음"), L("허용됨")] {
            rowViews[.input]?.isHidden = false
            Permission.allCases.forEach { states[$0]?.stringValue = state }
            content.layoutSubtreeIfNeeded()
            found += PanelPad.clippedTexts(in: content)
        }
        return found
    }

    /// 창을 화면에 띄우지 않고 그림 파일로 저장한다(배치 확인용: PanelPad --snapshot 폴더).
    func snapshot(to path: String, granted: Bool = false) -> Bool {
        if window == nil { build() }
        refresh()
        // 그림은 이 Mac 의 실제 권한 상태와 상관없이 그린다: 처음 실행했을 때(허용 전)와 막 허용했을 때.
        marks[.accessibility]?.image = NSImage(systemSymbolName: granted ? "checkmark.circle.fill" : "circle", accessibilityDescription: nil)
        marks[.accessibility]?.contentTintColor = granted ? .labelColor : .tertiaryLabelColor
        states[.accessibility]?.stringValue = granted ? L("허용됨") : L("아직 꺼져 있음")
        states[.accessibility]?.textColor = granted ? .labelColor : .secondaryLabelColor
        footer.stringValue = granted ? L("허용되었습니다. 적용하려고 앱을 다시 시작합니다…") : L("권한이 켜지면 앱이 알아서 시작합니다.")
        rowViews[.input]?.isHidden = true
        fit()
        guard let view = window?.contentView else { return false }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {   // 창 배경색을 먼저 칠한다(어두운 모드에서는 글자가 흰색이다)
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

    private func build() {
        let title = NSTextField(labelWithString: L("손쉬운 사용 권한을 허용해 주세요"))
        title.font = .boldSystemFont(ofSize: 16)
        let intro = NSTextField(wrappingLabelWithString:
            L("「설정 열기」로 시스템 설정의 목록을 연 다음, 왼쪽 아이콘을 그 목록으로 끌어다 놓으세요. 목록에 PanelPad가 이미 있으면 스위치만 켜면 됩니다."))
        intro.textColor = .secondaryLabelColor

        let drag = DragIconView()
        let dragCaption = NSTextField(labelWithString: L("목록으로 끌어다 놓기"))
        dragCaption.font = .systemFont(ofSize: 11)
        dragCaption.alignment = .center
        dragCaption.textColor = .secondaryLabelColor
        let dragColumn = NSStackView(views: [drag, dragCaption])
        dragColumn.orientation = .vertical
        dragColumn.alignment = .centerX
        dragColumn.spacing = 6

        let rows = NSStackView()
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 14
        for (index, p) in Permission.allCases.enumerated() {
            let mark = NSImageView()
            mark.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 18, weight: .regular)
            mark.setContentHuggingPriority(.required, for: .horizontal)
            // 빈 동그라미와 체크 표시는 그림 크기가 조금 달라서, 자리를 고정해 두지 않으면 바뀔 때 옆 글자가 밀린다.
            mark.widthAnchor.constraint(equalToConstant: 24).isActive = true
            mark.imageAlignment = .alignCenter
            marks[p] = mark

            let name = NSTextField(labelWithString: p.title)
            name.font = .boldSystemFont(ofSize: 13)
            let state = NSTextField(labelWithString: "")
            state.font = .systemFont(ofSize: 11)
            // 상태 글자는 길이가 바뀐다("아직 꺼져 있음" → "허용됨"). 길어져도 옆의 것을 밀지 않고 제 자리 안에서 잘리게 한다.
            state.lineBreakMode = .byTruncatingTail
            state.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            state.setContentHuggingPriority(.defaultLow, for: .horizontal)
            name.setContentCompressionResistancePriority(.required, for: .horizontal)
            name.setContentHuggingPriority(.required, for: .horizontal)
            states[p] = state
            let head = NSStackView(views: [name, state])
            head.spacing = 8
            head.distribution = .fill
            let reason = NSTextField(wrappingLabelWithString: p.reason)   // 언어에 따라 길어지면 두 줄로 넘긴다
            reason.font = .systemFont(ofSize: 11)
            reason.textColor = .secondaryLabelColor
            reason.preferredMaxLayoutWidth = 210
            reason.widthAnchor.constraint(lessThanOrEqualToConstant: 210).isActive = true
            let text = NSStackView(views: [head, reason])
            text.orientation = .vertical
            text.alignment = .leading
            text.spacing = 2
            // 가운데 글자 칸이 남는 너비를 모두 가져간다. 글자가 바뀌어도 표시와 단추는 제자리에 있다.
            text.setHuggingPriority(.defaultLow, for: .horizontal)
            head.widthAnchor.constraint(equalTo: text.widthAnchor).isActive = true

            let button = NSButton(title: L("설정 열기"), target: self, action: #selector(openPane(_:)))
            button.tag = index
            button.bezelStyle = .rounded
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)

            if p == .accessibility { probes = ["icon": drag, "caption": dragCaption, "mark": mark, "name": name, "button": button] }
            let row = NSStackView(views: [mark, text, button])
            row.spacing = 10
            row.distribution = .fill
            row.alignment = .centerY
            rows.addArrangedSubview(row)
            rowViews[p] = row
            row.isHidden = p == .input
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }

        let middle = NSStackView(views: [dragColumn, rows])
        middle.spacing = 22
        middle.distribution = .fill
        // 아이콘 칸은 제 내용만큼만 차지하고 왼쪽에 붙어 있고, 남는 너비는 모두 오른쪽 칸이 가져간다.
        // (스택 뷰는 setContentHuggingPriority 가 아니라 setHuggingPriority 로 정해야 한다. 그러지 않으면
        //  남는 너비를 어느 칸이 가져갈지 정해지지 않아, 글자 길이가 바뀔 때마다 아이콘이 조금씩 밀렸다.)
        dragColumn.setHuggingPriority(.required, for: .horizontal)
        rows.setHuggingPriority(.defaultLow, for: .horizontal)
        drag.setContentHuggingPriority(.required, for: .horizontal)
        drag.widthAnchor.constraint(equalToConstant: 96).isActive = true      // 설명이 짧은 언어에서 아이콘이 좁아지지 않게
        drag.heightAnchor.constraint(equalToConstant: 96).isActive = true
        dragCaption.setContentHuggingPriority(.required, for: .horizontal)
        dragCaption.setContentCompressionResistancePriority(.required, for: .horizontal)
        dragColumn.widthAnchor.constraint(greaterThanOrEqualTo: dragCaption.widthAnchor).isActive = true   // 설명이 아이콘보다 넓은 언어도 있다
        dragColumn.widthAnchor.constraint(greaterThanOrEqualTo: drag.widthAnchor).isActive = true
        middle.alignment = .centerY

        footer.font = .systemFont(ofSize: 12)
        footer.textColor = .secondaryLabelColor

        let help = NSButton(title: "", target: self, action: #selector(registerInstead))
        help.isBordered = false
        help.attributedTitle = NSAttributedString(string: L("문제가 생겼나요?"), attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ])
        help.toolTip = L("목록에 앱이 보이지 않으면 눌러 주세요. 시스템이 직접 목록에 올립니다.")
        help.setContentHuggingPriority(.required, for: .horizontal)
        help.setContentCompressionResistancePriority(.required, for: .horizontal)

        // 맨 아래 한 줄: 왼쪽에 안내 문구, 오른쪽에 도움 링크. 문구가 길면 왼쪽에서 줄을 바꾼다.
        footer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        footer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let bottom = NSStackView(views: [footer, help])
        bottom.spacing = 16
        bottom.distribution = .fill
        bottom.alignment = .firstBaseline

        let root = NSStackView(views: [title, intro, middle, bottom])
        self.root = root
        root.setCustomSpacing(18, after: intro)
        root.setCustomSpacing(28, after: middle)     // 아이콘 아래 설명과 맨 아래 문구가 붙어 보이지 않게
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 14
        root.edgeInsets = NSEdgeInsets(top: 22, left: 24, bottom: 20, right: 24)
        root.translatesAutoresizingMaskIntoConstraints = false
        middle.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -48).isActive = true
        intro.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -48).isActive = true
        bottom.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -48).isActive = true

        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 300),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = L("PanelPad 권한 안내")
        w.isReleasedWhenClosed = false
        w.level = .floating          // 시스템 설정 위에 떠 있어야 아이콘을 끌어다 놓을 수 있다
        w.delegate = self
        let content = NSView()
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: content.topAnchor),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            root.widthAnchor.constraint(equalToConstant: 520),
        ])
        w.contentView = content
        content.layoutSubtreeIfNeeded()
        w.setContentSize(NSSize(width: 520, height: root.fittingSize.height))
        window = w
    }
}
