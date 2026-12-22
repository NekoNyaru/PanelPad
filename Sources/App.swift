import AppKit
import IOKit.hid
import ApplicationServices
import ServiceManagement

// MARK: 기록

enum Log {
    static let path = NSHomeDirectory() + "/Library/Logs/PanelPad.log"
    private static var handle: FileHandle?
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss.SSS"
        return f
    }()

    /// 기록 파일을 남기고 있는가. 기본은 끔이고, 설정 창의 "검증" 쪽에서 켠다.
    static var enabled: Bool { handle != nil }

    static func start() {
        guard handle == nil else { return }
        let fm = FileManager.default
        if let size = (try? fm.attributesOfItem(atPath: path))?[.size] as? Int, size > 2_000_000 {
            try? fm.removeItem(atPath: path)
        }
        if !fm.fileExists(atPath: path) { fm.createFile(atPath: path, contents: nil) }
        handle = FileHandle(forWritingAtPath: path)
        handle?.seekToEndOfFile()
    }

    static func stop() {
        try? handle?.close()
        handle = nil
    }

    /// 기록이 꺼져 있으면 아무것도 하지 않는다.
    static func write(_ text: String) {
        guard handle != nil, let data = "\(stamp.string(from: Date())) \(text)\n".data(using: .utf8) else { return }
        handle?.write(data)
    }
}

extension Timer {
    /// 되풀이 타이머. 메뉴가 열려 있거나 무언가를 끄는 동안에도 멈추지 않는다.
    @discardableResult
    static func every(_ interval: TimeInterval, _ block: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in block() }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

// MARK: 설정

/// ~/Library/Application Support/PanelPad/config.json. 파일이 바뀌면 다음 터치부터 반영된다.
struct Config: Codable {
    var invertScroll = false          // 스크롤 방향 반대로
    var scrollSpeed = 1.0
    var momentum = true               // 손을 뗀 뒤 스크롤이 조금 더 이어진다
    var moveCursorOnScroll = true     // 스크롤 시작 때 포인터를 손가락 위치로 옮긴다
    var tapClick = true               // 한 손가락 터치를 누르기·끌기로
    var longPressRightClick = true    // 한 손가락으로 길게 누르면 우클릭
    var longPressSeconds = 0.6
    var twoFingerTapRightClick = true // 두 손가락으로 톡 치면 우클릭
    var tapMaxSeconds = 0.3           // 두 손가락 톡으로 보는 최대 시간
    var multiTapSeconds = 0.45        // 세·네 손가락 톡으로 보는 최대 시간
    // 거리는 mm 로 적는다. 화면이 알려 준 실제 크기로 포인트로 바꿔 쓰므로, 화면이 크든 작든 같은 손동작이 된다.
    var pinchTravelMM = 8.5           // 네 손가락 오므리기·벌리기: 손가락들이 가운데 쪽으로 평균 이만큼(mm) 움직이면 인정. 클수록 더 크게 움직여야 한다
    var pinchZoom = true              // 두 손가락을 벌리거나 오므려 확대·축소
    var zoomStartMM = 4.3             // 확대·축소가 시작되는 손가락 간격 변화(mm)
    var smoothZoom = true             // 트랙패드의 확대 제스처를 흉내 낸다. 끄면 ⌘+/⌘− 를 보낸다
    var zoomStepMM = 17.0             // ⌘+/⌘− 를 한 번 보내는 손가락 간격 변화(mm)
    var zoomSpeed = 1.0               // smoothZoom 의 확대 빠르기
    var showTouches = true            // 손가락이 닿은 자리를 화면에 표시
    var touchIndicatorSize = 44.0     // 표시 동그라미의 지름(포인트)
    var touchIndicatorOpacity = 1.0   // 표시의 진하기(0.1~1, 1이 가장 진함)
    var keyboardSize = 0.7            // 화면 키보드의 너비(화면 너비 대비 0.4~1)
    var keyboardOpacity = 0.95        // 화면 키보드의 진하기(0.3~1)
    var keyboardLanguageShortcut = "ctrl+opt+space"   // 언어 키가 보낼 단축키: 시스템의 "입력 메뉴에서 다음 소스 선택"
    var deviceVendorID = 0            // 받을 터치 화면의 제조사 번호(십진수). 0 이면 처음 발견한 터치 화면
    var deviceProductID = 0           // 제품 번호. 0 이면 그 제조사의 아무 제품
    var display = ""                  // 터치 패널이 붙은 화면의 이름. 비우면 자동(Displays.swift 참고)
    var language = "auto"             // 화면에 나오는 글의 언어: auto(시스템을 따름), ko, en, ja, zh(간체), zh-Hant(번체)
    var swipeDistanceMM = 29.0        // 스와이프 인정 거리(mm)
    var actions: [String: String] = [:]   // 제스처별 동작. 적지 않은 제스처는 기본 동작(Actions.swift 참고)
    var excludedApps: [String] = []   // 이 앱들이 맨 앞에 있을 때는 제스처를 끈다(번들 ID)
    var edgeWidthMM = 5.0             // 가장자리로 보는 폭(mm)
    var edgeDistanceMM = 17.0         // 가장자리 쓸기로 인정하는 이동 거리(mm)
    var logging = false               // 기록 파일(~/Library/Logs/PanelPad.log)을 남길지. 문제를 알릴 때만 켠다
    var rawLogCount = 300             // 기록을 켠 뒤 처음 몇 개의 보고를 그대로 기록할지

