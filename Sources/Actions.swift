import AppKit

// 제스처에 연결할 수 있는 동작과, 그 동작을 실제로 실행하는 방법.
// 설정 파일의 actions 에 "제스처 이름": "동작 이름" 으로 적는다. 적지 않은 제스처는 기본 동작을 쓴다.

/// 동작을 지정할 수 있는 제스처. rawValue 가 설정 파일의 키다.
enum Gesture: String, CaseIterable {
    case swipe3left, swipe3right, swipe3up, swipe3down
    case swipe4left, swipe4right, swipe4up, swipe4down
    case pinchIn, pinchOut
    case tap3, tap4
    case edgeLeft, edgeRight, edgeTop, edgeBottom

    var title: String {
        switch self {
        case .swipe3left: return L("세 손가락 왼쪽으로")
        case .swipe3right: return L("세 손가락 오른쪽으로")
        case .swipe3up: return L("세 손가락 위로")
        case .swipe3down: return L("세 손가락 아래로")
        case .swipe4left: return L("네 손가락 왼쪽으로")
        case .swipe4right: return L("네 손가락 오른쪽으로")
        case .swipe4up: return L("네 손가락 위로")
        case .swipe4down: return L("네 손가락 아래로")
        case .pinchIn: return L("네 손가락 오므리기")
        case .pinchOut: return L("네 손가락 벌리기")
        case .tap3: return L("세 손가락 톡")
        case .tap4: return L("네 손가락 톡")
        case .edgeLeft: return L("왼쪽 끝에서 안으로")
        case .edgeRight: return L("오른쪽 끝에서 안으로")
        case .edgeTop: return L("위쪽 끝에서 안으로")
        case .edgeBottom: return L("아래쪽 끝에서 안으로")
        }
    }

    /// 기본 동작은 Mac 트랙패드의 기본 제스처와 같게 맞춘다(애플 안내는 네 손가락 기준이고, 세 손가락도 같은 동작을 한다).
    ///   좌우: 데스크톱 전환. 손가락을 왼쪽으로 밀면 오른쪽 데스크톱이 들어온다.
    ///   위: Mission Control, 아래: 현재 앱의 창 모아 보기(App Exposé)
    ///   오므리기: 앱 목록, 벌리기: 바탕화면 보기, 오른쪽 끝에서 안으로: 알림 센터
    var defaultAction: String {
        switch self {
        case .swipe3left, .swipe4left: return "spaceRight"
        case .swipe3right, .swipe4right: return "spaceLeft"
        case .swipe3up, .swipe4up: return "missionControl"
        case .swipe3down, .swipe4down: return "appWindows"
        case .pinchIn: return "apps"
        case .pinchOut: return "showDesktop"
        case .edgeRight: return "notificationCenter"
        case .tap4: return "keyboard"      // 트랙패드에는 없는 제스처라 비어 있다. 화면 키보드에는 닫기 키가 없어 띄우고 닫을 제스처가 필요하다
        case .tap3, .edgeLeft, .edgeTop, .edgeBottom: return "none"
        }
    }

    var edge: ScreenEdge? {
        switch self {
        case .edgeLeft: return .left
        case .edgeRight: return .right
        case .edgeTop: return .top
        case .edgeBottom: return .bottom
        default: return nil
        }
    }

    static func edge(_ e: ScreenEdge) -> Gesture {
        switch e {
        case .left: return .edgeLeft
        case .right: return .edgeRight
        case .top: return .edgeTop
        case .bottom: return .edgeBottom
        }
    }

    static var groups: [(title: String, gestures: [Gesture])] { [
        (L("세 손가락 쓸기"), [.swipe3left, .swipe3right, .swipe3up, .swipe3down]),
        (L("네 손가락 쓸기"), [.swipe4left, .swipe4right, .swipe4up, .swipe4down]),
        (L("네 손가락 이상 오므리기·벌리기"), [.pinchIn, .pinchOut]),
        (L("톡 치기"), [.tap3, .tap4]),
        (L("화면 가장자리"), [.edgeLeft, .edgeRight, .edgeTop, .edgeBottom]),
    ] }
}

