import AppKit
import Carbon

// 화면 키보드. 시스템의 손쉬운 사용 키보드는 앱에서 바로 띄울 방법이 없어 직접 그린다.
//   - 키보드 위에 닿은 손가락은 클릭으로 바꾸지 않고 여기서 바로 키로 처리한다(여러 손가락으로 쳐도 된다).
//   - 창은 포커스를 가져가지 않는다. 글을 쓰던 앱이 그대로 앞에 남고, 키 신호는 그 앱으로 간다.
//   - 실제 키보드와 같은 키 번호를 보내므로 한글 조합은 시스템 입력기가 한다.

// MARK: 자판과 입력 판정 (화면·기기에 닿지 않는다. 자체 시험 대상)

enum KeyKind: Equatable {
    case char(CGKeyCode)        // 글자·기호·Return·Tab 등: 손을 뗄 때 입력한다(다른 키로 미끄러져 고칠 수 있다)
    case repeating(CGKeyCode)   // 지우기·화살표: 닿는 순간 입력하고, 누르고 있으면 반복한다
    case shift
    case modifier(Int)          // Keys.Modifiers 의 rawValue (⌘ ⌥ ⌃)
    case language               // 한/영
    case spacer                 // 빈 자리(방향키를 십자 모양으로 맞추려고 둔다)
}

struct KeyDef {
    let kind: KeyKind
    let label: String
    var shifted: String? = nil       // Shift 상태에서 보일 글자
    var hangul: String? = nil        // 두벌식 자모
    var hangulShifted: String? = nil
    var width = 1.0                  // 키 너비(기본 키 하나가 1)
}

enum ShiftState { case off, once, locked }

/// 글자 키에 무엇을 보일지. 입력 소스에 따라 정한다.
///   latin: 쿼티(영문, 일본어 로마자 입력, 중국어 병음·오필 입력)
///   hangul: 한국어 두벌식 자모, kana: 일본어 가나 입력, zhuyin: 중국어 주음, cangjie: 중국어 창힐·속성
enum KeyScript { case latin, hangul, kana, zhuyin, cangjie }

final class KeyboardModel {
    static let unitsPerRow = 14.5

    let rows: [[KeyDef]] = KeyboardModel.makeRows()
    private(set) var shift = ShiftState.off
    /// 지금 한글 입력 상태인가. 켜져 있으면 글자 키에 자모만, 꺼져 있으면 영문만 보여 준다.
    var script = KeyScript.latin { didSet { if oldValue != script { onChange?() } } }
    var hangul: Bool {
        get { script == .hangul }
        set { script = newValue ? .hangul : .latin }
    }
    var kana: Bool {
        get { script == .kana }
        set { script = newValue ? .kana : .latin }
    }

    /// 가나 입력에서 키가 내는 글자(키 번호: 평소, Shift). JIS 가나 배열에서 미국식 자판에도 같은 자리에 있는 키만 적었다.
    /// ー む ろ へ ゛ ゜ 「 」 는 미국식 자판에 제자리가 없어 macOS 가 다른 키로 옮기는데, 그 자리는 확인하지 못해 비워 두었다.
    static let kanaKeys: [CGKeyCode: (String, String?)] = [
        18: ("ぬ", nil), 19: ("ふ", nil), 20: ("あ", "ぁ"), 21: ("う", "ぅ"), 23: ("え", "ぇ"), 22: ("お", "ぉ"),
        26: ("や", "ゃ"), 28: ("ゆ", "ゅ"), 25: ("よ", "ょ"), 29: ("わ", "を"), 27: ("ほ", nil),
        12: ("た", nil), 13: ("て", nil), 14: ("い", "ぃ"), 15: ("す", nil), 17: ("か", nil), 16: ("ん", nil),
        32: ("な", nil), 34: ("に", nil), 31: ("ら", nil), 35: ("せ", nil),
        0: ("ち", nil), 1: ("と", nil), 2: ("し", nil), 3: ("は", nil), 5: ("き", nil), 4: ("く", nil),
        38: ("ま", nil), 40: ("の", nil), 37: ("り", nil), 41: ("れ", nil),
        6: ("つ", "っ"), 7: ("さ", nil), 8: ("そ", nil), 9: ("ひ", nil), 11: ("こ", nil), 45: ("み", nil), 46: ("も", nil),
        43: ("ね", "、"), 47: ("る", "。"), 44: ("め", "・"),
    ]

    /// 주음(注音) 표준 배열. 숫자 3 4 6 7 은 성조 부호다.
    static let zhuyinKeys: [CGKeyCode: (String, String?)] = [
        18: ("ㄅ", nil), 12: ("ㄆ", nil), 0: ("ㄇ", nil), 6: ("ㄈ", nil),
        19: ("ㄉ", nil), 13: ("ㄊ", nil), 1: ("ㄋ", nil), 7: ("ㄌ", nil),
        20: ("ˇ", nil), 14: ("ㄍ", nil), 2: ("ㄎ", nil), 8: ("ㄏ", nil),
        21: ("ˋ", nil), 15: ("ㄐ", nil), 3: ("ㄑ", nil), 9: ("ㄒ", nil),
        23: ("ㄓ", nil), 17: ("ㄔ", nil), 5: ("ㄕ", nil), 11: ("ㄖ", nil),
        22: ("ˊ", nil), 16: ("ㄗ", nil), 4: ("ㄘ", nil), 45: ("ㄙ", nil),
        26: ("˙", nil), 32: ("ㄧ", nil), 38: ("ㄨ", nil), 46: ("ㄩ", nil),
        28: ("ㄚ", nil), 34: ("ㄛ", nil), 40: ("ㄜ", nil), 43: ("ㄝ", nil),
        25: ("ㄞ", nil), 31: ("ㄟ", nil), 37: ("ㄠ", nil), 47: ("ㄡ", nil),
        29: ("ㄢ", nil), 35: ("ㄣ", nil), 41: ("ㄤ", nil), 44: ("ㄥ", nil), 27: ("ㄦ", nil),
    ]