    static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PanelPad")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }()

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Config()
        invertScroll = try c.decodeIfPresent(Bool.self, forKey: .invertScroll) ?? d.invertScroll
        scrollSpeed = try c.decodeIfPresent(Double.self, forKey: .scrollSpeed) ?? d.scrollSpeed
        momentum = try c.decodeIfPresent(Bool.self, forKey: .momentum) ?? d.momentum
        moveCursorOnScroll = try c.decodeIfPresent(Bool.self, forKey: .moveCursorOnScroll) ?? d.moveCursorOnScroll
        tapClick = try c.decodeIfPresent(Bool.self, forKey: .tapClick) ?? d.tapClick
        longPressRightClick = try c.decodeIfPresent(Bool.self, forKey: .longPressRightClick) ?? d.longPressRightClick
        longPressSeconds = try c.decodeIfPresent(Double.self, forKey: .longPressSeconds) ?? d.longPressSeconds
        twoFingerTapRightClick = try c.decodeIfPresent(Bool.self, forKey: .twoFingerTapRightClick) ?? d.twoFingerTapRightClick
        pinchZoom = try c.decodeIfPresent(Bool.self, forKey: .pinchZoom) ?? d.pinchZoom
        tapMaxSeconds = try c.decodeIfPresent(Double.self, forKey: .tapMaxSeconds) ?? d.tapMaxSeconds
        multiTapSeconds = try c.decodeIfPresent(Double.self, forKey: .multiTapSeconds) ?? d.multiTapSeconds
        pinchTravelMM = try c.decodeIfPresent(Double.self, forKey: .pinchTravelMM) ?? d.pinchTravelMM
        zoomStartMM = try c.decodeIfPresent(Double.self, forKey: .zoomStartMM) ?? d.zoomStartMM
        smoothZoom = try c.decodeIfPresent(Bool.self, forKey: .smoothZoom) ?? d.smoothZoom
        zoomStepMM = try c.decodeIfPresent(Double.self, forKey: .zoomStepMM) ?? d.zoomStepMM
        zoomSpeed = try c.decodeIfPresent(Double.self, forKey: .zoomSpeed) ?? d.zoomSpeed
        showTouches = try c.decodeIfPresent(Bool.self, forKey: .showTouches) ?? d.showTouches
        touchIndicatorSize = try c.decodeIfPresent(Double.self, forKey: .touchIndicatorSize) ?? d.touchIndicatorSize
        touchIndicatorOpacity = try c.decodeIfPresent(Double.self, forKey: .touchIndicatorOpacity) ?? d.touchIndicatorOpacity
        keyboardSize = try c.decodeIfPresent(Double.self, forKey: .keyboardSize) ?? d.keyboardSize
        keyboardOpacity = try c.decodeIfPresent(Double.self, forKey: .keyboardOpacity) ?? d.keyboardOpacity
        keyboardLanguageShortcut = try c.decodeIfPresent(String.self, forKey: .keyboardLanguageShortcut) ?? d.keyboardLanguageShortcut
        // 예전 기본값 ⌃Space 는 직전 입력 소스와 번갈아 바뀌기만 해서, 입력 소스가 셋 이상이면 나머지로 갈 수 없었다.
        if keyboardLanguageShortcut == "ctrl+space" { keyboardLanguageShortcut = d.keyboardLanguageShortcut }
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? d.language
        deviceVendorID = try c.decodeIfPresent(Int.self, forKey: .deviceVendorID) ?? d.deviceVendorID
        deviceProductID = try c.decodeIfPresent(Int.self, forKey: .deviceProductID) ?? d.deviceProductID
        display = try c.decodeIfPresent(String.self, forKey: .display) ?? d.display
        swipeDistanceMM = try c.decodeIfPresent(Double.self, forKey: .swipeDistanceMM) ?? d.swipeDistanceMM
        actions = try c.decodeIfPresent([String: String].self, forKey: .actions) ?? d.actions
        excludedApps = try c.decodeIfPresent([String].self, forKey: .excludedApps) ?? d.excludedApps
        edgeWidthMM = try c.decodeIfPresent(Double.self, forKey: .edgeWidthMM) ?? d.edgeWidthMM
        edgeDistanceMM = try c.decodeIfPresent(Double.self, forKey: .edgeDistanceMM) ?? d.edgeDistanceMM
        logging = try c.decodeIfPresent(Bool.self, forKey: .logging) ?? d.logging
        rawLogCount = try c.decodeIfPresent(Int.self, forKey: .rawLogCount) ?? d.rawLogCount
    }

    func action(for gesture: Gesture) -> String { actions[gesture.rawValue] ?? gesture.defaultAction }

    static func load() -> Config {
        guard let data = try? Data(contentsOf: url) else {
            let c = Config()
            c.save()
            return c
        }
        do { return try JSONDecoder().decode(Config.self, from: data) } catch {
            Log.write("설정 파일을 읽지 못해 기본값을 씁니다: \(error.localizedDescription)")
            return Config()
        }
    }

    func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(self) { try? data.write(to: Config.url, options: .atomic) }
    }

    static func modified() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}

// MARK: 화면으로 내보내기

/// 제스처를 실제 스크롤·단축키·앱 실행으로 바꾼다. "손쉬운 사용" 권한이 있어야 동작한다.
final class SystemOutput: GestureOutput {
    var config = Config()
    private var remainder = CGPoint.zero
    private var coast: Timer?
    private var coastVelocity = CGPoint.zero
    private var startPoint = CGPoint.zero      // 지금 하는 스크롤·끌기·확대가 시작된 자리

    /// 좌표를 " (x, y)" 꼴로.
    private func at(_ p: CGPoint) -> String { " (\(Int(p.x)), \(Int(p.y)))" }