enum GestureAction {
    /// 고를 수 있는 동작. "shortcut" 은 뒤에 "shortcut:cmd+opt+d" 처럼 키를 붙여 쓴다.
    static var presets: [(id: String, title: String)] { [
        ("none", L("없음")),
        ("missionControl", "Mission Control"),
        ("appWindows", L("현재 앱의 창 모아 보기")),
        ("showDesktop", L("바탕화면 보기")),
        ("apps", L("앱 목록")),
        ("spaceLeft", L("왼쪽 데스크톱")),
        ("spaceRight", L("오른쪽 데스크톱")),
        ("notificationCenter", L("알림 센터")),
        ("keyboard", L("화면 키보드")),
        ("shortcut", L("단축키 직접 입력")),
    ] }

    /// 화면 키보드를 띄우고 닫는 방법. 앱이 시작할 때 넣어 준다. 어떤 제스처로 불렀는지 함께 넘긴다.
    static var toggleKeyboard: ((Gesture?) -> Void)?

    /// 키보드를 띄울 때 보여 줄 안내: 어떻게 하면 다시 닫히는지. 큰따옴표 안에 띄운 제스처 이름이 들어간다.
    static func keyboardHint(for gesture: Gesture?) -> String {
        guard let gesture else { return L("메뉴에서 “화면 키보드”를 다시 누르면 키보드가 사라집니다.") }
        guard Language.current == .ko else { return L("“%@”을 한 번 더 하면 키보드가 사라집니다.", gesture.title) }
        // 한국어: 이름의 마지막 글자에 받침이 있으면 "을", 없으면 "를".
        let last = gesture.title.unicodeScalars.last?.value ?? 0
        let particle = (0xAC00...0xD7A3).contains(last) && (last - 0xAC00) % 28 == 0 ? "를" : "을"
        return "“\(gesture.title)”\(particle) 한 번 더 하면 키보드가 사라집니다."
    }

    static func kind(of id: String) -> String { id.hasPrefix("shortcut:") ? "shortcut" : id }

    static func title(for id: String) -> String {
        if id.hasPrefix("shortcut:") { return L("단축키 %@", String(id.dropFirst("shortcut:".count))) }
        return presets.first { $0.id == id }?.title ?? id
    }

    /// 동작을 실행한다. 실행할 방법을 찾지 못하면 false.
    @discardableResult
    static func run(_ id: String, screen: CGRect, gesture: Gesture? = nil) -> Bool {
        switch kind(of: id) {
        case "none":
            return true
        case "missionControl":
            return open("/System/Applications/Mission Control.app")
        case "appWindows":
            return dock("com.apple.expose.front.awake")
        case "showDesktop":
            return dock("com.apple.showdesktop.awake")
        case "apps":
            return open("/System/Applications/Apps.app") || open("/System/Applications/Launchpad.app")
        case "spaceLeft":
            Keys.press(123, [.control])
            return true
        case "spaceRight":
            Keys.press(124, [.control])
            return true
        case "notificationCenter":
            clickClock(on: screen)
            return true
        case "keyboard":
            // 이 앱이 직접 그리는 키보드(Keyboard.swift). 시스템의 손쉬운 사용 키보드는 앱에서 바로 띄울 수 없다:
            // 그 앱을 직접 여는 것, 입력 소스로 고르는 것은 macOS 27.2 에서 되지 않았고, 손쉬운 사용 단축키는 고르는 창이 화면을 가린다.
            guard let toggle = toggleKeyboard else { return false }
            toggle(gesture)
            return true
        case "shortcut":
            guard let (key, mods) = Keys.parse(String(id.dropFirst("shortcut:".count))) else { return false }
            Keys.press(key, mods)
            return true
        default:
            return false
        }
    }

    private static func open(_ path: String) -> Bool {
        guard FileManager.default.fileExists(atPath: path) else { return false }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
        return true
    }

    // Dock 에 직접 알리는 방법. 시스템 단축키가 꺼져 있어도 된다. 공개된 기능이 아니라서 없으면 조용히 실패한다.
    private typealias DockNotify = @convention(c) (CFString, UnsafeRawPointer?) -> Void
    private static let dockNotify: DockNotify? = {
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        guard let handle = dlopen(path, RTLD_LAZY), let symbol = dlsym(handle, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(symbol, to: DockNotify.self)
    }()

    private static func dock(_ name: String) -> Bool {
        guard let notify = dockNotify else { return false }
        notify(name as CFString, nil)
        return true
    }

    /// 알림 센터는 메뉴 막대 오른쪽 끝의 시계를 누르면 열린다. 누른 뒤 포인터는 원래 자리로 돌려놓는다.
    private static func clickClock(on screen: CGRect) {
        let back = CGEvent(source: nil)?.location
        let p = CGPoint(x: screen.maxX - 28, y: screen.minY + 12)
        for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
            let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)
            if type != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: 1) }
            e?.post(tap: .cghidEventTap)
        }
        if let back { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { CGWarpMouseCursorPosition(back) } }
    }

}