    /// 창힐(倉頡)·속성(速成)의 자근. 글자 키 스물여섯 개에 하나씩 있다.
    static let cangjieKeys: [CGKeyCode: (String, String?)] = [
        0: ("日", nil), 11: ("月", nil), 8: ("金", nil), 2: ("木", nil), 14: ("水", nil), 3: ("火", nil), 5: ("土", nil),
        4: ("竹", nil), 34: ("戈", nil), 38: ("十", nil), 40: ("大", nil), 37: ("中", nil), 46: ("一", nil), 45: ("弓", nil),
        31: ("人", nil), 35: ("心", nil), 12: ("手", nil), 15: ("口", nil), 1: ("尸", nil), 17: ("廿", nil), 32: ("山", nil),
        9: ("女", nil), 13: ("田", nil), 7: ("難", nil), 16: ("卜", nil), 6: ("重", nil),
    ]

    /// 지금 글자 체계에서 키 번호마다 보일 글자. 쿼티와 한글은 자판 정의에 들어 있어 여기에는 없다.
    private var scriptKeys: [CGKeyCode: (String, String?)]? {
        switch script {
        case .kana: return KeyboardModel.kanaKeys
        case .zhuyin: return KeyboardModel.zhuyinKeys
        case .cangjie: return KeyboardModel.cangjieKeys
        case .latin, .hangul: return nil
        }
    }
    /// 언어 키에 보일 글자: 지금 선택된 입력 소스(ABC, 한글, あ, 拼 …).
    var languageLabel = "ABC" { didSet { if oldValue != languageLabel { onChange?() } } }
    private(set) var armed: Keys.Modifiers = []        // 다음 키 하나에 적용할 ⌘ ⌥ ⌃
    var onKey: ((CGKeyCode, Keys.Modifiers) -> Void)?
    var onLanguage: (() -> Void)?
    var onChange: (() -> Void)?
    var onPress: (() -> Void)?           // 키에 손가락이 닿았을 때(터치든 마우스든)

    struct Position: Hashable { let row: Int, column: Int }
    private struct Press {
        var at: Position?
        var used = false           // 누르고 있는 동안 다른 키에 쓰였는가(Shift·보조 키)
        var nextRepeat = Double.infinity
    }
    private var presses: [Int: Press] = [:]

    var pressed: Set<Position> { Set(presses.values.compactMap(\.at)) }

    func key(_ p: Position) -> KeyDef { rows[p.row][p.column] }

    /// Shift 가 걸려 있는가(한 번·고정·누르고 있는 중).
    var shiftActive: Bool { shift != .off || holding { $0 == .shift } }

    func isArmed(_ p: Position) -> Bool {
        switch key(p).kind {
        case .shift: return shift != .off
        case .modifier(let raw): return armed.contains(Keys.Modifiers(rawValue: raw))
        default: return false
        }
    }

    /// 키들의 자리. size 는 키가 놓이는 영역의 크기이고, 원점은 왼쪽 위다.
    func layout(in size: CGSize) -> [(Position, CGRect)] {
        let unit = size.width / CGFloat(KeyboardModel.unitsPerRow), rowHeight = size.height / CGFloat(rows.count)
        var out: [(Position, CGRect)] = []
        for (r, row) in rows.enumerated() {
            var x: CGFloat = 0
            for (c, k) in row.enumerated() {
                let w = CGFloat(k.width) * unit
                out.append((Position(row: r, column: c), CGRect(x: x, y: CGFloat(r) * rowHeight, width: w, height: rowHeight)))
                x += w
            }
        }
        return out
    }

    func position(at point: CGPoint, in size: CGSize) -> Position? {
        layout(in: size).first { $0.1.contains(point) }?.0
    }

    // 손가락(또는 마우스) 하나의 움직임. id 는 손가락 번호.

    func touchDown(_ id: Int, at position: Position?, time: Double) {
        onPress?()
        var press = Press(at: position)
        if let position, case .repeating(let code) = key(position).kind {
            emit(code, except: id)
            press.nextRepeat = time + 0.45
        }
        presses[id] = press
        onChange?()
    }

    func touchMoved(_ id: Int, to position: Position?) {
        guard var press = presses[id], press.at != position else { return }
        press.at = position
        press.nextRepeat = .infinity     // 미끄러져 들어온 반복 키는 저절로 입력하지 않는다
        presses[id] = press
        onChange?()
    }