    func scrollBegan(at point: CGPoint) {
        stopCoast()
        remainder = .zero
        startPoint = point
        Log.write("스크롤 시작 (\(Int(point.x)), \(Int(point.y)))")
        guard config.moveCursorOnScroll else { return }
        CGWarpMouseCursorPosition(point)
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    func scroll(dx: Double, dy: Double) { postScroll(dx: dx, dy: dy) }

    func scrollEnded(velocityX: Double, velocityY: Double) {
        Log.write(String(format: "스크롤 끝 (속도 %.0f, %.0f)", velocityX, velocityY))
        Recent.add(L("두 손가락 스크롤") + at(startPoint))
        guard config.momentum, hypot(velocityX, velocityY) > 250 else { return }
        coastVelocity = CGPoint(x: velocityX, y: velocityY)
        coast = Timer.every(1.0 / 60) { [weak self] in
            guard let self else { return }
            self.coastVelocity.x *= 0.955
            self.coastVelocity.y *= 0.955
            if hypot(self.coastVelocity.x, self.coastVelocity.y) < 25 { self.stopCoast(); return }
            self.postScroll(dx: Double(self.coastVelocity.x) / 60, dy: Double(self.coastVelocity.y) / 60)
        }
    }

    func stopCoast() {
        coast?.invalidate()
        coast = nil
    }

    /// 손가락을 따라 내용이 움직이도록 보낸다: 손가락이 아래로 가면 내용도 아래로.
    private func postScroll(dx: Double, dy: Double) {
        let sign = config.invertScroll ? -1.0 : 1.0
        remainder.x += dx * config.scrollSpeed * sign
        remainder.y += dy * config.scrollSpeed * sign
        let ix = Int32(remainder.x.rounded(.towardZero)), iy = Int32(remainder.y.rounded(.towardZero))
        guard ix != 0 || iy != 0 else { return }
        remainder.x -= Double(ix)
        remainder.y -= Double(iy)
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: iy, wheel2: ix, wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    var screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    var pointsPerMM = GestureEngine.referencePointsPerMM     // 화면 1mm 가 몇 포인트인지

    // 다섯 손가락 이상은 네 손가락과 같은 동작을 한다.
    func swipe(fingers: Int, direction: SwipeDirection) {
        perform(Gesture(rawValue: "swipe\(min(fingers, 4))\(direction.rawValue)"))
    }

    func multiTap(fingers: Int) { perform(fingers == 3 ? .tap3 : .tap4) }

    func pinch(fingers: Int, spread: Bool) { perform(spread ? .pinchOut : .pinchIn) }

    func edgeSwipe(_ edge: ScreenEdge) { perform(Gesture.edge(edge)) }

    private func perform(_ gesture: Gesture?) {
        guard let gesture else { return }
        stopCoast()
        let action = config.action(for: gesture)
        guard action != "none" else {
            Recent.add("\(gesture.title) → \(GestureAction.title(for: action))")   // 인식은 됐다는 것을 보여 준다
            return
        }
        let done = GestureAction.run(action, screen: screen, gesture: gesture)
        Log.write("\(gesture.title) → \(GestureAction.title(for: action))" + (done ? "" : " (실행하지 못함)"))
        Recent.add("\(gesture.title) → \(GestureAction.title(for: action))" + (done ? "" : " · " + L("실행하지 못함")))
    }

    // 한 손가락 터치. 연달아 같은 자리를 누르면 두 번 클릭(더블 클릭)으로 센다.
    private var lastClickTime = 0.0
    private var lastClickPoint = CGPoint.zero
    private var clickCount = 0

    func tap(at point: CGPoint) {
        stopCoast()
        let now = ProcessInfo.processInfo.systemUptime
        let near = Double(hypot(point.x - lastClickPoint.x, point.y - lastClickPoint.y)) < 6.4 * pointsPerMM   // 6.4mm 안
        clickCount = now - lastClickTime <= NSEvent.doubleClickInterval && near ? clickCount + 1 : 1
        lastClickTime = now
        lastClickPoint = point
        Log.write("누르기 (\(Int(point.x)), \(Int(point.y)))" + (clickCount > 1 ? " ×\(clickCount)" : ""))
        Recent.add(L("누르기") + (clickCount > 1 ? " ×\(clickCount)" : "") + at(point))
        mouse(.mouseMoved, point)
        mouse(.leftMouseDown, point, clicks: clickCount)
        mouse(.leftMouseUp, point, clicks: clickCount)
    }

    func dragBegan(at point: CGPoint) {
        stopCoast()
        clickCount = 0
        startPoint = point
        Log.write("끌기 시작 (\(Int(point.x)), \(Int(point.y)))")
        mouse(.mouseMoved, point)
        mouse(.leftMouseDown, point, clicks: 1)
    }

    func dragMoved(to point: CGPoint) { mouse(.leftMouseDragged, point, clicks: 1) }

    func dragEnded(at point: CGPoint) {
        Log.write("끌기 끝 (\(Int(point.x)), \(Int(point.y)))")
        Recent.add(L("끌기") + at(startPoint) + " →" + at(point))
        mouse(.leftMouseUp, point, clicks: 1)
    }

    private func mouse(_ type: CGEventType, _ point: CGPoint, clicks: Int = 0, button: CGMouseButton = .left) {
        guard let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button) else { return }
        if clicks > 0 { e.setIntegerValueField(.mouseEventClickState, value: Int64(clicks)) }
        e.post(tap: .cghidEventTap)
    }

    var onRightClick: ((CGPoint) -> Void)?

    func rightClick(at point: CGPoint) {
        stopCoast()
        clickCount = 0
        onRightClick?(point)
        Log.write("우클릭 (\(Int(point.x)), \(Int(point.y)))")
        Recent.add(L("우클릭") + at(point))
        mouse(.mouseMoved, point)
        mouse(.rightMouseDown, point, clicks: 1, button: .right)
        mouse(.rightMouseUp, point, clicks: 1, button: .right)
    }

    // 두 손가락 확대·축소. 기본은 ⌘+ / ⌘− 를 간격 변화에 맞춰 여러 번 보낸다.
    // smoothZoom 을 켜면 트랙패드가 보내는 확대 제스처를 흉내 낸다(애플이 공개하지 않은 형식이라 OS 가 바뀌면 안 될 수 있다).
    private var zoomAccum = 0.0
    private var zoomSteps = 0
    private var zoomSmooth = false

    func zoomBegan(at point: CGPoint) {
        stopCoast()
        zoomAccum = 0
        zoomSteps = 0
        zoomSmooth = config.smoothZoom
        startPoint = point
        Log.write("확대·축소 시작 (\(Int(point.x)), \(Int(point.y)))" + (zoomSmooth ? " [제스처 흉내]" : ""))
        if config.moveCursorOnScroll {   // 포인터 아래를 중심으로 확대되는 앱이 많다
            CGWarpMouseCursorPosition(point)
            mouse(.mouseMoved, point)
        }
        if zoomSmooth { magnify(0, phase: 1) }
    }

    func zoom(distance: Double, magnification: Double) {
        if zoomSmooth {
            magnify(magnification * config.zoomSpeed, phase: 2)
            return
        }
        let step = max(config.zoomStepMM, 2) * pointsPerMM
        zoomAccum += distance
        while zoomAccum >= step { zoomAccum -= step; zoomSteps += 1; commandKey(24) }    // ⌘=  (확대)
        while zoomAccum <= -step { zoomAccum += step; zoomSteps -= 1; commandKey(27) }   // ⌘−  (축소)
    }

    func zoomEnded() {
        if zoomSmooth { magnify(0, phase: 4) }
        Log.write("확대·축소 끝" + (zoomSmooth ? "" : " (\(zoomSteps > 0 ? "+" : "")\(zoomSteps)단계)"))
        Recent.add(L("확대·축소") + at(startPoint))
    }

    /// 확대 제스처 이벤트: 종류 29(제스처), 필드 110 = 8(확대), 132 = 단계(1 시작, 2 진행, 4 끝), 113 = 확대량.
    private func magnify(_ amount: Double, phase: Int64) {
        guard let e = CGEvent(source: nil), let type = CGEventType(rawValue: 29),
              let kind = CGEventField(rawValue: 110), let phaseField = CGEventField(rawValue: 132),
              let value = CGEventField(rawValue: 113) else { return }
        e.type = type
        e.setIntegerValueField(kind, value: 8)
        e.setIntegerValueField(phaseField, value: phase)
        e.setDoubleValueField(value, value: amount)
        e.post(tap: .cghidEventTap)
    }

    private func commandKey(_ key: CGKeyCode) { Keys.press(key, [.command]) }

    func note(_ text: String) { Log.write(text) }

}

// MARK: 패널 읽기

/// 패널의 입력 방식: 0 = 마우스 흉내(전원을 켠 직후 상태), 2 = 여러 손가락 보고.
private enum InputMode: Int { case mouse = 0, multiTouch = 2 }

/// 터치 화면을 찾아 보고를 받는다. 특정 제품에 맞춰 두지 않고, 기기가 알려 주는 설명서를 읽어 보고의 모양을 알아낸다.
final class PanelReader {
    let engine: GestureEngine
    /// 받을 기기를 고른다. 둘 다 0 이면 처음 발견한 (내장이 아닌) 터치 화면을 쓴다.
    var vendorID = 0, productID = 0
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?             // 지금 쓰는 터치 화면. 하나만 쓴다
    private var layout = TouchLayout.wingCool
    private var assembler = FrameAssembler()
    private var rawLeft = 0
    private(set) var deviceName = ""
    private(set) var opened = false
    private(set) var openError: IOReturn = kIOReturnSuccess
    private(set) var reportCount = 0
    private(set) var status: PanelStatus?    // 지금 쓰는 터치 화면. 없으면 nil
    /// 진단용(영어): 발견한 터치 화면마다 받아들였는지, 왜 건너뛰었는지, 설명서 원본. 문제를 알릴 때 복사해 붙인다.
    private(set) var seen: [String] = []
    var onFrameStart: (() -> Void)?
    var onTouches: (([Touch]) -> Void)?      // 프레임마다, 닿아 있는 손가락 전부
    var filter: (([Touch]) -> [Touch])?      // 제스처로 보기 전에 먼저 손가락을 가져갈 곳(화면 키보드)
    var onCancel: (() -> Void)?              // 신호가 끊기거나 멈췄을 때
    /// 정해 두면 손가락을 제스처로 보지 않고 여기로만 넘긴다(터치해서 화면을 고르는 동안).
    var capture: (([Touch]) -> Void)?
    private(set) var suspended = false       // 잠시 끔: 패널을 원래의 한 손가락 방식으로 돌려놓고 보고를 무시한다