/// 단축키를 글자로 적은 것("cmd+opt+d")을 해석하고, 키보드가 보내는 순서대로 보낸다.
enum Keys {
    struct Modifiers: OptionSet {
        let rawValue: Int
        static let command = Modifiers(rawValue: 1), shift = Modifiers(rawValue: 2)
        static let option = Modifiers(rawValue: 4), control = Modifiers(rawValue: 8)
    }

    private static let modifierKeys: [(Modifiers, CGKeyCode, CGEventFlags)] = [
        (.control, 59, .maskControl), (.option, 58, .maskAlternate), (.shift, 56, .maskShift), (.command, 55, .maskCommand),
    ]

    private static let names: [String: CGKeyCode] = {
        var t: [String: CGKeyCode] = [
            "return": 36, "enter": 36, "tab": 48, "space": 49, "delete": 51, "backspace": 51, "esc": 53, "escape": 53,
            "left": 123, "right": 124, "down": 125, "up": 126, "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
            "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109,
            "f11": 103, "f12": 111, "=": 24, "-": 27, "[": 33, "]": 30, ";": 41, "'": 39, ",": 43, ".": 47, "/": 44, "\\": 42, "`": 50,
        ]
        let letters: [(String, CGKeyCode)] = [
            ("a", 0), ("s", 1), ("d", 2), ("f", 3), ("h", 4), ("g", 5), ("z", 6), ("x", 7), ("c", 8), ("v", 9), ("b", 11),
            ("q", 12), ("w", 13), ("e", 14), ("r", 15), ("y", 16), ("t", 17), ("1", 18), ("2", 19), ("3", 20), ("4", 21),
            ("6", 22), ("5", 23), ("9", 25), ("7", 26), ("8", 28), ("0", 29), ("o", 31), ("u", 32), ("i", 34), ("p", 35),
            ("l", 37), ("j", 38), ("k", 40), ("n", 45), ("m", 46),
        ]
        letters.forEach { t[$0.0] = $0.1 }
        return t
    }()

    /// "cmd+shift+4", "ctrl+opt+left", "f11" 같은 글을 키와 보조 키로 바꾼다. 알 수 없으면 nil.
    static func parse(_ text: String) -> (CGKeyCode, Modifiers)? {
        var mods: Modifiers = []
        var key: CGKeyCode?
        let cleaned = text.lowercased().replacingOccurrences(of: " ", with: "")
        var parts = cleaned.components(separatedBy: "+")
        if cleaned.hasSuffix("++") { parts = Array(parts.dropLast(2)) + ["="] }   // "cmd++" 는 ⌘= 로 본다
        for part in parts where !part.isEmpty {
            switch part {
            case "cmd", "command", "⌘": mods.insert(.command)
            case "shift", "⇧": mods.insert(.shift)
            case "opt", "option", "alt", "⌥": mods.insert(.option)
            case "ctrl", "control", "⌃": mods.insert(.control)
            default:
                guard key == nil, let code = names[part] else { return nil }
                key = code
            }
        }
        guard let key else { return nil }
        return (key, mods)
    }

    static func press(_ key: CGKeyCode, _ mods: Modifiers) {
        let src = CGEventSource(stateID: .hidSystemState)
        let held = modifierKeys.filter { mods.contains($0.0) }
        var flags: CGEventFlags = []
        func post(_ code: CGKeyCode, _ down: Bool, _ f: CGEventFlags) {
            let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)
            e?.flags = f
            e?.post(tap: .cghidEventTap)
        }
        for (_, code, flag) in held {
            flags.insert(flag)
            post(code, true, flags)
        }
        // 화살표 같은 키는 실제 키보드처럼 fn·숫자판 표시가 함께 붙어야 시스템 단축키로 인식된다.
        let arrow = (123...126).contains(Int(key))
        let function = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111].contains(Int(key))   // F1~F12
        let keyFlags = arrow ? flags.union([.maskSecondaryFn, .maskNumericPad]) : function ? flags.union(.maskSecondaryFn) : flags
        post(key, true, keyFlags)
        post(key, false, keyFlags)
        for (_, code, flag) in held.reversed() {
            flags.remove(flag)
            post(code, false, flags)
        }
    }
}