    func touchUp(_ id: Int) {
        guard let press = presses.removeValue(forKey: id) else { return }
        defer { onChange?() }
        guard let position = press.at else { return }
        switch key(position).kind {
        case .char(let code):
            emit(code, except: id)
        case .repeating:
            break
        case .shift:
            if !press.used { shift = shift == .off ? .once : shift == .once ? .locked : .off }
        case .modifier(let raw):
            if !press.used { armed.formSymmetricDifference(Keys.Modifiers(rawValue: raw)) }
        case .language:
            onLanguage?()
        case .spacer:
            break
        }
    }

    /// 지금 상태(한글/영문, Shift)에서 그 키에 보일 글자.
    func title(_ p: Position) -> String {
        let k = key(p)
        if k.kind == .language { return languageLabel }
        let up = shiftActive
        if hangul, let jamo = up ? (k.hangulShifted ?? k.hangul) : k.hangul { return jamo }
        if case .char(let code) = k.kind, let pair = scriptKeys?[code] { return up ? (pair.1 ?? pair.0) : pair.0 }
        return up ? (k.shifted ?? k.label) : k.label
    }

    /// 기호 키의 구석에 작게 보일 글자(Shift 를 누르면 나올 기호). 없으면 nil.
    func hint(_ p: Position) -> String? {
        let k = key(p)
        if case .char(let code) = k.kind, scriptKeys?[code] != nil { return nil }
        guard !shiftActive, k.hangul == nil, let alt = k.shifted else { return nil }
        return alt
    }

    /// 손가락이 사라졌는데 뗀 것으로 치면 안 될 때(창을 닫았거나 신호가 끊겼을 때).
    func cancelAll() {
        guard !presses.isEmpty else { return }
        presses = [:]
        onChange?()
    }

    /// 누르고 있는 반복 키를 다시 입력한다. 화면에 떠 있는 동안 자주 불러 준다.
    func tick(time: Double) {
        for (id, press) in presses where time >= press.nextRepeat {
            guard let position = press.at, case .repeating(let code) = key(position).kind else { continue }
            emit(code, except: id)
            presses[id]?.nextRepeat = time + 0.07
        }
    }

    private func holding(_ match: (KeyKind) -> Bool) -> Bool {
        presses.values.contains { $0.at.map { match(key($0).kind) } ?? false }
    }

    /// 키 하나를 내보낸다. 걸려 있거나 누르고 있는 Shift·보조 키를 함께 붙인다.
    private func emit(_ code: CGKeyCode, except id: Int) {
        var mods = armed
        if shift != .off { mods.insert(.shift) }
        for (other, press) in presses where other != id {
            guard let position = press.at else { continue }
            switch key(position).kind {
            case .shift:
                mods.insert(.shift)
                presses[other]?.used = true
            case .modifier(let raw):
                mods.insert(Keys.Modifiers(rawValue: raw))
                presses[other]?.used = true
            default:
                break
            }
        }
        onKey?(code, mods)
        if shift == .once { shift = .off }
        armed = []
    }

    private static func makeRows() -> [[KeyDef]] {
        func sym(_ a: String, _ b: String, _ code: CGKeyCode) -> KeyDef { KeyDef(kind: .char(code), label: a, shifted: b) }
        func letter(_ a: String, _ code: CGKeyCode, _ h: String, _ hs: String? = nil) -> KeyDef {
            KeyDef(kind: .char(code), label: a, shifted: a.uppercased(), hangul: h, hangulShifted: hs)
        }
        let command = Keys.Modifiers.command.rawValue, option = Keys.Modifiers.option.rawValue, control = Keys.Modifiers.control.rawValue
        return [
            [sym("`", "~", 50), sym("1", "!", 18), sym("2", "@", 19), sym("3", "#", 20), sym("4", "$", 21), sym("5", "%", 23),
             sym("6", "^", 22), sym("7", "&", 26), sym("8", "*", 28), sym("9", "(", 25), sym("0", ")", 29), sym("-", "_", 27),
             sym("=", "+", 24), KeyDef(kind: .repeating(51), label: "⌫", width: 1.5)],
            [KeyDef(kind: .char(48), label: "tab", width: 1.5),
             letter("q", 12, "ㅂ", "ㅃ"), letter("w", 13, "ㅈ", "ㅉ"), letter("e", 14, "ㄷ", "ㄸ"), letter("r", 15, "ㄱ", "ㄲ"),
             letter("t", 17, "ㅅ", "ㅆ"), letter("y", 16, "ㅛ"), letter("u", 32, "ㅕ"), letter("i", 34, "ㅑ"),
             letter("o", 31, "ㅐ", "ㅒ"), letter("p", 35, "ㅔ", "ㅖ"), sym("[", "{", 33), sym("]", "}", 30), sym("\\", "|", 42)],
            [KeyDef(kind: .char(53), label: "esc", width: 1.75),
             letter("a", 0, "ㅁ"), letter("s", 1, "ㄴ"), letter("d", 2, "ㅇ"), letter("f", 3, "ㄹ"), letter("g", 5, "ㅎ"),
             letter("h", 4, "ㅗ"), letter("j", 38, "ㅓ"), letter("k", 40, "ㅏ"), letter("l", 37, "ㅣ"),
             sym(";", ":", 41), sym("'", "\"", 39), KeyDef(kind: .char(36), label: "return", width: 1.75)],
            [KeyDef(kind: .shift, label: "⇧", width: 2.25),
             letter("z", 6, "ㅋ"), letter("x", 7, "ㅌ"), letter("c", 8, "ㅊ"), letter("v", 9, "ㅍ"), letter("b", 11, "ㅠ"),
             letter("n", 45, "ㅜ"), letter("m", 46, "ㅡ"), sym(",", "<", 43), sym(".", ">", 47), sym("/", "?", 44),
             KeyDef(kind: .spacer, label: "", width: 0.25),
             KeyDef(kind: .repeating(126), label: "↑"), KeyDef(kind: .spacer, label: "")],
            // 방향키는 십자 모양: 윗줄의 ↑ 가 이 줄의 ↓ 바로 위에 온다.
            [KeyDef(kind: .modifier(control), label: "⌃", width: 1.2), KeyDef(kind: .modifier(option), label: "⌥", width: 1.2),
             KeyDef(kind: .modifier(command), label: "⌘", width: 1.3), KeyDef(kind: .language, label: "", width: 1.3),
             KeyDef(kind: .char(49), label: "", width: 6.5),
             KeyDef(kind: .repeating(123), label: "←"), KeyDef(kind: .repeating(125), label: "↓"),
             KeyDef(kind: .repeating(124), label: "→")],
        ]
    }
}