    func setSuspended(_ on: Bool) {
        guard on != suspended else { return }
        suspended = on
        if on {
            assembler.reset()
            engine.end(time: ProcessInfo.processInfo.systemUptime)
            onTouches?([])
            onCancel?()
            setInputMode(.mouse)
        } else {
            setInputMode(.multiTouch)
        }
    }
    var connected: Bool { device != nil }

    init(engine: GestureEngine, rawLogCount: Int) {
        self.engine = engine
        rawLeft = rawLogCount
    }

    /// 기록을 새로 켰을 때: 지금 기기의 상태를 적고, 보고 원본을 처음부터 다시 센다.
    func logStarted(rawLogCount: Int) {
        rawLeft = rawLogCount
        seen.forEach { Log.write($0) }
    }

    private func remember(_ line: String) {
        seen.append(line)
        if seen.count > 8 { seen.removeFirst(seen.count - 8) }
    }

    func open() {
        guard manager == nil else { return }
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // 디지타이저(0x0D) 가운데 터치 화면(0x04)만 찾는다. 트랙패드(0x05)나 펜(0x02)은 대상이 아니다.
        let match: [String: Any] = [kIOHIDDeviceUsagePageKey: 0x0D, kIOHIDDeviceUsageKey: 0x04]
        IOHIDManagerSetDeviceMatching(mgr, match as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(mgr, { ctx, _, _, device in
            Unmanaged<PanelReader>.fromOpaque(ctx!).takeUnretainedValue().attached(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(mgr, { ctx, _, _, device in
            Unmanaged<PanelReader>.fromOpaque(ctx!).takeUnretainedValue().detached(device)
        }, ctx)
        IOHIDManagerRegisterInputReportCallback(mgr, { ctx, _, sender, _, reportID, report, length in
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            Unmanaged<PanelReader>.fromOpaque(ctx!).takeUnretainedValue().received(sender, reportID, bytes)
        }, ctx)
        // 기본 모드에만 걸어 두면 이 앱의 메뉴가 열려 있거나 슬라이더를 끄는 동안 보고가 쌓였다가 한꺼번에 처리된다.
        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let result = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        opened = result == kIOReturnSuccess
        if opened || result != openError {   // 같은 실패를 2초마다 되풀이해 적지 않는다
            Log.write("패널 열기: \(opened ? "성공" : String(format: "실패 0x%08X", UInt32(bitPattern: result)))")
        }
        openError = result
        if opened {
            manager = mgr
        } else {
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        }
    }

    private func attached(_ found: IOHIDDevice) {
        func number(_ key: String) -> Int { IOHIDDeviceGetProperty(found, key as CFString) as? Int ?? 0 }
        let vendor = number(kIOHIDVendorIDKey), product = number(kIOHIDProductIDKey)
        let name = IOHIDDeviceGetProperty(found, kIOHIDProductKey as CFString) as? String ?? "?"
        let builtIn = IOHIDDeviceGetProperty(found, kIOHIDBuiltInKey as CFString) as? Bool ?? false
        let label = String(format: "%@ (%04x:%04x)", name, vendor, product)
        let descriptor = IOHIDDeviceGetProperty(found, kIOHIDReportDescriptorKey as CFString) as? Data
        let hex = descriptor.map { $0.map { String(format: "%02x", $0) }.joined() } ?? "unavailable"
        guard device == nil else {
            Log.write("터치 화면 \(label): 이미 다른 터치 화면을 쓰고 있어 건너뜁니다")
            remember("\(label): skipped, another touch screen is already in use")
            return
        }
        if vendorID != 0, vendor != vendorID || (productID != 0 && product != productID) {
            Log.write("터치 화면 \(label): 설정에서 고른 기기가 아니라 건너뜁니다")
            remember("\(label): skipped, not the device chosen in the config file")
            return
        }
        if builtIn, vendorID == 0 {
            Log.write("터치 화면 \(label): 내장 터치 화면은 macOS 가 직접 처리하므로 건너뜁니다")
            remember("\(label): skipped, built-in touch screen")
            return
        }
        guard let descriptor, let parsed = TouchLayout.parse([UInt8](descriptor)) else {
            Log.write("터치 화면 \(label): 보고 형식을 읽지 못해 건너뜁니다")
            remember("\(label): skipped, report descriptor not understood\n  descriptor: \(hex)")
            return
        }
        device = found
        deviceName = name
        layout = parsed
        assembler = FrameAssembler(layout: parsed)
        status = PanelStatus(label: label, slots: parsed.slots.count)
        remember(String(format: "%@: in use, report 0x%02X, %d slots per report, %d bytes, contact count %@, input mode %@\n  descriptor: %@",
                        label, parsed.reportID, parsed.slots.count, parsed.bodyLength,
                        parsed.contactCount == nil ? "no" : "yes", parsed.inputMode == nil ? "no" : "yes", hex))
        Log.write("터치 화면 연결: \(label)")
        Log.write(String(format: "보고 형식: 번호 0x%02X, 보고 하나에 손가락 %d자리, 본문 %d바이트, 손가락 수 칸 %@, 입력 방식 설정 %@",
                         parsed.reportID, parsed.slots.count, parsed.bodyLength,
                         parsed.contactCount == nil ? "없음" : "있음", parsed.inputMode == nil ? "없음" : "있음"))
        readContactMaximum()
        setInputMode(suspended ? .mouse : .multiTouch)
    }

    private func detached(_ gone: IOHIDDevice) {
        guard gone === device else { return }
        device = nil
        status = nil
        assembler.reset()
        engine.end(time: ProcessInfo.processInfo.systemUptime)
        onTouches?([])
        onCancel?()
        Log.write("연결 끊김")
    }

    private func received(_ sender: UnsafeMutableRawPointer?, _ reportID: UInt32, _ bytes: [UInt8]) {
        guard let device, sender == Unmanaged.passUnretained(device).toOpaque() else { return }
        reportCount += 1
        if rawLeft > 0 {
            rawLeft -= 1
            Log.write("보고 [터치] id=\(reportID) " + bytes.map { String(format: "%02x", $0) }.joined(separator: " "))
            if rawLeft == 0 { Log.write("(보고 원본 기록은 여기까지)") }
        }
        guard !suspended, reportID == UInt32(layout.reportID) else { return }
        guard var touches = assembler.feed(bytes) else { return }
        if let capture { capture(touches); return }
        if let filter { touches = filter(touches) }
        if !engine.isActive && !touches.isEmpty { onFrameStart?() }
        onTouches?(touches)
        engine.frame(touches, time: ProcessInfo.processInfo.systemUptime)
    }

    /// 보고가 끊긴 채 손가락이 남아 있는 것으로 보이면 정리한다.
    func watchdog() {
        let now = ProcessInfo.processInfo.systemUptime
        if engine.isActive && now - engine.lastFrameTime > 0.5 {
            assembler.reset()
            engine.end(time: now)
            onTouches?([])
            onCancel?()
        }
    }

    func applyMultiTouch() { if !suspended { setInputMode(.multiTouch) } }

    /// 종료할 때 패널을 원래의 마우스 흉내 방식으로 돌려놓는다.
    func restoreMouseMode() { setInputMode(.mouse) }

    /// Windows 가 패널을 연결할 때 하는 것과 같은 순서: 최대 손가락 수를 읽고, 입력 방식을 바꾼다.
    private func readContactMaximum() {
        guard let device, let id = layout.maxContactsReport else { return }
        var buf = [UInt8](repeating: 0, count: 8)
        var len = buf.count
        let r = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(id), &buf, &len)
        if r == kIOReturnSuccess {
            Log.write("최대 손가락 수 보고: " + buf.prefix(len).map { String(format: "%02x", $0) }.joined(separator: " "))
            // 보고 번호를 쓰는 기기는 첫 바이트가 번호다.
            let body = Array(buf.prefix(len).dropFirst(id == 0 ? 0 : 1))
            if let field = layout.maxContacts, !body.isEmpty {
                let n = TouchLayout.value(body, field)
                if n > 0 { status?.maxContacts = n }
            }
        } else {
            Log.write(String(format: "최대 손가락 수 읽기 실패 0x%08X", UInt32(bitPattern: r)))
        }
    }

    private func setInputMode(_ mode: InputMode) {
        guard let device else { return }
        guard var report = layout.inputModeReport(mode.rawValue), let id = layout.inputMode?.reportID else {
            Log.write("입력 방식을 바꾸는 설정이 없는 기기입니다. 이미 여러 손가락을 보고하는 기기라면 그대로 동작합니다")
            return
        }
        if id == 0 { report.removeFirst() }      // 보고 번호를 쓰지 않는 기기는 본문만 보낸다
        let r = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(id), report, report.count)
        status?.multiTouch = mode == .multiTouch && r == kIOReturnSuccess
        var back = [UInt8](repeating: 0, count: 8)
        var len = back.count
        let g = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(id), &back, &len)
        let read = g == kIOReturnSuccess ? back.prefix(len).map { String(format: "%02x", $0) }.joined(separator: " ") : "읽기 실패"
        Log.write(String(format: "입력 방식 %d 설정: %@ (다시 읽은 값: %@)", mode.rawValue,
                         r == kIOReturnSuccess ? "성공" : String(format: "실패 0x%08X", UInt32(bitPattern: r)), read))
    }
}

// MARK: 메뉴 막대 아이콘

/// 앱 아이콘과 같은 그림(위로 쓸어 올리는 세 손끝)을 배경 없이 그린다.
/// 색 없이 불투명도만 쓰는 그림이라 메뉴 막대가 밝든 어둡든 시스템이 알맞은 색으로 칠한다.
enum MenuBarIcon {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            draw(ctx)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "PanelPad"
        return image
    }

