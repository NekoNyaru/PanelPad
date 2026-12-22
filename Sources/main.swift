import AppKit
import IOKit.hid

// PanelPad: 외장 USB 터치 화면에서 Mac 트랙패드 같은 제스처를 쓰게 해 주는 메뉴 막대 앱.
//   한 손가락               → 누르기·끌기, 길게 누르면 우클릭
//   두 손가락 이동          → 스크롤
//   두 손가락 벌리기·오므리기 → 확대·축소
//   두 손가락 톡 치기        → 우클릭
//   세·네 손가락 쓸기·톡·오므리기, 화면 가장자리 쓸기 → 설정에서 고른 동작(기본은 Mac 트랙패드와 같다)
//   손가락이 닿은 자리는 화면에 동그라미로 표시한다. 화면 키보드도 직접 그린다.
//
//   PanelPad --selftest   기기 없이 가상 입력으로 판정 로직만 시험한다.
//   PanelPad --displays   연결된 화면과 그 크기, 터치 화면으로 고른 화면을 적는다.

// 안내 창이 쓰는 확인용: 새로 뜬 프로세스에서 입력 모니터링 권한을 물어 종료 코드로 알려 준다.
if CommandLine.arguments.contains("--check-input") {
    exit(IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted ? 0 : 1)
}

// 확인용: 연결된 화면과, 그 가운데 터치 패널이 붙은 화면으로 무엇을 고르는지 적는다(설정 파일의 display 를 따른다).
if CommandLine.arguments.contains("--displays") {
    _ = NSApplication.shared
    let all = Displays.current()
    let picked = Displays.pick(all, saved: Config.load().display)
    for d in all {
        let kind = d.builtIn ? " built-in" : d.wireless ? " wireless" : ""
        let used = d.id == picked?.display.id ? "  ← touch (\(picked?.reason.rawValue ?? ""))" : ""
        print(String(format: "%@: %d×%d pt, %@, %.3f pt/mm%@%@", d.name, Int(d.bounds.width), Int(d.bounds.height),
                     Displays.sizeText(d) ?? "size unknown", d.pointsPerMM, kind, used))
    }
    exit(picked == nil ? 1 : 0)
}

// 확인용: 권한 안내 창의 글자가 바뀌어도(허용 전 → 허용 후) 아이콘·표시·이름·단추가 제자리에 있고 창 크기가 같은지 잰다.
// 창을 만들어 재므로 화면이 있는 곳에서만 돌릴 수 있어, 자체 시험과 따로 둔다. 어긋나면 종료 코드 1.
if CommandLine.arguments.contains("--check-layout") {
    _ = NSApplication.shared
    var stable = true
    for language in Language.allCases {
        Language.current = language
        let setup = SetupWindowController()
        let cases: [(String, String, Bool)] = [
            (L("아직 꺼져 있음"), L("권한이 켜지면 앱이 알아서 시작합니다."), false),
            (L("허용됨"), L("허용되었습니다. 적용하려고 앱을 다시 시작합니다…"), true),
            (L("허용됨"), L("준비되었습니다. 이제 터치 제스처를 쓸 수 있습니다."), true),
        ]
        // 입력 모니터링을 따로 켜야 할 때의 긴 안내. 이때는 줄이 하나 늘어 창이 커지는 것이 맞으므로 자리 비교에는 넣지 않고, 글자 잘림만 본다.
        let longFooter = (L("허용됨"), L("입력 모니터링도 따로 켜야 합니다. 같은 방법으로 추가해 주세요. 시스템이 앱을 다시 열지 물으면 어느 쪽을 골라도 됩니다."), true)
        let frames = cases.map { setup.layoutFrames(state: $0.0, footer: $0.1, granted: $0.2) }
        let same = frames.allSatisfy { $0 == frames[0] }
        if !same { stable = false }
        let f = frames[0]
        print("\(same ? "같음" : "다름")  \(language.rawValue)  " + f.sorted { $0.key < $1.key }
            .map { "\($0.key) x=\(Int($0.value.minX)) y=\(Int($0.value.minY)) \(Int($0.value.width))×\(Int($0.value.height))" }.joined(separator: " | "))
        if !same { for (c, fr) in zip(cases, frames) { print("      \(c.0): " + fr.sorted { $0.key < $1.key }.map { "\($0.key) x=\(Int($0.value.minX)) y=\(Int($0.value.minY))" }.joined(separator: " | ")) } }
        // 언어마다 글 길이가 달라 글자가 잘리는 곳이 없는지도 본다: 안내 창(상태별)과 설정 창의 모든 쪽.
        var clipped: [String] = []
        for c in cases + [longFooter] {
            _ = setup.layoutFrames(state: c.0, footer: c.1, granted: c.2)
            clipped += setup.clippedTexts().map { "안내 창: \($0)" }
        }
        clipped += SettingsWindowController().clippedTexts(config: Config()).map { "설정 창 \($0)" }
        let unique = Array(Set(clipped)).sorted()
        print("\(unique.isEmpty ? "같음" : "잘림")  \(language.rawValue)  글자 잘림 \(unique.count)곳")
        unique.forEach { print("      " + $0) }
        if !unique.isEmpty { stable = false }
    }
    exit(stable ? 0 : 1)
}

if CommandLine.arguments.contains("--selftest") {
    exit(runSelfTest() ? 0 : 1)
}