// MARK: 그리기

final class KeyboardView: NSView {
    static let handleHeight: CGFloat = 26
    static let bottomMargin: CGFloat = 16
    static let cornerSize = CGSize(width: 46, height: 30)   // 아래 양쪽 모서리: 잡고 끌면 크기가 바뀐다
    enum Corner { case left, right }
    var onResizeBegan: ((Corner, NSPoint) -> Void)?         // 마우스로 크기를 바꿀 때. 점은 화면 좌표(왼쪽 아래 원점)
    var onResizeMoved: ((NSPoint) -> Void)?
    var onResizeEnded: (() -> Void)?
    private var mouseResizing = false
    let model: KeyboardModel
    var onMouseDrag: ((NSEvent) -> Void)?

    init(model: KeyboardModel) {
        self.model = model
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override var isFlipped: Bool { true }       // 원점을 왼쪽 위로: 터치 좌표와 같은 방향
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// 키가 놓이는 영역(위쪽 손잡이를 뺀 나머지).
    var keyArea: CGRect {
        CGRect(x: 8, y: KeyboardView.handleHeight, width: bounds.width - 16,
               height: bounds.height - KeyboardView.handleHeight - KeyboardView.bottomMargin)
    }

    func position(at point: CGPoint) -> KeyboardModel.Position? {
        let area = keyArea
        return model.position(at: CGPoint(x: point.x - area.minX, y: point.y - area.minY), in: area.size)
    }

    func isHandle(_ point: CGPoint) -> Bool { point.y < KeyboardView.handleHeight }

    func corner(at point: CGPoint) -> Corner? {
        guard point.y >= bounds.height - KeyboardView.cornerSize.height else { return nil }
        if point.x <= KeyboardView.cornerSize.width { return .left }
        if point.x >= bounds.width - KeyboardView.cornerSize.width { return .right }
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.10, alpha: 0.94).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 16, yRadius: 16).fill()
        NSColor(white: 1, alpha: 0.28).setFill()   // 손잡이: 여기를 잡고 끌면 키보드가 움직인다
        NSBezierPath(roundedRect: NSRect(x: bounds.midX - 28, y: 10, width: 56, height: 5), xRadius: 2.5, yRadius: 2.5).fill()
        // 아래 양쪽 모서리의 빗금: 여기를 잡고 끌면 크기가 바뀐다
        NSColor(white: 1, alpha: 0.5).setStroke()
        let grip = NSBezierPath()
        grip.lineWidth = 2
        grip.lineCapStyle = .round
        for i in 1...3 {
            let d = CGFloat(i) * 6
            grip.move(to: NSPoint(x: bounds.maxX - 5 - d, y: bounds.maxY - 5))
            grip.line(to: NSPoint(x: bounds.maxX - 5, y: bounds.maxY - 5 - d))
            grip.move(to: NSPoint(x: 5 + d, y: bounds.maxY - 5))
            grip.line(to: NSPoint(x: 5, y: bounds.maxY - 5 - d))
        }
        grip.stroke()

        let area = keyArea, pressed = model.pressed
        for (position, cell) in model.layout(in: area.size) {
            let key = model.key(position)
            if key.kind == .spacer { continue }
            let rect = cell.offsetBy(dx: area.minX, dy: area.minY).insetBy(dx: 3, dy: 3)
            let down = pressed.contains(position), armed = model.isArmed(position)
            // 색은 쓰지 않는다: 누르는 중은 회색, 걸려 있는 Shift·보조 키는 흰색.
            (down ? NSColor(white: 0.62, alpha: 1) : armed ? NSColor(white: 0.94, alpha: 1) : NSColor(white: 0.26, alpha: 1)).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7).fill()
            if key.kind == .shift && model.shift == .locked {     // 고정된 Shift 는 밑줄로 구분한다
                NSColor.black.setFill()
                NSRect(x: rect.midX - 10, y: rect.maxY - 9, width: 20, height: 2.5).fill()
            }