    /// 20×18 포인트 안에 그린다. 원점은 왼쪽 아래.
    static func draw(_ ctx: CGContext) {
        let r: CGFloat = 2.5
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let fade = CGGradient(colorsSpace: space, colors: [CGColor(gray: 0, alpha: 0.55), CGColor(gray: 0, alpha: 0)] as CFArray, locations: nil)!
        for (x, y) in [(4.0, 11.5), (10.0, 14.0), (16.0, 11.5)] as [(CGFloat, CGFloat)] {
            let length: CGFloat = 10
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: CGRect(x: x - r, y: y - length, width: r * 2, height: length + r),
                               cornerWidth: r, cornerHeight: r, transform: nil))
            ctx.clip()
            ctx.drawLinearGradient(fade, start: CGPoint(x: x, y: y), end: CGPoint(x: x, y: y - length), options: [])
            ctx.restoreGState()
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
    }

    /// 확인용: 밝은 메뉴 막대와 어두운 메뉴 막대에 올린 모습을 8배로 저장한다.
    static func snapshot(to path: String) -> Bool {
        let scale: CGFloat = 8, w = 20 * scale, h = 18 * scale, pad: CGFloat = 24
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: Int((w + pad * 2) * 2), height: Int(h + pad * 2), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        for (i, dark) in [false, true].enumerated() {
            let ox = CGFloat(i) * (w + pad * 2)
            ctx.setFillColor(dark ? CGColor(gray: 0.13, alpha: 1) : CGColor(gray: 0.93, alpha: 1))
            ctx.fill(CGRect(x: ox, y: 0, width: w + pad * 2, height: h + pad * 2))
            // 그림을 따로 그린 뒤 메뉴 막대처럼 한 가지 색으로 칠한다.
            guard let glyph = CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            glyph.scaleBy(x: scale, y: scale)
            draw(glyph)
            guard let mask = glyph.makeImage() else { return false }
            let rect = CGRect(x: ox + pad, y: pad, width: w, height: h)
            ctx.saveGState()
            ctx.clip(to: rect, mask: mask)
            ctx.setFillColor(dark ? CGColor(gray: 1, alpha: 1) : CGColor(gray: 0, alpha: 1))
            ctx.fill(rect)
            ctx.restoreGState()
        }
        guard let image = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
}

// MARK: 앱

final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    /// 메뉴 항목을 만든다. 한국어 원문을 항목에 적어 두어, 언어가 바뀌면 제목을 다시 붙일 수 있게 한다.
    static func item(_ korean: String, _ action: Selector?, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: L(korean), action: action, keyEquivalent: key)
        item.identifier = NSUserInterfaceItemIdentifier(korean)
        return item
    }
    private var paused = false
    private var excludedFront: String?      // 지금 맨 앞에 있는 "제외한 앱"의 이름
    private let pauseItem = AppController.item("잠시 끄기", #selector(togglePause), "")
    private let excludeItem = AppController.item("이 앱에서는 끄기", #selector(toggleExclude), "")
    private let loginItem = AppController.item("로그인할 때 실행", #selector(toggleLogin), "")
    private var menuFront: NSRunningApplication?
    private let engine = GestureEngine()
    private let output = SystemOutput()
    private var reader: PanelReader!
    private var config = Config.load()
    private var configDate = Config.modified()
    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let tapItem = AppController.item("한 손가락으로 누르기·끌기", #selector(toggleTap), "")
    private let longPressItem = AppController.item("길게 눌러 우클릭", #selector(toggleLongPress), "")
    private let twoTapItem = AppController.item("두 손가락 톡으로 우클릭", #selector(toggleTwoTap), "")
    private let zoomItem = AppController.item("두 손가락으로 확대·축소", #selector(toggleZoom), "")
    private let smoothZoomItem = AppController.item("부드러운 확대", #selector(toggleSmoothZoom), "")
    private let invertItem = AppController.item("스크롤 방향 반대로", #selector(toggleInvert), "")
    private let momentumItem = AppController.item("스크롤 관성", #selector(toggleMomentum), "")
    private let setup = SetupWindowController()
    private let overlay = TouchOverlay()
    private let keyboard = KeyboardController()
    private let keyboardItem = AppController.item("화면 키보드 열기", #selector(toggleKeyboard), "k")
    private var keyboardStatusItem: NSStatusItem?      // 키보드가 떠 있는 동안만 메뉴 막대에 보이는 닫기 단추
    private let touchesItem = AppController.item("터치 위치 표시", #selector(toggleTouches), "")
    private let settings = SettingsWindowController()
    private var saveWork: DispatchWorkItem?
    private let relaunched = CommandLine.arguments.contains("--relaunched")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if config.logging { Log.start() }
        Log.write("──── PanelPad 시작 ────")
        engine.output = output
        reader = PanelReader(engine: engine, rawLogCount: config.rawLogCount)
        reader.vendorID = config.deviceVendorID
        reader.productID = config.deviceProductID
        reader.onFrameStart = { [weak self] in self?.reloadConfigIfChanged() }
        reader.onTouches = { [weak self] in
            self?.overlay.update($0)
            self?.settings.showTouches($0)
        }
        Recent.onChange = { [weak self] in self?.settings.eventsChanged() }
        settings.diagnostics = { [weak self] in self?.diagnosticsText() ?? "" }
        settings.onFindDisplay = { [weak self] in self?.startPicker() }
        reader.filter = { [weak self] in self?.keyboard.filter($0) ?? $0 }
        reader.onCancel = { [weak self] in self?.keyboard.cancelTouches() }
        GestureAction.toggleKeyboard = { [weak self] gesture in self?.switchKeyboard(from: gesture) }
        keyboard.onVisibilityChange = { [weak self] in self?.updateKeyboardButton() }
        keyboard.onSizeChange = { [weak self] fraction in
            guard let self else { return }
            var changed = self.config
            changed.keyboardSize = (fraction * 100).rounded() / 100
            self.settingsChanged(changed)
        }
        output.onRightClick = { [weak self] point in
            guard let self else { return }
            self.overlay.pulse(at: point, on: self.engine.screen)
        }
        updateScreen()
        buildMenu()
        applyConfig()      // 메뉴를 만든 뒤에 불러야 체크 표시가 맞는다

        Log.write("권한: 입력 모니터링 \(Permission.input.granted ? "있음" : "없음"), 손쉬운 사용 \(Permission.accessibility.granted ? "있음" : "없음")")
        setup.onAllGranted = { [weak self] in self?.permissionsGranted() }
        settings.onChange = { [weak self] in self?.settingsChanged($0) }
        settings.onLanguageChange = { [weak self] language in
            guard let self, language != self.config.language else { return }
            self.config.language = language
            self.config.save()
            self.configDate = Config.modified()
            Log.write("언어를 \(language)(으)로 바꿉니다")
            self.applyLanguage()
        }
        tick()
        if !Permission.allGranted {
            Log.write("권한 안내 창을 띄웁니다")
            setup.show()
        }
        Timer.every(0.1) { [weak self] in self?.reader.watchdog() }
        Timer.every(2) { [weak self] in self?.tick() }
        Timer.every(0.5) { [weak self] in self?.refreshVerify() }

        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil,
                                                          queue: .main) { [weak self] _ in self?.updateSuspension() }
        updateSuspension()

        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.updateScreen()
        }
        // 화면이 꺼졌다 켜지면 패널이 마우스 흉내로 돌아갈 수 있어 다시 설정한다.
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.reader.applyMultiTouch() }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        output.stopCoast()
        if saveWork != nil { config.save() }
        reader.restoreMouseMode()
        Log.write("──── 종료 ────")
    }

    /// 권한이 생기면 패널을 열고, 메뉴의 상태 줄을 고친다.
    private func tick() {
        // 권한이 없을 때 패널을 열려고 하면 시스템 확인 창이 먼저 떠 버리므로, 허용된 뒤에만 연다.
        let input = Permission.input.granted
        if input && !reader.opened { reader.open() }
        let ax = Permission.accessibility.granted
        let text: String
        if !reader.opened {
            text = input ? L("패널을 열지 못함 · 앱을 다시 실행해 주세요") : L("입력 모니터링 권한이 필요합니다")
        } else if !reader.connected {
            text = L("터치 패널을 찾지 못함")
        } else if !ax {
            text = L("손쉬운 사용 권한이 필요합니다")
        } else if paused {
            text = L("잠시 꺼 둠 · 한 손가락 터치만 됩니다")
        } else if let name = excludedFront {
            text = L("‘%@’에서는 꺼 둠", name)
        } else {
            text = L("동작 중 · 받은 보고 %d개", reader.reportCount)
        }
        statusLine.title = text
        statusItem.button?.appearsDisabled = !(reader.opened && reader.connected && ax) || reader.suspended
        if picker.isOpen { picker.setStatus(pickerStatus()) }
        // 터치 화면일 수 있는 화면이 여럿이고 아직 고르지 않았으면, 준비가 되었을 때 한 번 물어본다.
        if !pickerAsked, target?.reason == .ambiguous, reader.opened, reader.connected, ax, !reader.suspended, !setup.isVisible {
            pickerAsked = true
            Log.write("터치 화면일 수 있는 화면이 여럿이라 터치해서 고르는 화면을 띄웁니다")
            startPicker()
        }
    }

    /// 안내 창에서 두 권한이 모두 켜졌을 때. 입력 모니터링은 앱을 다시 띄워야 적용되는 경우가 있다.
    private func permissionsGranted() {
        Log.write("두 권한이 모두 허용되었습니다")
        tick()
        if reader.opened {
            setup.setFooter(L("준비되었습니다. 이제 터치 제스처를 쓸 수 있습니다."))
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.setup.close() }
        } else if !relaunched {
            setup.setFooter(L("허용되었습니다. 적용하려고 앱을 다시 시작합니다…"))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.relaunch() }
        } else {
            Log.write("다시 시작한 뒤에도 패널을 열지 못했습니다")
            setup.setFooter(L("권한은 허용됐지만 패널을 열지 못했습니다. 메뉴에서 종료한 뒤 다시 실행해 주세요."))
        }
    }

    private func relaunch() {
        Log.write("권한을 적용하려고 다시 시작합니다")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\" --args --relaunched", Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }

    @objc private func showSetup() { setup.show() }

    // 터치 인식 검증

    private var rateCount = 0      // 지난번에 잰 때의 보고 수

    /// 설정 창의 "검증" 쪽이 보이는 동안 기기 상태와 보고 빈도를 새로 알려 준다.
    private func refreshVerify() {
        let count = reader.reportCount
        let rate = (count - rateCount) * 2
        rateCount = count
        guard settings.verifyVisible else { return }
        settings.showVerify(VerifyInfo(panel: reader.status, rate: rate,
                                       aspect: engine.screen.height > 0 ? engine.screen.width / engine.screen.height : 16.0 / 9,
                                       screen: target.map { $0.display.name + " · " + (Displays.sizeText($0.display) ?? L("크기 모름")) } ?? "",
                                       logExists: FileManager.default.fileExists(atPath: Log.path)))
    }

    /// 문제를 알릴 때 붙여 넣을 글. 깃허브에 그대로 올릴 수 있게 영어로 적는다(인식된 동작만 화면 언어 그대로).
    private func diagnosticsText() -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        var lines = ["PanelPad \(version) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"]
        lines.append("Permissions: accessibility \(Permission.accessibility.granted ? "yes" : "no"), input monitoring \(Permission.input.granted ? "yes" : "no")")
        lines.append("Panel opened: \(reader.opened ? "yes" : String(format: "no (0x%08X)", UInt32(bitPattern: reader.openError)))")
        if reader.seen.isEmpty {
            lines.append("Touch screens: none found")
        } else {
            lines.append("Touch screens:")
            lines += reader.seen.map { "  " + $0 }
        }
        if let s = reader.status {
            lines.append("Max contacts: \(s.maxContacts.map(String.init) ?? "unknown")")
            lines.append("Multi-touch mode: \(s.multiTouch.map { $0 ? "on" : "off" } ?? "no setting")")
        }
        lines.append("Displays:")
        for d in Displays.current() {
            let used = d.id == target?.display.id ? " ← touch (\(target?.reason.rawValue ?? ""))" : ""
            let kind = d.builtIn ? ", built-in" : d.wireless ? ", wireless" : ""
            lines.append(String(format: "  %@: %d×%d pt, %@, %.2f pt/mm%@%@", d.name, Int(d.bounds.width), Int(d.bounds.height),
                                Displays.sizeText(d) ?? "size unknown", d.pointsPerMM, kind, used))
        }
        lines.append("Language: \(config.language) → \(Language.current.rawValue)")
        lines.append("State: \(reader.suspended ? "suspended" : "active"), reports received \(reader.reportCount)")
        lines.append("Recent gestures:")
        let events = Recent.events.suffix(20)
        lines += events.isEmpty ? ["  (none)"] : events.map { "  \(Recent.clock.string(from: $0.time)) \($0.text)" }
        return lines.joined(separator: "\n")
    }

    /// 기록 파일을 켜거나 끈다. 켤 때는 지금 상태를 먼저 적어 둔다.
    private func setLogging(_ on: Bool) {
        guard on != Log.enabled else { return }
        if on {
            Log.start()
            Log.write("──── 기록 시작 ────")
            reader.logStarted(rawLogCount: config.rawLogCount)
        } else {
            Log.write("──── 기록 끝 ────")
            Log.stop()
        }
    }

    @objc private func showVerify() { settings.show(config, tab: SettingsWindowController.verifyTab) }

    /// 앱을 다시 띄우지 않고 언어를 바꾼다: 메뉴 제목을 다시 붙이고, 열려 있는 창은 새 언어로 다시 만든다.
    private func applyLanguage() {
        Language.current = Language.resolve(config.language)
        for item in statusItem.menu?.items ?? [] {
            if let korean = item.identifier?.rawValue { item.title = L(korean) }
        }
        settings.rebuild(config)
        setup.rebuild()
        if let item = keyboardStatusItem {      // 키보드 닫기 단추의 설명도 새 언어로
            item.button?.toolTip = L("화면 키보드 닫기")
            item.button?.image?.accessibilityDescription = L("화면 키보드 닫기")
        }
        tick()
    }

    /// 잠시 끄기를 켰거나, 제외한 앱이 맨 앞에 있으면 제스처를 멈춘다.
    private func updateSuspension() {
        let front = NSWorkspace.shared.frontmostApplication
        let excluded = front?.bundleIdentifier.map { config.excludedApps.contains($0) } ?? false
        excludedFront = excluded ? (front?.localizedName ?? L("이 앱")) : nil
        let was = reader.suspended
        reader.setSuspended(paused || excluded)
        if was != reader.suspended {
            Log.write(reader.suspended ? "제스처를 멈춥니다" + (paused ? " (잠시 끄기)" : " (\(excludedFront ?? ""))") : "제스처를 다시 켭니다")
        }
        pauseItem.state = paused ? .on : .off
        if statusItem != nil { tick() }
    }

    @objc private func toggleKeyboard() { switchKeyboard(from: nil) }

    @objc private func closeKeyboard() { keyboard.hide() }

    /// 키보드가 떠 있는 동안 메뉴 막대에 키보드 모양 단추를 둔다. 누르면 바로 닫힌다.
    /// 뜻하지 않게 키보드를 띄웠고 안내 문구도 놓친 사람이 닫을 곳을 찾을 수 있게 하려는 것이다.
    private func updateKeyboardButton() {
        keyboardItem.title = keyboard.isVisible ? L("화면 키보드 닫기") : L("화면 키보드 열기")
        if keyboard.isVisible {
            guard keyboardStatusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let image = NSImage(systemSymbolName: "keyboard.chevron.compact.down", accessibilityDescription: L("화면 키보드 닫기")) {
                item.button?.image = image
            } else {
                item.button?.title = L("키보드 닫기")
            }
            item.button?.toolTip = L("화면 키보드 닫기")
            item.button?.target = self
            item.button?.action = #selector(closeKeyboard)
            keyboardStatusItem = item
        } else if let item = keyboardStatusItem {
            NSStatusBar.system.removeStatusItem(item)
            keyboardStatusItem = nil
        }
    }

    /// 키보드를 띄울 때는 닫는 방법을 잠깐 알려 준다. 메뉴에서 띄웠으면 키보드에 연결된 제스처를 찾아 그것을 알려 준다.
    private func switchKeyboard(from gesture: Gesture?) {
        let used = gesture ?? Gesture.allCases.first { config.action(for: $0) == "keyboard" }
        keyboard.toggle(hint: GestureAction.keyboardHint(for: used))
    }

    @objc private func togglePause() { paused.toggle(); updateSuspension() }

    @objc private func toggleExclude() {
        guard let id = menuFront?.bundleIdentifier else { return }
        if let i = config.excludedApps.firstIndex(of: id) { config.excludedApps.remove(at: i) } else { config.excludedApps.append(id) }
        saveConfig()
        updateSuspension()
    }

    /// 로그인 항목 등록은 이 메뉴를 사용자가 직접 눌렀을 때만 한다.
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            Log.write("로그인할 때 실행: \(SMAppService.mainApp.status == .enabled ? "켬" : "끔")")
        } catch {
            Log.write("로그인 항목을 바꾸지 못했습니다: \(error.localizedDescription)")
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    /// 메뉴를 열 때마다 맨 앞 앱 이름과 로그인 항목 상태를 새로 읽는다.
    func menuWillOpen(_ menu: NSMenu) {
        let front = NSWorkspace.shared.frontmostApplication
        let mine = front?.bundleIdentifier == Bundle.main.bundleIdentifier
        menuFront = mine ? nil : front
        if let app = menuFront, let id = app.bundleIdentifier {
            excludeItem.title = L("‘%@’에서는 끄기", app.localizedName ?? id)
            excludeItem.state = config.excludedApps.contains(id) ? .on : .off
            excludeItem.isHidden = false
        } else {
            excludeItem.isHidden = true
        }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        keyboardItem.title = keyboard.isVisible ? L("화면 키보드 닫기") : L("화면 키보드 열기")
    }

    // 터치 패널이 붙은 화면

    private var shownDisplay: String?
    private var target: (display: DisplayInfo, reason: Displays.Reason)?
    private let picker = DisplayPickerController()
    private var pickerAsked = false          // 화면을 정하지 못했을 때 고르기 화면을 한 번만 저절로 띄운다
    private var pickerFingers = false        // 고르는 동안 손가락이 닿아 있는가

    /// 터치 패널이 붙은 화면을 정하고(Displays.pick), 그 화면의 자리와 밀도를 엔진에 알린다.
    private func updateScreen() {
        guard let picked = Displays.pick(Displays.current(), saved: config.display) else { return }
        let changed = picked.display != target?.display || picked.reason != target?.reason
        target = picked
        let display = picked.display
        engine.screen = display.bounds
        engine.pointsPerMM = display.pointsPerMM
        output.screen = engine.screen
        output.pointsPerMM = engine.pointsPerMM
        keyboard.setScreen(engine.screen)
        overlay.displayID = display.id
        shownDisplay = config.display
        settings.displaysChanged()
        guard changed else { return }
        Log.write(String(format: "대상 화면: %@ %d×%d, %@, 1mm = %.2f포인트 (%@)", display.name, Int(display.bounds.width), Int(display.bounds.height),
                         Displays.sizeText(display) ?? "크기 모름", display.pointsPerMM, picked.reason.rawValue))
    }

    /// 터치해서 화면을 고르는 화면을 띄운다. 고르는 동안에는 터치를 제스처로 보지 않는다.
    private func startPicker() {
        guard !picker.isOpen else { return }
        engine.end(time: ProcessInfo.processInfo.systemUptime)
        overlay.update([])
        keyboard.cancelTouches()
        pickerFingers = false
        reader.capture = { [weak self] touches in
            guard let self else { return }
            self.pickerFingers = !touches.isEmpty
            if self.picker.isOpen { self.picker.touches(touches) } else if touches.isEmpty { self.reader.capture = nil }
        }
        picker.onFinish = { [weak self] display in
            guard let self else { return }
            // 손가락이 아직 닿아 있으면 떨어질 때까지 더 가로챈다. 바로 풀면 떼는 순간이 클릭으로 나간다.
            if !self.pickerFingers { self.reader.capture = nil }
            guard let display else { return }
            Log.write("터치해서 고른 화면: \(display.name)")
            var changed = self.config
            changed.display = display.name
            self.settingsChanged(changed)
        }
        picker.open(Displays.current(), status: pickerStatus())
    }

    /// 고르기 화면에 적을 상태: 터치를 받을 수 없을 때만 그 까닭을 적는다.
    private func pickerStatus() -> String {
        if !reader.opened || !reader.connected { return L("터치 패널을 찾지 못함") }
        if reader.suspended { return L("잠시 꺼 둠 · 한 손가락 터치만 됩니다") }
        return ""
    }

    private func applyConfig() {
        output.config = config
        setLogging(config.logging)
        if let shownDisplay, shownDisplay != config.display { updateScreen() }
        engine.settings.tapClick = config.tapClick
        engine.settings.swipeDistance = min(max(config.swipeDistanceMM, 5), 200)
        engine.settings.edges = Set(Gesture.allCases.compactMap { g in config.action(for: g) == "none" ? nil : g.edge })
        engine.settings.edgeWidth = max(config.edgeWidthMM, 1)
        engine.settings.edgeDistance = max(config.edgeDistanceMM, 4)
        engine.settings.longPressRightClick = config.longPressRightClick
        engine.settings.longPress = max(config.longPressSeconds, 0.2)
        engine.settings.twoFingerTap = config.twoFingerTapRightClick
        engine.settings.pinchZoom = config.pinchZoom
        engine.settings.tapMaxDuration = config.tapMaxSeconds
        engine.settings.multiTapDuration = min(max(config.multiTapSeconds, 0.15), 1.5)
        engine.settings.pinchTravel = max(config.pinchTravelMM, 2)
        engine.settings.zoomStart = max(config.zoomStartMM, 1)
        tapItem.state = config.tapClick ? .on : .off
        longPressItem.state = config.longPressRightClick ? .on : .off
        twoTapItem.state = config.twoFingerTapRightClick ? .on : .off
        zoomItem.state = config.pinchZoom ? .on : .off
        smoothZoomItem.state = config.smoothZoom ? .on : .off
        keyboard.sizeFraction = config.keyboardSize
        keyboard.opacity = min(max(config.keyboardOpacity, 0.3), 1)
        keyboard.languageShortcut = config.keyboardLanguageShortcut
        overlay.enabled = config.showTouches
        overlay.size = CGFloat(min(max(config.touchIndicatorSize, 16), 160))
        overlay.opacity = CGFloat(min(max(config.touchIndicatorOpacity, 0.1), 1))
        settings.sync(config)
        touchesItem.state = config.showTouches ? .on : .off
        invertItem.state = config.invertScroll ? .on : .off
        momentumItem.state = config.momentum ? .on : .off
    }

    private func reloadConfigIfChanged() {
        let date = Config.modified()
        guard date != configDate else { return }
        configDate = date
        let language = config.language
        config = Config.load()
        applyConfig()
        if config.language != language { applyLanguage() }
        Log.write("설정을 다시 읽었습니다")
    }

    private func saveConfig() {
        config.save()
        configDate = Config.modified()
        applyConfig()
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = MenuBarIcon.image()
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(statusLine)
        menu.addItem(.separator())
        for item in [keyboardItem, pauseItem, excludeItem] {
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for group in [[tapItem, longPressItem, twoTapItem], [zoomItem, smoothZoomItem], [invertItem, momentumItem], [touchesItem]] {
            if group.first !== tapItem { menu.addItem(.separator()) }
            for item in group {
                item.target = self
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())
        let prefs = AppController.item("설정…", #selector(showSettings), ",")
        prefs.target = self
        menu.addItem(prefs)
        loginItem.target = self
        menu.addItem(loginItem)
        let verify = AppController.item("터치 인식 검증…", #selector(showVerify), "")
        verify.target = self
        menu.addItem(verify)
        let conf = AppController.item("설정 파일 열기", #selector(openConfig), "")
        conf.target = self
        menu.addItem(conf)
        let perm = AppController.item("권한 안내 열기", #selector(showSetup), "")
        perm.target = self
        menu.addItem(perm)
        menu.addItem(.separator())
        menu.addItem(AppController.item("PanelPad 종료", #selector(NSApplication.terminate(_:)), "q"))
        statusItem.menu = menu
    }

    @objc private func toggleTap() { config.tapClick.toggle(); saveConfig() }
    @objc private func toggleLongPress() { config.longPressRightClick.toggle(); saveConfig() }
    @objc private func toggleTwoTap() { config.twoFingerTapRightClick.toggle(); saveConfig() }
    @objc private func toggleZoom() { config.pinchZoom.toggle(); saveConfig() }
    @objc private func toggleSmoothZoom() { config.smoothZoom.toggle(); saveConfig() }
    @objc private func toggleTouches() { config.showTouches.toggle(); saveConfig() }
    @objc private func showSettings() { settings.show(config) }

    /// 설정 창에서 값이 바뀌었다. 바로 적용하고, 파일 저장은 슬라이더를 끄는 동안 여러 번 하지 않게 조금 미룬다.
    private func settingsChanged(_ new: Config) {
        config = new
        applyConfig()
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.config.save()
            self.configDate = Config.modified()
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }
    @objc private func toggleInvert() { config.invertScroll.toggle(); saveConfig() }
    @objc private func toggleMomentum() { config.momentum.toggle(); saveConfig() }
    @objc private func openConfig() { NSWorkspace.shared.open(Config.url) }
}