// 화면에 나오는 글의 언어를 정한다. 메뉴와 창을 만들기 전에 해야 한다.
//   설정 파일의 language 를 따르고, --lang ko|en|ja|zh 가 있으면 그것을 따른다(확인용 그림을 언어별로 뽑을 때 쓴다).
if let i = CommandLine.arguments.firstIndex(of: "--lang"), i + 1 < CommandLine.arguments.count {
    Language.current = Language.resolve(CommandLine.arguments[i + 1])
} else if !CommandLine.arguments.contains("--snapshot") {
    Language.current = Language.resolve(Config.load().language)
}

/// 확인용 그림에 쓸 가상의 검증 화면: 손가락 셋이 닿아 있고 동작 몇 개가 인식된 모습.
func verifySnapshot(to path: String) -> Bool {
    Recent.clear()
    Recent.add(L("누르기") + " (812, 446)")
    Recent.add(L("두 손가락 스크롤") + " (960, 610)")
    Recent.add(L("확대·축소") + " (1024, 520)")
    Recent.add("\(Gesture.swipe3up.title) → \(GestureAction.title(for: Gesture.swipe3up.defaultAction))")
    let panel = PanelStatus(label: "WingCoolTouch (27c0:0858)", slots: 2, maxContacts: 10, multiTouch: true)
    let touches = [Touch(id: 0, x: 0.36, y: 0.52), Touch(id: 1, x: 0.5, y: 0.4), Touch(id: 2, x: 0.64, y: 0.5)]
    return SettingsWindowController().snapshot(to: path, config: Config(), tab: SettingsWindowController.verifyTab,
                                               verify: VerifyInfo(panel: panel, rate: 84, screen: "TYPE-C · 409 × 230 mm", logExists: false), touches: touches)
}

// 확인용: 안내 창과 메뉴 막대 아이콘을 화면에 띄우지 않고 그림 파일로 저장한다.
if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
    _ = NSApplication.shared
    let dir = CommandLine.arguments[i + 1]
    let sampleConfig = Config()   // 기본 동작 그대로
    let ok = SetupWindowController().snapshot(to: dir + "/setup.png") && MenuBarIcon.snapshot(to: dir + "/menubar.png")
        && SetupWindowController().snapshot(to: dir + "/setup-granted.png", granted: true)
        && TouchOverlay.snapshot(to: dir + "/overlay.png")
        && KeyboardController.snapshot(to: dir + "/keyboard.png", shifted: false, script: .latin, label: "ABC")
        && KeyboardController.snapshot(to: dir + "/keyboard-hangul.png", shifted: false, script: .hangul, label: "한글")
        && KeyboardController.snapshot(to: dir + "/keyboard-hangul-shift.png", shifted: true, script: .hangul, label: "한글")
        && KeyboardController.snapshot(to: dir + "/keyboard-kana.png", shifted: false, script: .kana, label: "かな")
        && KeyboardController.snapshot(to: dir + "/keyboard-zhuyin.png", shifted: false, script: .zhuyin, label: "注")
        && KeyboardController.snapshot(to: dir + "/keyboard-cangjie.png", shifted: false, script: .cangjie, label: "倉")
        && HintView.snapshot(to: dir + "/keyboard-hint.png", text: GestureAction.keyboardHint(for: .tap4))
        && KeyboardController.snapshot(to: dir + "/keyboard-with-hint.png", shifted: false, script: .latin, label: "ABC",
                                       hint: GestureAction.keyboardHint(for: .tap4))
        && KeyboardController.snapshot(to: dir + "/keyboard-with-hint-small.png", shifted: false, script: .latin, label: "ABC",
                                       hint: GestureAction.keyboardHint(for: .edgeBottom), fraction: 0.4)
        && SettingsWindowController().snapshot(to: dir + "/settings.png", config: Config(), tab: 0)
        && SettingsWindowController().snapshot(to: dir + "/settings-gestures.png", config: sampleConfig, tab: 1)
        && verifySnapshot(to: dir + "/settings-verify.png")
        && SettingsWindowController().snapshot(to: dir + "/settings-about.png", config: Config(), tab: 3)
        && DisplayPickerController.snapshot(to: dir + "/display-picker.png")
        && DisplayPickerController.snapshot(to: dir + "/display-picker-chosen.png", chosen: true)
        && SettingsWindowController().snapshot(to: dir + "/settings-keyboard.png", config: Config(), tab: 0, keyboardPreview: true)
        && [0.25, 0.5, 0.75].allSatisfy { SettingsWindowController().snapshot(to: dir + "/settings-transition-\(Int($0 * 100)).png", config: Config(), tab: 0, transition: $0) }
    exit(ok ? 0 : 1)
}

// 터미널이나 시스템이 종료 신호를 보내도 메뉴에서 종료한 것처럼 패널을 원래 방식으로 돌려놓고 끝낸다.
var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT] {
    signal(sig, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler { NSApplication.shared.terminate(nil) }
    source.resume()
    signalSources.append(source)
}

// 이미 실행 중이면 새로 뜨지 않는다. 둘이 함께 돌면 스크롤과 클릭이 두 번씩 나간다.
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0.processIdentifier != getpid() }) {
    exit(0)
}

let controller = AppController()
let application = NSApplication.shared
application.delegate = controller
application.setActivationPolicy(.accessory)
application.run()