            // 글자 키에는 지금 입력되는 글자 하나만 보여 준다: 한글 상태면 자모, 영문 상태면 영문.
            let ink = down || armed ? NSColor.black : NSColor.white
            let main = model.title(position)
            let wide = main.count > 1 && key.kind != .language
            let mainSize = min(rect.height * (wide ? 0.26 : 0.38), wide ? 20 : 32)
            let size = key.kind != .language ? mainSize : main.count <= 1 ? mainSize * 0.9 : mainSize * 0.62
            draw(main, at: CGPoint(x: rect.midX, y: rect.midY), size: size, ink)
            if let alt = model.hint(position) {
                draw(alt, at: CGPoint(x: rect.maxX - rect.width * 0.22, y: rect.minY + rect.height * 0.24), size: mainSize * 0.5,
                     ink.withAlphaComponent(0.55))
            }
        }
    }

    private func draw(_ text: String, at center: CGPoint, size: CGFloat, _ color: NSColor) {
        let string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color])
        let s = string.size()
        string.draw(at: CGPoint(x: center.x - s.width / 2, y: center.y - s.height / 2))
    }

    // 마우스로도 누를 수 있게 한다(제스처를 잠시 꺼 두었을 때 등). 손가락 번호 대신 -1 을 쓴다.
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let corner = corner(at: p) {
            mouseResizing = true
            onResizeBegan?(corner, NSEvent.mouseLocation)
            return
        }
        if isHandle(p) { onMouseDrag?(event); return }
        model.touchDown(-1, at: position(at: p), time: ProcessInfo.processInfo.systemUptime)
    }

    override func mouseDragged(with event: NSEvent) {
        if mouseResizing { onResizeMoved?(NSEvent.mouseLocation); return }
        model.touchMoved(-1, to: position(at: convert(event.locationInWindow, from: nil)))
    }

    override func mouseUp(with event: NSEvent) {
        if mouseResizing {
            mouseResizing = false
            onResizeEnded?()
            return
        }
        model.touchUp(-1)
    }
}

/// 키보드 한가운데에 잠깐 뜨는 안내 문구.
final class HintView: NSView {
    private let text: NSAttributedString

    /// 키보드 너비에 맞춘 글씨 크기. 키보드를 키우면 안내도 함께 커진다.
    static func fontSize(keyboardWidth: CGFloat) -> CGFloat { min(max(keyboardWidth / 56, 18), 30) }

    /// 그 키보드 안에 들어가는 안내를 만든다. 언어에 따라 문구가 길면 키보드 밖으로 넘치지 않을 때까지 글씨를 줄인다.
    static func fitted(text: String, keyboardWidth: CGFloat) -> HintView {
        var size = fontSize(keyboardWidth: keyboardWidth)
        var view = HintView(text: text, fontSize: size)
        while view.fittingSize.width > keyboardWidth - 48 && size > 11 {
            size -= 1
            view = HintView(text: text, fontSize: size)
        }
        return view
    }

    init(text: String, fontSize: CGFloat = 24) {
        self.text = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: fontSize, weight: .medium), .foregroundColor: NSColor(white: 0.1, alpha: 1)])
        super.init(frame: .zero)
        frame.size = fittingSize
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override var fittingSize: NSSize {
        let s = text.size()
        return NSSize(width: ceil(s.width + s.height * 2.4), height: ceil(s.height * 2))
    }

    override func draw(_ dirtyRect: NSRect) {
        // 어두운 키보드 위에 뜨므로 밝은 바탕에 어두운 글씨로 그린다.
        NSColor(white: 0.96, alpha: 0.97).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
        let s = text.size()
        text.draw(at: NSPoint(x: bounds.midX - s.width / 2, y: bounds.midY - s.height / 2))
    }

    static func snapshot(to path: String, text: String) -> Bool {
        let view = HintView(text: text)
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }
}

// MARK: 창과 터치 연결

final class KeyboardController {
    let model = KeyboardModel()
    var sizeFraction = 0.7 { didSet { if oldValue != sizeFraction && !applyingResize { resize() } } }   // 화면 너비 대비
    var onSizeChange: ((Double) -> Void)?       // 모서리를 끌어 크기를 바꿨을 때(설정에 저장하라고 알린다)
    var opacity = 0.95 { didSet { panel?.alphaValue = CGFloat(opacity) } }
    var languageShortcut = "ctrl+space"
    var onVisibilityChange: (() -> Void)?

    private var panel: NSPanel?
    private var view: KeyboardView?
    private var timer: Timer?
    private var screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)   // 터치 패널이 붙은 화면(왼쪽 위 원점)

    // 터치 나누기: 키보드 위에서 시작한 손가락은 키보드가 가져간다.
    private enum Claim { case key, drag(CGPoint), resize }

    // 모서리를 끌어 크기 바꾸기: 잡은 모서리의 대각선 맞은편 위쪽 모서리는 제자리에 둔다.
    private struct Resize { let corner: KeyboardView.Corner, start: CGPoint, frame: NSRect }
    private var resizing: Resize?
    private var applyingResize = false

    /// point 는 화면 좌표(왼쪽 위 원점).
    private func beginResize(_ corner: KeyboardView.Corner, at point: CGPoint) {
        guard let panel else { return }
        resizing = Resize(corner: corner, start: point, frame: panel.frame)
    }

    private func continueResize(to point: CGPoint) {
        guard let r = resizing, let panel else { return }
        let dx = point.x - r.start.x
        let width = r.frame.width + (r.corner == .right ? dx : -dx)
        let fraction = Double(min(max(width / screen.width, 0.4), 1))
        let size = KeyboardController.size(forScreenWidth: screen.width, fraction: fraction)
        let x = r.corner == .right ? r.frame.minX : r.frame.maxX - size.width
        applyingResize = true
        sizeFraction = fraction
        applyingResize = false
        panel.setFrame(NSRect(x: x, y: r.frame.maxY - size.height, width: size.width, height: size.height), display: true)
    }

    private func endResize() {
        guard resizing != nil else { return }
        resizing = nil
        saveOrigin()
        onSizeChange?(sizeFraction)
    }

    /// 마우스 위치(왼쪽 아래 원점)를 터치와 같은 화면 좌표(왼쪽 위 원점)로 바꾼다.
    private func flipped(_ p: NSPoint) -> CGPoint {
        CGPoint(x: p.x, y: (NSScreen.screens.first?.frame.height ?? 0) - p.y)
    }
    private var claims: [Int: Claim] = [:]
    private var known: Set<Int> = []
    private var placed = false

    init() {
        model.onKey = { code, mods in Keys.press(code, mods) }
        model.onChange = { [weak self] in self?.view?.needsDisplay = true }
        model.onLanguage = { [weak self] in self?.switchLanguage() }
        model.onPress = { [weak self] in self?.hideHint(animated: true, duration: 0.15) }
        // 입력 소스가 바뀌면(이 키보드의 한/영 키로든, 실제 키보드로든) 자판 글자를 맞춰 바꾼다.
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main
        ) { [weak self] _ in self?.readLanguage() }
    }

    /// 언어 키: 켜 둔 입력 소스를 차례로 돈다(ABC → 한글 → あ → … → ABC).
    /// 먼저 시스템의 "입력 메뉴에서 다음 소스 선택" 단축키를 보낸다. 시스템이 직접 바꾸는 쪽이 일본어·중국어 입력기를 확실하게 켠다.
    /// 그 단축키가 꺼져 있어 바뀌지 않았으면 직접 다음 입력 소스를 고른다.
    private func switchLanguage() {
        let before = KeyboardController.currentInputSourceID()
        if let (key, mods) = Keys.parse(languageShortcut) { Keys.press(key, mods) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            if KeyboardController.currentInputSourceID() == before { KeyboardController.selectNextInputSource() }
            self?.readLanguage()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.readLanguage() }
    }

    static func currentInputSourceID() -> String {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "" }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    /// 켜져 있고 고를 수 있는 자판 입력 소스들(입력 메뉴에 보이는 순서).
    private static func selectableInputSources() -> [(id: String, source: TISInputSource)] {
        let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String] as CFDictionary
        let all = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] ?? []
        return all.compactMap { source in
            guard let capable = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsSelectCapable),
                  CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(capable).takeUnretainedValue()),
                  let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
            return (Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String, source)
        }
    }

    static func selectNextInputSource() {
        let list = selectableInputSources()
        guard list.count > 1 else { return }
        let index = list.firstIndex { $0.id == currentInputSourceID() } ?? -1
        TISSelectInputSource(list[(index + 1) % list.count].source)
    }

    /// 지금 선택된 입력 소스를 읽어 자판에 반영한다.
    private func readLanguage() {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return }
        func string(_ key: CFString) -> String {
            guard let raw = TISGetInputSourceProperty(source, key) else { return "" }
            return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
        }
        let info = KeyboardController.describe(inputSource: string(kTISPropertyInputSourceID), name: string(kTISPropertyLocalizedName))
        model.script = info.script
        model.languageLabel = info.label
    }

    /// 입력 소스 이름(ID)으로 자판에 자모를 보일지와 언어 키에 적을 글자를 정한다.
    /// 일본어·중국어는 시스템 입력기가 로마자·병음을 받아 변환하므로 자판은 쿼티 그대로 둔다.
    struct SourceInfo {
        let script: KeyScript
        let label: String
        var hangul: Bool { script == .hangul }
        var kana: Bool { script == .kana }
    }

    static func describe(inputSource id: String, name: String) -> SourceInfo {
        if id.contains("Korean") { return SourceInfo(script: .hangul, label: "한글") }
        if id.contains("Kotoeri") || id.contains("Japanese") {
            if id.hasSuffix("Roman") { return SourceInfo(script: .latin, label: "A") }
            if id.contains("KanaTyping") { return SourceInfo(script: .kana, label: id.hasSuffix("Katakana") ? "カナ" : "かな") }
            return SourceInfo(script: .latin, label: id.hasSuffix("Katakana") ? "ア" : "あ")
        }
        if id.contains("SCIM") || id.contains("TCIM") || id.contains("Chinese") {
            if id.contains("Zhuyin") { return SourceInfo(script: .zhuyin, label: "注") }
            if id.contains("Cangjie") { return SourceInfo(script: .cangjie, label: "倉") }
            if id.contains("Jianyi") || id.contains("Sucheng") { return SourceInfo(script: .cangjie, label: "速") }
            if id.contains("WBX") || id.contains("WBH") || id.contains("Wubi") { return SourceInfo(script: .latin, label: "五") }
            if id.contains("Pinyin") || id.contains("ITABC") { return SourceInfo(script: .latin, label: "拼") }
            return SourceInfo(script: .latin, label: "中")
        }
        if id == "com.apple.keylayout.ABC" || id == "com.apple.keylayout.US" { return SourceInfo(script: .latin, label: "ABC") }
        return SourceInfo(script: .latin, label: name.isEmpty ? "ABC" : String(name.prefix(3)).uppercased())
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    /// hint: 띄울 때 잠깐 보여 줄 "닫는 방법" 안내. 키보드에는 닫기 키가 없다.
    func toggle(hint: String? = nil) {
        if isVisible { hide() } else { show(); if let hint { showHint(hint) } }
    }

    // 닫는 방법 안내: 키보드 한가운데에 떴다가, 키보드를 누르거나 몇 초가 지나면 사라진다. 터치를 가로채지 않는다.
    /// 안내가 뜰 자리: 키들이 놓인 부분의 가운데. 위쪽 손잡이와 아래쪽 여백을 뺀 곳이다.
    static func hintOrigin(keyboard k: NSRect, hint size: NSSize) -> NSPoint {
        let keysMidY = k.minY + KeyboardView.bottomMargin + (k.height - KeyboardView.handleHeight - KeyboardView.bottomMargin) / 2
        return NSPoint(x: k.midX - size.width / 2, y: keysMidY - size.height / 2)
    }

    private var hintPanel: NSPanel?
    private var hintWork: DispatchWorkItem?

    private func showHint(_ text: String) {
        guard let keyboard = panel else { return }
        let view = HintView.fitted(text: text, keyboardWidth: keyboard.frame.width)
        let size = view.fittingSize
        let p = hintPanel ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.ignoresMouseEvents = true
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.isReleasedWhenClosed = false
            hintPanel = p
            return p
        }()
        p.contentView = view
        p.setFrame(NSRect(origin: KeyboardController.hintOrigin(keyboard: keyboard.frame, hint: size), size: size), display: true)
        hintLeaving = false
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; p.animator().alphaValue = 1 }
        hintWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hideHint(animated: true) }
        hintWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
    }

    private var hintLeaving = false      // 사라지는 중. 그동안 또 눌러도 다시 시작하지 않는다

    private func hideHint(animated: Bool, duration: Double = 0.4) {
        hintWork?.cancel()
        hintWork = nil
        guard let p = hintPanel, p.isVisible else { return }
        guard animated else { hintLeaving = false; p.orderOut(nil); return }
        guard !hintLeaving else { return }
        hintLeaving = true
        NSAnimationContext.runAnimationGroup({ $0.duration = duration; p.animator().alphaValue = 0 }, completionHandler: { [weak self] in
            // 사라지는 사이에 키보드를 닫았다 다시 열어 안내가 새로 떴으면 건드리지 않는다.
            guard let self, self.hintLeaving else { return }
            self.hintLeaving = false
            p.orderOut(nil)
        })
    }

    func show() {
        if panel == nil { build() }
        readLanguage()
        resize()
        panel?.alphaValue = CGFloat(opacity)
        panel?.orderFrontRegardless()
        timer?.invalidate()
        var ticks = 0
        timer = Timer.every(0.03) { [weak self] in
            self?.model.tick(time: ProcessInfo.processInfo.systemUptime)
            ticks += 1
            if ticks % 30 == 0 { self?.readLanguage() }     // 1초쯤마다 입력 언어를 다시 확인한다
        }
        Log.write("화면 키보드를 띄웁니다")
        onVisibilityChange?()
    }

    func hide() {
        timer?.invalidate()
        timer = nil
        claims = [:]
        model.cancelAll()
        hideHint(animated: false)
        panel?.orderOut(nil)
        Log.write("화면 키보드를 닫습니다")
        onVisibilityChange?()
    }

    func setScreen(_ rect: CGRect) {
        screen = rect
        if isVisible { resize() }
    }

    /// 이번 프레임의 손가락 가운데 키보드가 가져갈 것을 처리하고, 나머지(제스처로 볼 것)를 돌려준다.
    func filter(_ touches: [Touch]) -> [Touch] {
        var rest: [Touch] = []
        var present = Set<Int>()
        for t in touches {
            present.insert(t.id)
            let global = CGPoint(x: screen.minX + t.x * screen.width, y: screen.minY + t.y * screen.height)
            if let claim = claims[t.id] {
                switch claim {
                case .key:
                    if let local = local(global, clamp: true) { model.touchMoved(t.id, to: view?.position(at: local)) }
                case .drag(let last):
                    move(by: CGPoint(x: global.x - last.x, y: global.y - last.y))
                    claims[t.id] = .drag(global)
                case .resize:
                    continueResize(to: global)
                }
            } else if !known.contains(t.id), isVisible, let local = local(global, clamp: false), let view {
                // 새로 닿은 손가락이 키보드 위에 있다. 옮기거나 크기를 바꿀 때도 안내는 치운다(키는 touchDown 에서 치운다).
                if view.corner(at: local) != nil || view.isHandle(local) { hideHint(animated: true, duration: 0.15) }
                if let corner = view.corner(at: local), resizing == nil {
                    claims[t.id] = .resize
                    beginResize(corner, at: global)
                } else if view.isHandle(local) {
                    claims[t.id] = .drag(global)
                } else {
                    claims[t.id] = .key
                    model.touchDown(t.id, at: view.position(at: local), time: ProcessInfo.processInfo.systemUptime)
                }
            } else {
                rest.append(t)
            }
        }
        for (id, claim) in claims where !present.contains(id) {
            claims[id] = nil
            switch claim {
            case .key: model.touchUp(id)
            case .drag: saveOrigin()
            case .resize: endResize()
            }
        }
        known = present
        return rest
    }

    /// 신호가 끊겼을 때: 누르고 있던 키를 입력하지 않고 놓는다.
    func cancelTouches() {
        if claims.values.contains(where: { if case .resize = $0 { return true } else { return false } }) { endResize() }
        claims = [:]
        known = []
        model.cancelAll()
    }

    /// 화면 좌표(왼쪽 위 원점)를 키보드 그림 안의 좌표로 바꾼다. 키보드 밖이면 nil (clamp 면 가장 가까운 안쪽 점).
    private func local(_ global: CGPoint, clamp: Bool) -> CGPoint? {
        guard let panel, let top = NSScreen.screens.first?.frame.height else { return nil }
        let f = panel.frame
        var p = CGPoint(x: global.x - f.minX, y: global.y - (top - f.maxY))
        if !clamp { return CGRect(origin: .zero, size: f.size).contains(p) ? p : nil }
        p.x = min(max(p.x, 0), f.width - 1)
        p.y = min(max(p.y, 0), f.height - 1)
        return p
    }

    private func move(by delta: CGPoint) {
        guard let panel else { return }
        var origin = panel.frame.origin
        origin.x += delta.x
        origin.y -= delta.y          // 화면 좌표는 아래로 갈수록 커지고, 창 좌표는 위로 갈수록 커진다
        panel.setFrameOrigin(origin)
    }

    private func saveOrigin() {
        guard let o = panel?.frame.origin else { return }
        UserDefaults.standard.set([Double(o.x), Double(o.y)], forKey: "keyboardOrigin")
    }

    static func size(forScreenWidth width: CGFloat, fraction: Double) -> NSSize {
        let w = (width * CGFloat(min(max(fraction, 0.3), 1))).rounded()
        let unit = (w - 16) / CGFloat(KeyboardModel.unitsPerRow)
        return NSSize(width: w, height: (unit * 0.82 * 5 + KeyboardView.handleHeight + KeyboardView.bottomMargin).rounded())
    }

    /// 크기를 맞추고 자리를 정한다. 이미 떠 있으면 아래 가운데를 기준으로 크기만 바꾸고,
    /// 처음이면 지난번에 두었던 자리(화면 안일 때) 또는 화면 아래쪽 가운데에 둔다.
    private func resize() {
        guard let panel, let top = NSScreen.screens.first?.frame.height else { return }
        let size = KeyboardController.size(forScreenWidth: screen.width, fraction: sizeFraction)
        let area = NSRect(x: screen.minX, y: top - screen.maxY, width: screen.width, height: screen.height)   // 창 좌표로 바꾼 화면
        var origin = NSPoint(x: area.midX - size.width / 2, y: area.minY + 60)
        if placed {
            origin = NSPoint(x: panel.frame.midX - size.width / 2, y: panel.frame.minY)
        } else if let saved = UserDefaults.standard.array(forKey: "keyboardOrigin") as? [Double], saved.count == 2 {
            origin = NSPoint(x: saved[0], y: saved[1])
        }
        // 손잡이가 화면 밖으로 나가 잡을 수 없게 되는 일이 없도록 화면 안으로 당긴다.
        origin.x = min(max(origin.x, area.minX - size.width / 2), area.maxX - size.width / 2)
        origin.y = min(max(origin.y, area.minY), area.maxY - size.height)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        placed = true
    }

    private func build() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 300), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.level = .statusBar                 // 보통 창과 전체 화면 앱 위, 터치 표시보다는 아래
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        let v = KeyboardView(model: model)
        v.onResizeBegan = { [weak self] corner, point in
            guard let self else { return }
            self.hideHint(animated: true, duration: 0.15)
            self.beginResize(corner, at: self.flipped(point))
        }
        v.onResizeMoved = { [weak self] point in
            guard let self else { return }
            self.continueResize(to: self.flipped(point))
        }
        v.onResizeEnded = { [weak self] in self?.endResize() }
        v.onMouseDrag = { [weak self, weak p] event in
            self?.hideHint(animated: false)
            p?.performDrag(with: event)
            self?.saveOrigin()
        }
        p.contentView = v
        panel = p
        view = v
    }

    /// 확인용: 키보드를 띄우지 않고 그림으로 저장한다.
    static func snapshot(to path: String, shifted: Bool, script: KeyScript, label: String, hint: String? = nil, fraction: Double = 0.7) -> Bool {
        let model = KeyboardModel()
        model.script = script
        model.languageLabel = label
        if shifted {
            model.touchDown(0, at: .init(row: 3, column: 0), time: 0)
            model.touchUp(0)
        }
        let view = KeyboardView(model: model)
        view.frame = NSRect(origin: .zero, size: size(forScreenWidth: 1920, fraction: fraction))
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let hint, let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            // 안내가 실제로 뜨는 자리에 겹쳐 그린다.
            let mark = HintView.fitted(text: hint, keyboardWidth: view.bounds.width)
            let origin = hintOrigin(keyboard: view.bounds, hint: mark.fittingSize)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ctx
            ctx.cgContext.translateBy(x: origin.x, y: origin.y)
            mark.draw(mark.bounds)
            NSGraphicsContext.restoreGraphicsState()
        }
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }
}
