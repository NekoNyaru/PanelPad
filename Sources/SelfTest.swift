import Foundation
import CoreGraphics

// 기기 없이 가상 보고를 넣어 보고 해석과 제스처 판정을 시험한다. 화면에는 아무것도 보내지 않는다.

private final class Recorder: GestureOutput {
    var events: [String] = []
    var scrollX = 0.0, scrollY = 0.0
    func scrollBegan(at point: CGPoint) { events.append("began") }
    func scroll(dx: Double, dy: Double) { scrollX += dx; scrollY += dy }
    func scrollEnded(velocityX: Double, velocityY: Double) {
        events.append(hypot(velocityX, velocityY) > 250 ? "ended+coast" : "ended")
    }
    func swipe(fingers: Int, direction: SwipeDirection) { events.append("swipe\(fingers)\(direction.rawValue)") }
    func multiTap(fingers: Int) { events.append("tap\(fingers)") }
    func pinch(fingers: Int, spread: Bool) { events.append(spread ? "pinchOut\(fingers)" : "pinchIn\(fingers)") }
    func edgeSwipe(_ edge: ScreenEdge) { events.append("edge\(edge.rawValue)") }
    func tap(at point: CGPoint) { events.append("tap") }
    var dragPath: [CGPoint] = []
    func dragBegan(at point: CGPoint) { events.append("dragBegan"); dragPath = [point] }
    func dragMoved(to point: CGPoint) { dragPath.append(point) }
    func dragEnded(at point: CGPoint) { events.append("dragEnded"); dragPath.append(point) }
    var rightPoint = CGPoint.zero
    var zoomTotal = 0.0, zoomScale = 1.0
    func rightClick(at point: CGPoint) { events.append("right"); rightPoint = point }
    func zoomBegan(at point: CGPoint) { events.append("zoomBegan") }
    func zoom(distance: Double, magnification: Double) { zoomTotal += distance; zoomScale *= 1 + magnification }
    func zoomEnded() { events.append("zoomEnded") }
    func note(_ text: String) {}
}

/// 손가락 한 자리(5바이트). px, py 는 1920×1080 화면의 픽셀.
private func slot(_ id: Int, _ px: Double, _ py: Double, down: Bool = true) -> [UInt8] {
    let x = Int((px / 1920 * PanelFormat.xMax).rounded()), y = Int((py / 1080 * PanelFormat.yMax).rounded())
    return [UInt8(id << 4 | (down ? 1 : 0)), UInt8(x & 0xFF), UInt8(x >> 8), UInt8(y & 0xFF), UInt8(y >> 8)]
}

private let emptySlot: [UInt8] = [0, 0, 0, 0, 0]

/// 한 프레임을 패널이 보내는 대로 보고 여러 개로 나눈다(자리 2개씩, 첫 보고에만 손가락 수).
private func reports(_ slots: [[UInt8]], scan: Int, withID: Bool = true, countInEvery: Bool = false) -> [[UInt8]] {
    var out: [[UInt8]] = []
    var i = 0
    repeat {
        var r: [UInt8] = withID ? [PanelFormat.reportID] : []
        r += i < slots.count ? slots[i] : emptySlot
        r += i + 1 < slots.count ? slots[i + 1] : emptySlot
        r += [UInt8(scan & 0xFF), UInt8(scan >> 8)]
        r.append(i == 0 || countInEvery ? UInt8(slots.count) : 0)
        out.append(r)
        i += 2
    } while i < slots.count
    return out
}

private struct Rig {
    let assembler = FrameAssembler()
    let engine = GestureEngine()
    let rec = Recorder()
    var time = 100.0
    var scan = 0

    init(tapClick: Bool = true) {
        engine.output = rec
        engine.settings.tapClick = tapClick
    }

    /// 한 프레임(10ms)을 넣는다. 각 항목은 (번호, x픽셀, y픽셀).
    mutating func frame(_ fingers: [(Int, Double, Double)], dt: Double = 0.01) {
        time += dt
        scan += 100
        let slots = fingers.map { slot($0.0, $0.1, $0.2) }
        if slots.isEmpty {
            send([[PanelFormat.reportID] + emptySlot + emptySlot + [UInt8(scan & 0xFF), UInt8(scan >> 8), 0]])
        } else {
            send(reports(slots, scan: scan))
        }
    }

    mutating func send(_ list: [[UInt8]]) {
        for r in list {
            if let touches = assembler.feed(r) { engine.frame(touches, time: time) }
        }
    }
}

// 실제 패널(WingCoolTouch 27c0:0858)에서 받은 손가락 움직임. 프레임 간격은 약 0.024초.
// 여러 손가락이 함께 움직이면 이 패널은 손가락을 잠깐씩 놓치고 번호를 바꿔 준다. 그 모습 그대로 둔다.
private enum Recorded {
    typealias Frame = [(Int, Double, Double)]
    /// 네 손가락 오므리기 (0.47초)
    static let pinch4: [Frame] = [
        [(0, 1368, 382)],
        [(3, 1358, 714), (2, 1575, 273), (1, 1736, 318), (0, 1368, 382)],
        [(3, 1358, 714), (2, 1575, 273), (1, 1736, 318), (0, 1368, 382)],
        [(3, 1359, 713), (2, 1575, 273), (1, 1736, 318), (0, 1368, 382)],
        [(3, 1363, 704), (2, 1575, 273), (1, 1736, 318), (0, 1368, 382)],
        [(3, 1372, 691), (2, 1575, 273), (1, 1736, 318), (0, 1368, 382)],
        [(3, 1383, 676), (2, 1575, 273), (1, 1733, 320), (0, 1368, 382)],
        [(3, 1392, 663), (2, 1575, 273), (1, 1724, 338), (0, 1368, 382)],
        [(3, 1405, 651), (2, 1575, 273), (1, 1714, 358), (0, 1368, 382)],
        [(3, 1420, 639), (2, 1575, 273), (1, 1707, 376), (0, 1368, 382)],
        [(3, 1434, 630), (2, 1575, 273), (0, 1368, 382)],
        [(2, 1574, 275), (0, 1369, 384)],
        [(2, 1570, 281), (0, 1374, 390)],
        [(2, 1561, 296), (1, 1683, 417), (0, 1388, 407)],
        [(1, 1683, 417), (0, 1398, 419)],
        [(1, 1683, 417), (0, 1405, 427)],
        [(1, 1683, 417), (0, 1411, 431)],
        [(2, 1532, 343), (1, 1683, 417), (0, 1416, 434)],
        [(2, 1532, 343), (1, 1683, 417), (0, 1422, 438)],
        [(2, 1532, 343), (0, 1424, 440)],
        [(2, 1532, 343), (0, 1426, 441)],
    ]
    /// 네 손가락 오므리기, 손가락을 더 자주 놓친 경우 (0.35초)
    static let pinch4Flicker: [Frame] = [
        [(3, 1368, 712), (2, 1376, 377), (1, 1582, 262), (0, 1738, 303)],
        [(3, 1368, 712), (2, 1376, 377), (1, 1582, 262), (0, 1738, 303)],
        [(3, 1368, 712), (2, 1376, 377), (1, 1582, 262), (0, 1738, 303)],
        [(3, 1370, 711), (2, 1376, 377), (1, 1582, 262)],
        [(3, 1373, 702), (2, 1376, 377), (1, 1582, 262)],
        [(3, 1378, 691), (1, 1582, 262)],
        [(3, 1384, 679), (0, 1713, 357)],
        [(3, 1393, 669), (0, 1713, 357)],
        [(3, 1405, 659), (1, 1391, 418), (0, 1712, 357)],
        [(1, 1391, 418)],
        [(1, 1391, 418)],
        [(1, 1392, 420)],
        [(1, 1396, 426), (0, 1533, 347)],
        [(1, 1401, 432), (0, 1533, 347)],
        [(2, 1674, 416), (1, 1406, 437)],
        [(2, 1674, 416), (1, 1410, 441)],
    ]
    /// 다섯 손가락 오므리기 (0.55초)
    static let pinch5: [Frame] = [
        [(0, 1373, 386)],
        [(4, 1394, 682), (3, 1565, 280), (2, 1707, 319), (1, 1823, 454), (0, 1373, 386)],
        [(4, 1394, 682), (3, 1565, 280), (2, 1707, 319), (1, 1823, 454), (0, 1373, 386)],
        [(4, 1397, 682), (3, 1565, 280), (2, 1707, 319), (1, 1823, 454), (0, 1373, 386)],
        [(4, 1403, 673), (3, 1565, 280), (2, 1707, 319), (1, 1823, 454), (0, 1373, 386)],
        [(4, 1413, 664), (3, 1565, 280), (2, 1707, 319), (1, 1823, 454), (0, 1373, 386)],
        [(4, 1422, 657), (3, 1565, 280), (2, 1707, 319), (1, 1823, 454), (0, 1373, 386)],
        [(4, 1430, 655), (3, 1565, 280), (2, 1707, 319), (1, 1823, 454), (0, 1373, 386)],
        [(4, 1439, 654), (3, 1563, 281), (2, 1707, 319), (1, 1819, 454), (0, 1373, 386)],
        [(4, 1447, 651), (3, 1562, 286), (2, 1707, 320), (0, 1375, 387)],
        [(4, 1458, 647), (3, 1558, 299), (2, 1706, 325), (0, 1378, 391)],
        [(4, 1468, 643), (0, 1386, 405)],
        [(4, 1477, 640), (0, 1391, 419)],
        [(4, 1482, 639), (1, 1748, 474), (0, 1395, 429)],
        [(4, 1486, 638), (3, 1535, 352), (2, 1675, 391), (1, 1748, 474), (0, 1398, 435)],
        [(4, 1489, 637), (3, 1535, 352), (2, 1675, 391), (1, 1748, 474), (0, 1400, 439)],
        [(4, 1490, 635), (3, 1535, 352), (2, 1675, 391), (1, 1743, 476), (0, 1402, 444)],
        [(4, 1489, 636), (2, 1674, 395), (1, 1730, 478), (0, 1405, 448)],
        [(2, 1669, 402), (1, 1716, 479), (0, 1407, 452)],
        [(2, 1664, 409), (1, 1706, 480), (0, 1408, 454)],
        [(2, 1655, 414), (0, 1410, 456)],
        [(2, 1647, 418), (0, 1412, 457)],
        [(2, 1638, 423)],
        [(2, 1635, 425)],
    ]
    /// 네 손가락 톡 (0.14초)
    static let tap4: [Frame] = [
        [(3, 1370, 401), (2, 1518, 296), (1, 1652, 319), (0, 1757, 438)],
        [(3, 1370, 401), (2, 1518, 296), (1, 1652, 319), (0, 1757, 438)],
        [(3, 1370, 401), (2, 1518, 296), (1, 1652, 319), (0, 1757, 438)],
        [(2, 1518, 296), (1, 1652, 319), (0, 1757, 438)],
        [(2, 1518, 296), (1, 1652, 319), (0, 1757, 438)],
        [(1, 1652, 319), (0, 1757, 438)],
        [(0, 1757, 438)],
    ]
}

func runSelfTest() -> Bool {
    Language.current = .ko      // 문구를 비교하는 시험은 한국어 기준으로 쓴다
    var failed = 0, passed = 0
    func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        if ok { passed += 1; print("  통과  \(name)") } else { failed += 1; print("  실패  \(name)  \(detail())") }
    }

    // 1. 보고 해석
    do {
        let a = FrameAssembler()
        let two = a.feed(reports([slot(0, 480, 270), slot(1, 1440, 810)], scan: 1)[0])
        check("두 손가락 보고 하나를 읽는다", two?.count == 2 && two?[0].id == 0 && two?[1].id == 1, "\(String(describing: two))")
        check("좌표를 0~1로 바꾼다", abs((two?[0].x ?? 0) - 0.25) < 0.001 && abs((two?[1].y ?? 0) - 0.75) < 0.001)

        let three = reports([slot(0, 100, 100), slot(1, 200, 100), slot(2, 300, 100)], scan: 2)
        check("세 손가락은 보고 2개로 나뉜다", three.count == 2 && three[1].last == 0)
        check("첫 보고만으로는 프레임이 완성되지 않는다", a.feed(three[0]) == nil)
        check("둘째 보고에서 세 손가락이 된다", a.feed(three[1])?.map(\.id) == [0, 1, 2])

        let four = reports([slot(3, 1, 1), slot(5, 2, 2), slot(7, 3, 3), slot(9, 4, 4)], scan: 3)
        _ = a.feed(four[0])
        check("네 손가락을 번호대로 읽는다", a.feed(four[1])?.map(\.id) == [3, 5, 7, 9])

        let lifted = reports([slot(0, 100, 100), slot(1, 200, 100, down: false)], scan: 4)
        check("뗀 손가락은 목록에서 빠진다", a.feed(lifted[0])?.map(\.id) == [0])

        let noID = reports([slot(4, 960, 540)], scan: 5, withID: false)
        check("보고 번호가 없는 13바이트도 읽는다", a.feed(noID[0])?.first?.id == 4)

        let every = reports([slot(0, 1, 1), slot(1, 2, 2), slot(2, 3, 3)], scan: 6, countInEvery: true)
        _ = a.feed(every[0])
        check("모든 보고에 손가락 수가 있어도 한 프레임으로 묶는다", a.feed(every[1])?.count == 3)

        let idle: [UInt8] = [PanelFormat.reportID] + emptySlot + emptySlot + [7, 0, 0]
        check("손가락이 없다는 보고는 빈 목록이 된다", a.feed(idle) == [])
        check("길이가 다른 보고는 무시한다", a.feed([0x0D, 1, 2, 3]) == nil)
    }

    // 1-2. 기기의 설명서를 읽어 보고의 모양을 알아낸다
    do {
        func bytes(_ hex: String) -> [UInt8] {
            var out: [UInt8] = []
            var i = hex.startIndex
            while i < hex.endIndex {
                let j = hex.index(i, offsetBy: 2)
                out.append(UInt8(hex[i..<j], radix: 16) ?? 0)
                i = j
            }
            return out
        }
        // WingCoolTouch 27c0:0858 의 터치 인터페이스가 실제로 알려 주는 설명서
        let real = bytes("050d0904a101850d050d0922a1020942150025017501950181029503810109517504250f95018102050126ff3f7510550e6511093035004679088102267f25468a0309318102050dc00922a1020942150025017501950181029503810109517504250f95018102050126ff3f7510550e6511093035004679088102267f25468a0309318102050dc027ffff0000751095010956810209541500257f950175088102850a09559501250ab102c005010902a10185080901a1000509190129031500250175019508810205010930093109381581257f750895038106c0c0050d090ea10185210922a100095209531500250a75089502b102c0c0")
        let parsed = TouchLayout.parse(real)
        check("실제 패널의 설명서를 읽으면 손으로 적어 둔 모양과 같다", parsed == TouchLayout.wingCool, "\(String(describing: parsed))")
        check("입력 방식 설정 보고를 만든다", parsed?.inputModeReport(2) == [0x21, 0x02, 0x00] && parsed?.inputModeReport(0) == [0x21, 0x00, 0x00],
              "\(String(describing: parsed?.inputModeReport(2)))")

        // 실제 패널이 보낸 네 손가락 프레임(기록에서 가져온 보고 두 개)
        if let parsed {
            let a = FrameAssembler(layout: parsed)
            let first = a.feed(bytes("0d31f02edc13213c2be618010104"))
            let frame = a.feed(bytes("0d1169346714 01ba3711190101 00".replacingOccurrences(of: " ", with: "")))
            check("읽은 모양으로 실제 네 손가락 보고를 해석한다", first == nil && frame?.map(\.id) == [3, 2, 1, 0]
                  && abs((frame?[0].x ?? 0) - Double(0x2EF0) / 16383) < 0.0001, "\(String(describing: frame))")
        }

        // 같은 패널의 마우스·제조사 전용 인터페이스는 터치 화면이 아니다
        let mouse = bytes("05010902a10185070901a100050919012903150025017501950381027501950581030501093075109501550e6511350046790826ff3f81020931468a03267f25810209381581257f750895018106c0c0")
        let vendor = bytes("0600ff09ffa101850209ff15002600ff7508953f8106850309ff15002600ff7508953f9106c0")
        check("터치 화면이 아닌 설명서는 받지 않는다", TouchLayout.parse(mouse) == nil && TouchLayout.parse(vendor) == nil && TouchLayout.parse([]) == nil)

        // 다른 모양의 기기: 보고 번호 1, 한 보고에 손가락 다섯 자리, 번호 칸 8비트, 스캔 시각 없음, 입력 방식 설정 없음
        var other: [UInt8] = [0x05, 0x0D, 0x09, 0x04, 0xA1, 0x01, 0x85, 0x01]
        for _ in 0..<5 {
            other += [0x09, 0x22, 0xA1, 0x02,
                      0x09, 0x42, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x01, 0x81, 0x02,      // 닿음 1비트
                      0x95, 0x07, 0x81, 0x03,                                                      // 빈 7비트
                      0x09, 0x51, 0x75, 0x08, 0x25, 0x7F, 0x95, 0x01, 0x81, 0x02,                  // 번호 8비트
                      0x05, 0x01, 0x09, 0x30, 0x26, 0xFF, 0x0F, 0x75, 0x10, 0x81, 0x02,            // X 0...4095
                      0x09, 0x31, 0x26, 0xFF, 0x07, 0x81, 0x02,                                    // Y 0...2047
                      0x05, 0x0D, 0xC0]
        }
        other += [0x09, 0x54, 0x25, 0x7F, 0x75, 0x08, 0x95, 0x01, 0x81, 0x02, 0xC0]              // 손가락 수
        let wide = TouchLayout.parse(other)
        check("다른 모양의 터치 화면도 읽는다(다섯 자리, 설정 보고 없음)",
              wide?.reportID == 1 && wide?.slots.count == 5 && wide?.bodyLength == 31 && wide?.scanTime == nil && wide?.inputMode == nil
              && wide?.slots[1].x == TouchLayout.Field(bit: 48 + 16, size: 16, max: 4095) && wide?.contactCount?.bit == 240,
              "\(String(describing: wide))")
        if let wide {
            var report: [UInt8] = [0x01]
            for (i, on) in [true, true, true, false, false].enumerated() {
                report += [on ? 1 : 0, UInt8(i + 7), 0x00, 0x08, 0x00, 0x04]      // 번호 7,8,9 / x 2048 / y 1024
            }
            report += [3]
            let got = FrameAssembler(layout: wide).feed(report)
            check("다섯 자리 보고에서 닿은 세 손가락을 읽는다", got?.map(\.id) == [7, 8, 9] && abs((got?[0].x ?? 0) - 2048.0 / 4095) < 0.0001
                  && abs((got?[0].y ?? 0) - 1024.0 / 2047) < 0.0001, "\(String(describing: got))")
        }
    }

    // 2. 두 손가락 스크롤
    do {
        var r = Rig()
        for i in 0...20 { r.frame([(0, 800, 400 + Double(i) * 10), (1, 1000, 400 + Double(i) * 10)]) }
        r.frame([])
        check("두 손가락 이동은 스크롤이 된다", r.rec.events.first == "began", "\(r.rec.events)")
        check("스크롤 양이 이동 거리와 같다(시작 문턱 제외)", abs(r.rec.scrollY - 190) < 3 && abs(r.rec.scrollX) < 1, "\(r.rec.scrollY)")
        check("움직이다 떼면 관성이 붙는다", r.rec.events.last == "ended+coast", "\(r.rec.events)")
        check("스와이프로 오인하지 않는다", !r.rec.events.contains { $0.hasPrefix("swipe") })
    }
    do {
        var r = Rig()
        for i in 0...20 { r.frame([(0, 800, 400 + Double(i) * 10), (1, 1000, 400 + Double(i) * 10)]) }
        for _ in 0..<15 { r.frame([(0, 800, 600), (1, 1000, 600)]) }
        r.frame([])
        check("멈췄다 떼면 관성이 없다", r.rec.events.last == "ended", "\(r.rec.events)")
    }
    do {
        var r = Rig()
        for _ in 0..<60 { r.frame([(0, 800, 400), (1, 1000, 400)]) }
        r.frame([])
        check("두 손가락을 오래 대기만 하면 아무 일도 없다", r.rec.events.isEmpty, "\(r.rec.events)")
    }

    // 3. 세 손가락 스와이프
    do {
        var r = Rig()
        for i in 0...25 {
            let x = 1200 - Double(i) * 12
            r.frame([(0, x, 400), (1, x + 150, 380), (2, x + 300, 400)])
        }
        r.frame([])
        check("세 손가락 왼쪽 스와이프", r.rec.events == ["swipe3left"], "\(r.rec.events)")
    }
    do {
        var r = Rig()
        for i in 0...25 {
            let x = 600 + Double(i) * 12
            r.frame([(0, x, 400), (1, x + 150, 380), (2, x + 300, 400)])
        }
        // 손가락을 하나씩 떼는 동안에도 계속 움직인다
        for i in 0...10 { r.frame([(0, 900 + Double(i) * 12, 400), (1, 1050 + Double(i) * 12, 380)]) }
        for i in 0...10 { r.frame([(0, 1020 + Double(i) * 12, 400)]) }
        r.frame([])
        check("세 손가락 오른쪽 스와이프는 한 번만, 떼는 도중 스크롤 없음", r.rec.events == ["swipe3right"], "\(r.rec.events)")
    }
    do {
        var r = Rig()
        for i in 0...25 {
            let y = 800 - Double(i) * 12
            r.frame([(0, 700, y), (1, 850, y - 20), (2, 1000, y)])
        }
        r.frame([])
        check("세 손가락 위 스와이프", r.rec.events == ["swipe3up"], "\(r.rec.events)")
    }
    do {
        var r = Rig()
        for i in 0...40 { r.frame([(0, 700 + Double(i), 400), (1, 850 + Double(i), 380), (2, 1000 + Double(i), 400)]) }
        r.frame([])
        check("조금만 움직인 세 손가락은 무시", r.rec.events.isEmpty, "\(r.rec.events)")
    }

    // 4. 네 손가락 스와이프
    do {
        var r = Rig()
        // 세 손가락이 먼저 닿고 20ms 뒤 넷째가 닿는다
        r.frame([(0, 600, 800), (1, 750, 780), (2, 900, 780)])
        r.frame([(0, 600, 798), (1, 750, 778), (2, 900, 778)])
        for i in 0...25 {
            let y = 796 - Double(i) * 12
            r.frame([(0, 600, y), (1, 750, y - 20), (2, 900, y - 20), (3, 1050, y)])
        }
        r.frame([])
        check("네 손가락 위 스와이프(손가락이 시차를 두고 닿아도)", r.rec.events == ["swipe4up"], "\(r.rec.events)")
    }
    do {
        var r = Rig()
        for i in 0...25 {
            let x = 500 + Double(i) * 12
            r.frame([(0, x, 400), (1, x + 150, 380), (2, x + 300, 380), (3, x + 450, 400)])
        }
        r.frame([])
        check("네 손가락 오른쪽 스와이프", r.rec.events == ["swipe4right"], "\(r.rec.events)")
    }

    // 5. 스크롤하다 셋째 손가락이 닿으면 스크롤을 멈춘다
    do {
        var r = Rig()
        for i in 0...10 { r.frame([(0, 800, 400 + Double(i) * 10), (1, 1000, 400 + Double(i) * 10)]) }
        for i in 0...25 {
            let x = 800 - Double(i) * 12
            r.frame([(0, x, 500), (1, x + 200, 500), (2, x + 400, 500)])
        }
        r.frame([])
        check("스크롤 중 세 손가락이 되면 스크롤 종료 후 스와이프", r.rec.events == ["began", "ended", "swipe3left"], "\(r.rec.events)")
    }

    // 6. 한 손가락 누르기·끌기
    do {
        var on = Rig()
        for _ in 0..<8 { on.frame([(0, 500, 500)]) }
        on.frame([])
        check("짧게 누르면 클릭", on.rec.events == ["tap"], "\(on.rec.events)")

        var long = Rig()
        for _ in 0..<50 { long.frame([(0, 500, 500)]) }
        check("0.5초까지는 아무것도 보내지 않는다", long.rec.events.isEmpty, "\(long.rec.events)")
        for _ in 0..<20 { long.frame([(0, 500, 500)]) }
        check("길게 누르면 손을 떼기 전에 우클릭", long.rec.events == ["right"] && abs(long.rec.rightPoint.x - 500) < 1, "\(long.rec.events)")
        for i in 0..<20 { long.frame([(0, 500 + Double(i) * 10, 500)]) }
        long.frame([])
        check("우클릭 뒤에는 움직이거나 떼어도 클릭·끌기가 없다", long.rec.events == ["right"], "\(long.rec.events)")

        var held = Rig()
        held.engine.settings.longPressRightClick = false
        for _ in 0..<120 { held.frame([(0, 500, 500)]) }
        held.frame([])
        check("길게 누르기를 끄면 길게 눌렀다 떼도 클릭", held.rec.events == ["tap"], "\(held.rec.events)")

        var slow = Rig()
        for i in 0...10 { slow.frame([(0, 500 + Double(i) * 10, 500)]) }
        for _ in 0..<100 { slow.frame([(0, 600, 500)]) }
        slow.frame([])
        check("끌다가 멈춰 있어도 우클릭이 섞이지 않는다", slow.rec.events == ["dragBegan", "dragEnded"], "\(slow.rec.events)")

        var jitter = Rig()
        for i in 0..<20 { jitter.frame([(0, 500 + Double(i % 3) * 3, 500 + Double(i % 2) * 4)]) }
        jitter.frame([])
        check("손끝이 조금 흔들려도 클릭", jitter.rec.events == ["tap"], "\(jitter.rec.events)")

        var off = Rig(tapClick: false)
        for _ in 0..<8 { off.frame([(0, 500, 500)]) }
        for i in 0..<8 { off.frame([(0, 500 + Double(i) * 10, 500)]) }
        off.frame([])
        check("기능을 끄면 한 손가락은 건드리지 않는다", off.rec.events.isEmpty, "\(off.rec.events)")

        var drag = Rig()
        for i in 0...10 { drag.frame([(0, 500 + Double(i) * 10, 500)]) }
        drag.frame([])
        let first = drag.rec.dragPath.first ?? .zero, last = drag.rec.dragPath.last ?? .zero
        check("움직이면 끌기: 처음 닿은 곳에서 눌러 뗀 곳에서 놓는다",
              drag.rec.events == ["dragBegan", "dragEnded"] && abs(first.x - 500) < 1 && abs(last.x - 600) < 1,
              "\(drag.rec.events) \(first) \(last)")
    }
    do {
        // 둘째 손가락이 40ms 늦게 닿는 두 손가락 스크롤: 클릭이 섞이면 안 된다
        var r = Rig()
        for _ in 0..<4 { r.frame([(0, 800, 400)]) }
        for i in 0...20 { r.frame([(0, 800, 400 + Double(i) * 10), (1, 1000, 400 + Double(i) * 10)]) }
        r.frame([])
        check("둘째 손가락이 늦게 닿아도 클릭 없이 스크롤만", r.rec.events == ["began", "ended+coast"], "\(r.rec.events)")
    }
    do {
        // 끌다가 둘째 손가락이 닿으면 끌기를 놓는다
        var r = Rig()
        for i in 0...10 { r.frame([(0, 500 + Double(i) * 10, 500)]) }
        for _ in 0..<5 { r.frame([(0, 600, 500), (1, 800, 500)]) }
        r.frame([])
        check("끌다가 둘째 손가락이 닿으면 끌기를 끝낸다", r.rec.events == ["dragBegan", "dragEnded"], "\(r.rec.events)")
    }
    do {
        // 세 손가락 스와이프 뒤 한 손가락만 남았다 떼어도 클릭이 나지 않는다
        var r = Rig()
        for i in 0...25 {
            let x = 1200 - Double(i) * 12
            r.frame([(0, x, 400), (1, x + 150, 380), (2, x + 300, 400)])
        }
        for _ in 0..<5 { r.frame([(0, 900, 400)]) }
        r.frame([])
        check("여러 손가락 제스처 뒤에는 클릭이 없다", r.rec.events == ["swipe3left"], "\(r.rec.events)")
    }

    // 7. 두 손가락 톡 치기 → 우클릭
    do {
        var r = Rig()
        for _ in 0..<8 { r.frame([(0, 800, 400), (1, 1000, 420)]) }
        r.frame([])
        check("두 손가락 톡은 가운데에서 우클릭",
              r.rec.events == ["right"] && abs(r.rec.rightPoint.x - 900) < 1 && abs(r.rec.rightPoint.y - 410) < 1, "\(r.rec.events) \(r.rec.rightPoint)")

        var stagger = Rig()
        for _ in 0..<3 { stagger.frame([(0, 800, 400)]) }
        for _ in 0..<8 { stagger.frame([(0, 801, 401), (1, 1000, 420)]) }
        for _ in 0..<3 { stagger.frame([(1, 1001, 421)]) }
        stagger.frame([])
        check("손가락이 시차를 두고 닿고 떨어져도 우클릭 한 번", stagger.rec.events == ["right"], "\(stagger.rec.events)")

        var off = Rig()
        off.engine.settings.twoFingerTap = false
        for _ in 0..<8 { off.frame([(0, 800, 400), (1, 1000, 420)]) }
        off.frame([])
        check("기능을 끄면 두 손가락 톡은 무시", off.rec.events.isEmpty, "\(off.rec.events)")

        var quick = Rig()
        for i in 0...12 { quick.frame([(0, 800, 400 + Double(i) * 10), (1, 1000, 400 + Double(i) * 10)]) }
        quick.frame([])
        check("빠르게 튕긴 스크롤은 우클릭이 아니다", !quick.rec.events.contains("right") && quick.rec.events.first == "began", "\(quick.rec.events)")
    }

    // 8. 두 손가락 확대·축소
    do {
        var r = Rig()
        for i in 0...30 { r.frame([(0, 800 - Double(i) * 5, 500), (1, 1000 + Double(i) * 5, 500)]) }
        r.frame([])
        check("두 손가락을 벌리면 확대", r.rec.events == ["zoomBegan", "zoomEnded"], "\(r.rec.events)")
        check("확대량이 간격 변화와 같다(시작 문턱 제외)", abs(r.rec.zoomTotal - 280) < 12 && r.rec.zoomScale > 1.9, "\(r.rec.zoomTotal) \(r.rec.zoomScale)")

        var pinch = Rig()
        for i in 0...30 { pinch.frame([(0, 600 + Double(i) * 5, 500), (1, 1200 - Double(i) * 5, 500)]) }
        pinch.frame([])
        check("오므리면 축소", pinch.rec.events == ["zoomBegan", "zoomEnded"] && pinch.rec.zoomTotal < -250, "\(pinch.rec.events) \(pinch.rec.zoomTotal)")

        // 엄지는 가만히 두고 검지만 움직이는 확대: 가운데가 함께 움직여도 스크롤로 보지 않는다
        var thumb = Rig()
        for i in 0...30 { thumb.frame([(0, 800, 600), (1, 900 + Double(i) * 6, 500 - Double(i) * 6)]) }
        thumb.frame([])
        check("한 손가락만 움직이는 확대도 스크롤로 오인하지 않는다", thumb.rec.events == ["zoomBegan", "zoomEnded"], "\(thumb.rec.events)")

        // 스크롤하면서 손가락 간격이 조금 변해도 확대로 바뀌지 않는다
        var drift = Rig()
        for i in 0...30 { drift.frame([(0, 800, 400 + Double(i) * 10), (1, 1000 + Double(i) * 1.5, 400 + Double(i) * 10)]) }
        drift.frame([])
        check("스크롤 중 간격이 조금 변해도 스크롤 그대로", drift.rec.events == ["began", "ended+coast"], "\(drift.rec.events)")

        var off = Rig()
        off.engine.settings.pinchZoom = false
        for i in 0...30 { off.frame([(0, 800 - Double(i) * 5, 500), (1, 1000 + Double(i) * 5, 500)]) }
        off.frame([])
        check("확대·축소를 끄면 벌려도 확대하지 않는다", !off.rec.events.contains("zoomBegan"), "\(off.rec.events)")

        var third = Rig()
        for i in 0...15 { third.frame([(0, 800 - Double(i) * 5, 500), (1, 1000 + Double(i) * 5, 500)]) }
        for _ in 0..<5 { third.frame([(0, 725, 500), (1, 1075, 500), (2, 900, 700)]) }
        third.frame([])
        check("확대 중 셋째 손가락이 닿으면 확대를 끝낸다", third.rec.events == ["zoomBegan", "zoomEnded"], "\(third.rec.events)")
    }

    // 9. 세·네 손가락 톡
    do {
        var r = Rig()
        for _ in 0..<8 { r.frame([(0, 700, 400), (1, 850, 380), (2, 1000, 400)]) }
        r.frame([])
        check("세 손가락 톡", r.rec.events == ["tap3"], "\(r.rec.events)")

        var four = Rig()
        four.frame([(0, 700, 400), (1, 850, 380)])
        for _ in 0..<8 { four.frame([(0, 700, 400), (1, 850, 380), (2, 1000, 380), (3, 1150, 400)]) }
        four.frame([(0, 700, 400)])
        four.frame([])
        check("네 손가락 톡(시차를 두고 닿고 떨어져도)", four.rec.events == ["tap4"], "\(four.rec.events)")

        var held = Rig()
        for _ in 0..<60 { held.frame([(0, 700, 400), (1, 850, 380), (2, 1000, 400)]) }
        held.frame([])
        check("세 손가락을 오래 대고 있으면 톡이 아니다", held.rec.events.isEmpty, "\(held.rec.events)")
    }

    // 9-2. 네 손가락 오므리기·벌리기
    do {
        let start: [(Int, Double, Double)] = [(0, 700, 400), (1, 1100, 400), (2, 700, 700), (3, 1100, 700)]
        func scaled(_ k: Double) -> [(Int, Double, Double)] {
            start.map { ($0.0, 900 + ($0.1 - 900) * k, 550 + ($0.2 - 550) * k) }
        }
        var inward = Rig()
        for i in 0...25 { inward.frame(scaled(1 - Double(i) * 0.025)) }
        inward.frame([])
        check("네 손가락을 오므리면 오므리기 한 번", inward.rec.events == ["pinchIn4"], "\(inward.rec.events)")

        var outward = Rig()
        for i in 0...25 { outward.frame(scaled(0.5 + Double(i) * 0.025)) }
        outward.frame([])
        check("네 손가락을 벌리면 벌리기 한 번", outward.rec.events == ["pinchOut4"], "\(outward.rec.events)")

        var five = Rig()
        for i in 0...25 {
            let k = 1 - Double(i) * 0.025
            five.frame(scaled(k) + [(4, 900, 550 - 250 * k)])
        }
        five.frame([])
        check("다섯 손가락 오므리기", five.rec.events == ["pinchIn5"], "\(five.rec.events)")

        // 손가락이 조금 흔들린 정도(15픽셀)는 톡이다.
        var wobble = Rig()
        for i in 0..<10 { wobble.frame(scaled(1 - Double(i) * 0.006)) }
        wobble.frame([])
        check("톡 하며 손가락이 조금 흔들려도 톡", wobble.rec.events == ["tap4"], "\(wobble.rec.events)")

        // 톡보다 조금 길게(0.4초) 눌렀다 떼도 톡이다.
        var slow = Rig()
        for _ in 0..<40 { slow.frame(scaled(1)) }
        slow.frame([])
        check("네 손가락을 0.4초 댔다 떼도 톡", slow.rec.events == ["tap4"], "\(slow.rec.events)")

        // 오므리면 손을 떼기 전에, 충분히 움직인 순간 한 번 나간다.
        var live = Rig()
        for i in 0...40 { live.frame(scaled(1 - Double(i) * 0.01)) }
        let beforeLift = live.rec.events
        live.frame([])
        check("오므리면 떼기 전에 오므리기", beforeLift == ["pinchIn4"] && live.rec.events == ["pinchIn4"], "\(beforeLift) \(live.rec.events)")

        // 오므리는 동안 패널이 손가락을 놓쳤다 다시 잡아도(손가락 수 4→2→3→4) 오므리기다.
        var flicker = Rig()
        for i in 0...40 {
            var f = scaled(1 - Double(i) * 0.01)
            if (8...12).contains(i) { f.removeLast(2) }                  // 둘을 놓침
            if (13...16).contains(i) { f.removeFirst() }                 // 다른 하나를 놓침
            if i >= 17 { f = f.enumerated().map { (($0.offset + 1) % 4, $0.element.1, $0.element.2) } }   // 번호가 바뀌어 돌아옴
            flicker.frame(f)
        }
        flicker.frame([])
        check("손가락을 놓쳤다 다시 잡아도 오므리기 한 번", flicker.rec.events == ["pinchIn4"], "\(flicker.rec.events)")

        // 실제 패널에서 받은 움직임
        for (name, frames, want) in [("실제 기록: 네 손가락 오므리기", Recorded.pinch4, "pinchIn4"),
                                     ("실제 기록: 손가락을 자주 놓친 오므리기", Recorded.pinch4Flicker, "pinchIn4"),
                                     ("실제 기록: 다섯 손가락 오므리기", Recorded.pinch5, "pinchIn5"),
                                     ("실제 기록: 네 손가락 톡", Recorded.tap4, "tap4")] {
            var real = Rig()
            for f in frames { real.frame(f, dt: 0.024) }
            real.frame([], dt: 0.024)
            check(name, real.rec.events == [want], "\(real.rec.events)")
        }

        var three = Rig()
        for i in 0...25 {
            let k = 1 - Double(i) * 0.025
            three.frame([(0, 900 - 200 * k, 400), (1, 900 + 200 * k, 400), (2, 900, 550 + 150 * k)])
        }
        three.frame([])
        check("세 손가락은 오므려도 오므리기로 보지 않는다", !three.rec.events.contains { $0.hasPrefix("pinch") }, "\(three.rec.events)")
    }

    // 10. 화면 가장자리에서 안쪽으로 쓸기
    do {
        var r = Rig()
        r.engine.settings.edges = [.right]
        for i in 0...20 { r.frame([(0, 1915 - Double(i) * 8, 500)]) }
        r.frame([])
        check("오른쪽 끝에서 안으로 쓸면 가장자리 동작 한 번, 클릭·끌기 없음", r.rec.events == ["edgeright"], "\(r.rec.events)")

        var off = Rig()
        for i in 0...20 { off.frame([(0, 1915 - Double(i) * 8, 500)]) }
        off.frame([])
        check("동작을 지정하지 않은 가장자리에서는 평소대로 끌기", off.rec.events == ["dragBegan", "dragEnded"], "\(off.rec.events)")

        var along = Rig()
        along.engine.settings.edges = [.right]
        for i in 0...20 { along.frame([(0, 1912, 300 + Double(i) * 10)]) }
        along.frame([])
        check("가장자리를 따라 움직이면 끌기(스크롤 막대)", along.rec.events == ["dragBegan", "dragEnded"], "\(along.rec.events)")

        var tap = Rig()
        tap.engine.settings.edges = [.bottom]
        for _ in 0..<8 { tap.frame([(0, 900, 1075)]) }
        tap.frame([])
        check("가장자리를 누르기만 하면 클릭(Dock 아이콘)", tap.rec.events == ["tap"], "\(tap.rec.events)")

        var hold = Rig()
        hold.engine.settings.edges = [.bottom]
        for _ in 0..<70 { hold.frame([(0, 900, 1075)]) }
        hold.frame([])
        check("가장자리에서도 길게 누르면 우클릭", hold.rec.events == ["right"], "\(hold.rec.events)")

        var bottom = Rig()
        bottom.engine.settings.edges = [.bottom, .top]
        for i in 0...20 { bottom.frame([(0, 900, 1076 - Double(i) * 8)]) }
        bottom.frame([])
        check("아래쪽 끝에서 위로 쓸기", bottom.rec.events == ["edgebottom"], "\(bottom.rec.events)")

        var inside = Rig()
        inside.engine.settings.edges = [.right]
        for i in 0...20 { inside.frame([(0, 1700 - Double(i) * 8, 500)]) }
        inside.frame([])
        check("가장자리가 아닌 곳에서 시작하면 끌기", inside.rec.events == ["dragBegan", "dragEnded"], "\(inside.rec.events)")
    }

    // 11. 단축키 글 해석
    do {
        let a = Keys.parse("cmd+opt+d")
        check("단축키 cmd+opt+d", a?.0 == 2 && a?.1 == [.command, .option], "\(String(describing: a))")
        let b = Keys.parse("Ctrl + Left")
        check("단축키 ctrl+left (대소문자·빈칸 무시)", b?.0 == 123 && b?.1 == [.control], "\(String(describing: b))")
        check("단축키 f11", Keys.parse("f11")?.0 == 103)
        check("알 수 없는 키는 거절", Keys.parse("cmd+hello") == nil && Keys.parse("cmd") == nil && Keys.parse("") == nil)
        check("제스처마다 기본 동작이 있다", Gesture.allCases.allSatisfy { g in GestureAction.presets.contains { $0.id == g.defaultAction } })
        let pairs: [(Gesture, Gesture)] = [(.swipe3left, .swipe4left), (.swipe3right, .swipe4right), (.swipe3up, .swipe4up), (.swipe3down, .swipe4down)]
        check("세 손가락과 네 손가락의 기본 동작이 같다(트랙패드 기본값)", pairs.allSatisfy { $0.0.defaultAction == $0.1.defaultAction })
        check("기본 동작이 트랙패드와 같다",
              Gesture.swipe4up.defaultAction == "missionControl" && Gesture.swipe4down.defaultAction == "appWindows"
              && Gesture.swipe4left.defaultAction == "spaceRight" && Gesture.pinchIn.defaultAction == "apps"
              && Gesture.pinchOut.defaultAction == "showDesktop" && Gesture.edgeRight.defaultAction == "notificationCenter")
        check("화면 키보드를 띄우고 닫을 제스처가 기본으로 하나 있다", Gesture.allCases.contains { $0.defaultAction == "keyboard" })
    }

    // 11-2. 화면 키보드의 입력 판정
    do {
        typealias P = KeyboardModel.Position
        func rig() -> (KeyboardModel, () -> [String]) {
            let m = KeyboardModel()
            var out: [String] = []
            m.onKey = { code, mods in out.append("\(code)" + (mods.contains(.shift) ? "+shift" : "") + (mods.contains(.command) ? "+cmd" : "")) }
            m.onLanguage = { out.append("lang") }
            return (m, { out })
        }
        let q = P(row: 1, column: 1), w = P(row: 1, column: 2), shift = P(row: 3, column: 0), back = P(row: 0, column: 13)
        let cmd = P(row: 4, column: 2), lang = P(row: 4, column: 3), blank = P(row: 3, column: 13)

        let (m0, _) = rig()
        check("줄마다 너비 합이 같다", m0.rows.allSatisfy { abs($0.reduce(0) { $0 + $1.width } - KeyboardModel.unitsPerRow) < 0.001 })
        let size = CGSize(width: 1450, height: 500)
        check("좌표로 키를 찾는다", m0.position(at: CGPoint(x: 200, y: 150), in: size) == q && m0.position(at: CGPoint(x: 1400, y: 50), in: size) == back)

        // 방향키는 십자 모양: ↑ 가 ↓ 바로 위, ← 와 → 가 ↓ 양옆
        let cells = Dictionary(uniqueKeysWithValues: m0.layout(in: size).map { ($0.0, $0.1) })
        func cell(_ code: CGKeyCode) -> CGRect {
            cells.first { m0.key($0.key).kind == .repeating(code) }?.value ?? .zero
        }
        let up = cell(126), down = cell(125), left = cell(123), right = cell(124)
        check("방향키가 십자 모양이다",
              abs(up.minX - down.minX) < 0.5 && abs(up.maxY - down.minY) < 0.5
              && abs(left.maxX - down.minX) < 0.5 && abs(right.minX - down.maxX) < 0.5 && abs(left.minY - down.minY) < 0.5,
              "\(up) \(down) \(left) \(right)")

        // 입력 언어에 따라 글자 키에 한 가지만 보인다
        check("영문 상태에서는 영문만", m0.title(q) == "q" && m0.title(lang) == "ABC", "\(m0.title(q))")
        m0.hangul = true
        m0.languageLabel = "한글"
        check("한글 상태에서는 자모만", m0.title(q) == "ㅂ" && m0.title(lang) == "한글" && m0.title(P(row: 0, column: 1)) == "1", "\(m0.title(q))")
        m0.touchDown(9, at: shift, time: 0)
        check("한글 상태에서 Shift 를 누르면 쌍자음", m0.title(q) == "ㅃ" && m0.title(P(row: 0, column: 1)) == "!", "\(m0.title(q))")
        m0.cancelAll()
        m0.hangul = false

        // 입력 소스 이름으로 자판과 언어 키의 글자를 정한다
        func source(_ id: String, _ name: String = "") -> String {
            let d = KeyboardController.describe(inputSource: id, name: name)
            return (d.hangul ? "자모:" : "쿼티:") + d.label
        }
        check("입력 소스: 한국어 두벌식은 자모", source("com.apple.inputmethod.Korean.2SetKorean") == "자모:한글")
        check("입력 소스: ABC 는 쿼티", source("com.apple.keylayout.ABC") == "쿼티:ABC")
        let kanaSource = KeyboardController.describe(inputSource: "com.apple.inputmethod.Kotoeri.KanaTyping.Japanese", name: "")
        check("입력 소스: 일본어 가나 입력은 가나 자판", kanaSource.kana && !kanaSource.hangul && kanaSource.label == "かな")
        m0.kana = true
        check("가나 상태에서는 글자 키에 가나", m0.title(q) == "た" && m0.title(P(row: 0, column: 3)) == "あ" && m0.title(P(row: 0, column: 12)) == "=",
              "\(m0.title(q)) \(m0.title(P(row: 0, column: 3)))")
        m0.touchDown(9, at: shift, time: 0)
        check("가나 상태에서 Shift 를 누르면 작은 가나", m0.title(P(row: 0, column: 3)) == "ぁ" && m0.title(P(row: 0, column: 10)) == "を" && m0.title(q) == "た")
        m0.cancelAll()
        m0.kana = false
        check("입력 소스: 일본어는 쿼티(시스템 입력기가 변환)",
              source("com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese") == "쿼티:あ"
              && source("com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese.Katakana") == "쿼티:ア"
              && source("com.apple.inputmethod.Kotoeri.RomajiTyping.Roman") == "쿼티:A")
        check("입력 소스: 중국어 병음·오필은 쿼티(시스템 입력기가 변환)",
              source("com.apple.inputmethod.SCIM.ITABC") == "쿼티:拼" && source("com.apple.inputmethod.SCIM.WBX") == "쿼티:五")
        let zhuyin = KeyboardController.describe(inputSource: "com.apple.inputmethod.TCIM.Zhuyin", name: "")
        let cangjie = KeyboardController.describe(inputSource: "com.apple.inputmethod.TCIM.Cangjie", name: "")
        check("입력 소스: 중국어 주음·창힐은 전용 자판", zhuyin.script == .zhuyin && zhuyin.label == "注" && cangjie.script == .cangjie && cangjie.label == "倉")
        m0.script = .zhuyin
        check("주음 상태에서는 주음 부호", m0.title(q) == "ㄆ" && m0.title(P(row: 0, column: 1)) == "ㄅ" && m0.title(P(row: 0, column: 3)) == "ˇ",
              "\(m0.title(q)) \(m0.title(P(row: 0, column: 1)))")
        m0.script = .cangjie
        check("창힐 상태에서는 자근, 숫자는 그대로", m0.title(q) == "手" && m0.title(P(row: 2, column: 1)) == "日" && m0.title(P(row: 0, column: 1)) == "1",
              "\(m0.title(q))")
        m0.script = .latin
        check("주음·창힐 표에 같은 키가 겹치지 않고 글자 키 수가 맞다",
              KeyboardModel.zhuyinKeys.count == 41 && KeyboardModel.cangjieKeys.count == 26
              && Set(KeyboardModel.zhuyinKeys.values.map(\.0)).count == 41 && Set(KeyboardModel.cangjieKeys.values.map(\.0)).count == 26)
        check("입력 소스: 그 밖의 자판은 이름 앞 세 글자", source("com.apple.keylayout.French", "French") == "쿼티:FRE")

        let (m1, o1) = rig()
        m1.touchDown(0, at: q, time: 0)
        check("닿기만 해서는 글자가 입력되지 않는다", o1().isEmpty)
        m1.touchUp(0)
        check("손을 떼면 그 키가 입력된다", o1() == ["12"], "\(o1())")

        let (m2, o2) = rig()
        m2.touchDown(0, at: q, time: 0)
        m2.touchMoved(0, to: w)
        m2.touchUp(0)
        check("옆 키로 미끄러지면 뗀 자리의 키가 입력된다", o2() == ["13"], "\(o2())")

        let (m3, o3) = rig()
        m3.touchDown(0, at: shift, time: 0); m3.touchUp(0)
        m3.touchDown(0, at: q, time: 0); m3.touchUp(0)
        m3.touchDown(0, at: q, time: 0); m3.touchUp(0)
        check("Shift 를 한 번 누르면 다음 글자 하나만 대문자", o3() == ["12+shift", "12"], "\(o3())")

        let (m4, o4) = rig()
        m4.touchDown(0, at: shift, time: 0); m4.touchUp(0)
        m4.touchDown(0, at: shift, time: 0); m4.touchUp(0)
        m4.touchDown(0, at: q, time: 0); m4.touchUp(0)
        m4.touchDown(0, at: w, time: 0); m4.touchUp(0)
        check("Shift 를 두 번 누르면 고정", o4() == ["12+shift", "13+shift"] && m4.shift == .locked, "\(o4())")

        let (m5, o5) = rig()
        m5.touchDown(0, at: shift, time: 0)
        m5.touchDown(1, at: q, time: 0); m5.touchUp(1)
        m5.touchUp(0)
        m5.touchDown(1, at: q, time: 0); m5.touchUp(1)
        check("Shift 를 누른 채 다른 손가락으로 치면 그동안만 대문자", o5() == ["12+shift", "12"] && m5.shift == .off, "\(o5())")

        let (m6, o6) = rig()
        m6.touchDown(0, at: cmd, time: 0); m6.touchUp(0)
        m6.touchDown(0, at: q, time: 0); m6.touchUp(0)
        m6.touchDown(0, at: q, time: 0); m6.touchUp(0)
        check("⌘ 은 다음 키 하나에만 붙는다", o6() == ["12+cmd", "12"], "\(o6())")

        let (m7, o7) = rig()
        m7.touchDown(0, at: back, time: 10)
        check("지우기는 닿는 순간 입력", o7() == ["51"], "\(o7())")
        m7.tick(time: 10.3)
        check("잠깐 누른 동안은 반복하지 않는다", o7().count == 1)
        m7.tick(time: 10.5); m7.tick(time: 10.52); m7.tick(time: 10.58)
        check("길게 누르면 반복한다", o7().count == 3, "\(o7())")
        m7.touchUp(0)
        m7.tick(time: 11)
        check("떼면 반복을 멈추고 한 번 더 입력하지 않는다", o7().count == 3, "\(o7())")

        let (m8, o8) = rig()
        m8.touchDown(0, at: q, time: 0); m8.touchDown(1, at: w, time: 0)
        m8.touchUp(0); m8.touchUp(1)
        check("두 손가락으로 연달아 쳐도 뗀 순서대로 입력", o8() == ["12", "13"], "\(o8())")

        let (m9, o9) = rig()
        m9.touchDown(0, at: lang, time: 0); m9.touchUp(0)
        m9.touchDown(0, at: blank, time: 0); m9.touchUp(0)
        m9.touchDown(0, at: q, time: 0); m9.cancelAll(); m9.touchUp(0)
        check("한/영 키, 빈 자리, 취소", o9() == ["lang"] && m9.key(blank).kind == .spacer, "\(o9())")
        check("닫는 방법 안내에 띄운 제스처 이름이 들어간다",
              GestureAction.keyboardHint(for: .tap4) == "“네 손가락 톡”을 한 번 더 하면 키보드가 사라집니다."
              && GestureAction.keyboardHint(for: .swipe3up).contains("“세 손가락 위로”를 ")
              && GestureAction.keyboardHint(for: nil).contains("메뉴"),
              GestureAction.keyboardHint(for: .tap4))
    }

    // 11-3. 네 가지 언어의 문구
    do {
        func specifiers(_ s: String) -> [String] {
            var out: [String] = []
            var chars = Array(s)[...]
            while let i = chars.firstIndex(of: "%") {
                let next = chars.index(after: i)
                if next < chars.endIndex, chars[next] == "@" || chars[next] == "d" { out.append(String(chars[next])) }
                chars = chars[min(next + 1, chars.endIndex)...]
            }
            return out
        }
        let rows = Strings.table
        check("문구표에 빈 번역이 없다", rows.allSatisfy { !$0.value.0.isEmpty && !$0.value.1.isEmpty && !$0.value.2.isEmpty && !$0.value.3.isEmpty })
        let broken = rows.filter { k, v in [v.0, v.1, v.2, v.3].contains { specifiers($0) != specifiers(k) } }.map(\.key)
        check("번역마다 채워 넣는 자리(%@, %d)가 원문과 같다", broken.isEmpty, "\(broken)")
        // 화면에 나오는 이름들은 모두 문구표에 있어야 한다(빠지면 다른 언어에서 한국어가 그대로 보인다).
        let names = Gesture.allCases.map(\.title) + Gesture.groups.map(\.title) + GestureAction.presets.map(\.title)
        let missing = names.filter { $0 != "Mission Control" && rows[$0] == nil }
        check("제스처·동작 이름이 모두 문구표에 있다", missing.isEmpty, "\(missing)")

        check("시스템 언어로 언어를 고른다",
              Language.detect(["ja-JP", "en-US"]) == .ja && Language.detect(["zh-Hans-CN"]) == .zh
              && Language.detect(["fr-FR", "ko-KR"]) == .ko && Language.detect(["fr-FR"]) == .en)
        check("중국어는 지역에 따라 간체와 번체를 가른다",
              Language.detect(["zh-Hant-TW"]) == .zhHant && Language.detect(["zh-TW"]) == .zhHant && Language.detect(["zh-HK"]) == .zhHant
              && Language.detect(["zh-Hans-CN"]) == .zh && Language.detect(["zh-CN"]) == .zh && Language.resolve("zh-Hant") == .zhHant)
        check("설정의 언어 값을 따른다", Language.resolve("en") == .en && Language.resolve("zh") == .zh)

        Language.current = .en
        check("영어: 문구와 안내", L("잠시 끄기") == "Pause Gestures" && L("‘%@’에서는 끄기", "Safari") == "Turn Off in “Safari”"
              && GestureAction.keyboardHint(for: .tap4) == "Do “Four-finger tap” again to hide the keyboard.", GestureAction.keyboardHint(for: .tap4))
        Language.current = .ja
        check("일본어: 문구와 안내", L("설정…") == "設定…" && GestureAction.keyboardHint(for: .tap4) == "もう一度「4本指でタップ」をするとキーボードが消えます。",
              GestureAction.keyboardHint(for: .tap4))
        Language.current = .zh
        check("중국어: 문구와 안내", L("설정…") == "设置…" && L("동작 중 · 받은 보고 %d개", 3) == "运行中 · 已接收 3 条报告"
              && GestureAction.keyboardHint(for: .tap4) == "再做一次“四指轻点”即可隐藏键盘。", GestureAction.keyboardHint(for: .tap4))
        Language.current = .zhHant
        check("중국어 번체: 문구와 안내", L("설정…") == "設定…" && L("동작 중 · 받은 보고 %d개", 3) == "執行中 · 已接收 3 筆回報"
              && GestureAction.keyboardHint(for: .tap4) == "再做一次「四指點一下」即可隱藏鍵盤。", GestureAction.keyboardHint(for: .tap4))
        // 번체 칸에 간체 글자가 그대로 남아 있지 않은지 본다(三指向左, 通知中心 처럼 두 쪽이 원래 같은 문구는 괜찮다).
        let simplifiedOnly = Set("设键显关开触动权语选项这时计击调创认证没说问请过还应")
        let leftover = rows.filter { $0.value.3.contains { simplifiedOnly.contains($0) } }.map(\.key).sorted()
        check("번체 문구에 간체 글자가 섞여 있지 않다", leftover.isEmpty, "\(leftover)")
        Language.current = .ko
        check("한국어: 표에 없어도 원문 그대로", L("잠시 끄기") == "잠시 끄기" && L("표에 없는 문구") == "표에 없는 문구")
        // 다시 시작하지 않고 언어를 바꿔도 제스처·동작 이름이 따라 바뀐다
        Language.current = .en
        let english = Gesture.groups.first?.title == "Three-finger swipe" && GestureAction.presets.first?.title == "None"
        Language.current = .ko
        check("언어를 바꾸면 이름 목록도 바뀐다", english && Gesture.groups.first?.title == "세 손가락 쓸기" && GestureAction.presets.first?.title == "없음")
        // 예전 기본값 ⌃Space 는 새 기본값으로 읽는다
        let old = try? JSONDecoder().decode(Config.self, from: Data(#"{"keyboardLanguageShortcut":"ctrl+space"}"#.utf8))
        check("언어 키의 예전 기본 단축키는 새 기본값으로 바꿔 읽는다", old?.keyboardLanguageShortcut == "ctrl+opt+space")
    }

    // 12. 보고가 끊기면 강제로 끝낸다
    do {
        var r = Rig()
        for i in 0...10 { r.frame([(0, 800, 400 + Double(i) * 10), (1, 1000, 400 + Double(i) * 10)]) }
        r.engine.end(time: r.time + 0.6)
        check("끊긴 스크롤은 관성 없이 끝난다", r.rec.events == ["began", "ended"] && !r.engine.isActive, "\(r.rec.events)")
    }

    // 12-2. 키보드 한가운데에 뜨는 안내는 어느 언어에서든, 가장 작은 키보드에서도 키보드 안에 들어간다
    do {
        var worst = ""
        var fits = true, readable = true
        for language in Language.allCases {
            Language.current = language
            let texts = Gesture.allCases.map { GestureAction.keyboardHint(for: $0) } + [GestureAction.keyboardHint(for: nil)]
            for fraction in [0.4, 0.7, 1.0] {
                let keyboard = KeyboardController.size(forScreenWidth: 1920, fraction: fraction)
                for text in texts {
                    let hint = HintView.fitted(text: text, keyboardWidth: keyboard.width)
                    let size = hint.fittingSize
                    let origin = KeyboardController.hintOrigin(keyboard: NSRect(origin: .zero, size: keyboard), hint: size)
                    let inside = origin.x >= 0 && origin.y >= 0 && origin.x + size.width <= keyboard.width && origin.y + size.height <= keyboard.height
                    if !inside { fits = false; worst = "\(language.rawValue) \(fraction) \(text)" }
                    // 기본 크기 이상의 키보드에서는 글씨를 줄이지 않고도 들어가야 한다.
                    if fraction >= 0.7, size.height < HintView(text: text, fontSize: HintView.fontSize(keyboardWidth: keyboard.width)).fittingSize.height {
                        readable = false
                        worst = "\(language.rawValue) \(fraction) \(text)"
                    }
                }
            }
        }
        Language.current = .ko
        check("안내 문구는 다섯 언어 모두 키보드 안에 들어간다", fits, worst)
        check("기본 크기 키보드에서는 안내 글씨를 줄이지 않는다", readable, worst)
    }

    // 12-3. 제스처 미리보기의 움직임
    do {
        let aspect = 16.0 / 9
        func mean(_ m: [GestureDemo.Mark], _ f: (GestureDemo.Mark) -> Double) -> Double { m.reduce(0) { $0 + f($1) } / Double(max(m.count, 1)) }
        func at(_ g: Gesture, _ phase: Double) -> [GestureDemo.Mark] { GestureDemo.marks(for: g, phase: phase, aspect: aspect).marks }
        var inside = true, seam = true, shown = true, worst = ""
        for g in Gesture.allCases {
            for step in 0..<100 {
                let phase = Double(step) / 100
                for m in at(g, phase) where abs(m.x) > aspect / 2 || abs(m.y) > 0.5 || m.alpha < 0 || m.alpha > 1 {
                    inside = false
                    worst = "\(g.rawValue) \(phase)"
                }
            }
            // 되풀이되는 이음매에서는 아무것도 보이지 않아야 튀지 않는다.
            if at(g, 0).contains(where: { $0.alpha > 0 }) || at(g, 0.99).contains(where: { $0.alpha > 0 }) { seam = false; worst = g.rawValue }
            if !at(g, 0.3).contains(where: { $0.alpha > 0.9 }) { shown = false; worst = g.rawValue }
        }
        check("미리보기의 손가락은 언제나 화면 안에 있다", inside, worst)
        check("미리보기는 빈 화면에서 시작하고 끝난다", seam, worst)
        check("미리보기마다 손가락이 또렷이 보이는 순간이 있다", shown, worst)
        check("미리보기의 손가락 수", at(.swipe3up, 0.4).count == 3 && at(.swipe4up, 0.4).count == 4 && at(.tap3, 0.3).count == 3
              && at(.tap4, 0.3).count == 4 && at(.pinchIn, 0.4).count == 4 && at(.edgeLeft, 0.4).count == 1)
        check("미리보기의 쓸기 방향",
              mean(at(.swipe3left, 0.7), \.x) < mean(at(.swipe3left, 0.15), \.x) && mean(at(.swipe4right, 0.7), \.x) > mean(at(.swipe4right, 0.15), \.x)
              && mean(at(.swipe3up, 0.7), \.y) < mean(at(.swipe3up, 0.15), \.y) && mean(at(.swipe4down, 0.7), \.y) > mean(at(.swipe4down, 0.15), \.y))
        func spread(_ m: [GestureDemo.Mark]) -> Double { mean(m) { hypot($0.x, $0.y) } }
        check("미리보기의 오므리기와 벌리기",
              spread(at(.pinchIn, 0.7)) < spread(at(.pinchIn, 0.15)) * 0.6 && spread(at(.pinchOut, 0.7)) > spread(at(.pinchOut, 0.15)) * 1.6)
        check("미리보기의 가장자리 쓸기는 가장자리에서 안쪽으로",
              at(.edgeLeft, 0.15)[0].x < -0.8 && at(.edgeLeft, 0.7)[0].x > at(.edgeLeft, 0.15)[0].x + 0.3
              && at(.edgeRight, 0.15)[0].x > 0.8 && at(.edgeRight, 0.7)[0].x < at(.edgeRight, 0.15)[0].x - 0.3
              && at(.edgeTop, 0.7)[0].y > at(.edgeTop, 0.15)[0].y + 0.3 && at(.edgeBottom, 0.7)[0].y < at(.edgeBottom, 0.15)[0].y - 0.3)
        check("미리보기의 톡은 움직이지 않는다", GestureDemo.marks(for: .tap4, phase: 0.3).starts.isEmpty && at(.tap4, 0.25) .map(\.x) == at(.tap4, 0.4).map(\.x))
    }

    // 12-4. 일반 쪽 미리보기: 두 칸이 가운데로 모여 한 칸이 된다
    do {
        let h = IndicatorPreview.height, w: CGFloat = 444
        let apart = IndicatorPreview.panels(at: 0, width: w, height: h), joined = IndicatorPreview.panels(at: 1, width: w, height: h)
        check("미리보기의 두 칸은 처음에 떨어져 있다",
              apart.top.minY - apart.bottom.maxY == IndicatorPreview.gap && apart.top.height == IndicatorPreview.panelHeight
              && apart.top.maxY == h && apart.bottom.minY == 0)
        check("키보드로 바뀌면 두 칸이 가운데에서 맞닿아 한 칸이 된다",
              joined.top.minY == joined.bottom.maxY && joined.top.minY == h / 2
              && joined.top.height + joined.bottom.height == IndicatorPreview.keyboardBoxHeight)
        var smooth = true
        var before = apart
        for step in 1...20 {
            let now = IndicatorPreview.panels(at: CGFloat(step) / 20, width: w, height: h)
            // 사이는 줄어들기만 하고, 두 칸은 겹치지 않으며, 언제나 가운데를 기준으로 위아래가 같다.
            if now.top.minY > before.top.minY || now.top.minY < now.bottom.maxY || abs((now.top.minY - h / 2) - (h / 2 - now.bottom.maxY)) > 0.001 { smooth = false }
            before = now
        }
        check("두 칸은 겹치지 않고 가운데로 고르게 모인다", smooth)
    }

    // 13. 기록은 기본으로 꺼져 있고, 인식된 동작은 메모리에만 최근 것 몇 개를 둔다
    do {
        let plain = try? JSONDecoder().decode(Config.self, from: Data("{}".utf8))
        check("기록 파일은 기본으로 남기지 않는다", Config().logging == false && plain?.logging == false)
        let on = try? JSONDecoder().decode(Config.self, from: Data(#"{"logging":true}"#.utf8))
        check("설정에서 켜면 기록을 남긴다", on?.logging == true)
        check("기록을 켜지 않으면 파일을 열지 않는다", !Log.enabled)
        Recent.clear()
        for i in 0..<(Recent.limit + 15) { Recent.add("동작 \(i)") }
        check("인식된 동작은 최근 것만 남긴다",
              Recent.events.count == Recent.limit && Recent.events.last?.text == "동작 \(Recent.limit + 14)" && Recent.events.first?.text == "동작 15")
        Recent.clear()
        // 최대 손가락 수: 이 패널이 돌려주는 설정 보고 [0x0A, 0x0A] 에서 번호를 뺀 본문을 읽는다
        let field = TouchLayout.wingCool.maxContacts
        check("최대 손가락 수 자리를 읽는다", field.map { TouchLayout.value([0x0A], $0) } == 10)
    }

    // 14. 터치 패널이 붙은 화면 찾기, 화면의 실제 크기에 맞춘 기준값
    do {
        func display(_ name: String, _ w: Double, _ h: Double, mm: (Double, Double), builtIn: Bool = false, wireless: Bool = false,
                     main: Bool = false, id: UInt32) -> DisplayInfo {
            DisplayInfo(id: id, name: name, bounds: CGRect(x: 0, y: 0, width: w, height: h), millimeters: CGSize(width: mm.0, height: mm.1),
                        builtIn: builtIn, wireless: wireless, main: main)
        }
        let panel = display("TYPE-C", 1920, 1080, mm: (409, 230), main: true, id: 1)
        let sidecar = display("Sidecar Display (AirPlay)", 1389, 970, mm: (267, 186), wireless: true, id: 2)
        let laptop = display("Built-in", 1512, 982, mm: (302, 196), builtIn: true, main: true, id: 3)
        let monitor = display("Monitor", 2560, 1440, mm: (597, 336), id: 4)
        var second = panel
        second.main = false

        let alone = Displays.pick([panel, sidecar], saved: "")
        check("외장 화면이 하나면 그 화면으로 정한다(무선 화면은 세지 않는다)", alone?.display.name == "TYPE-C" && alone?.reason == .only)
        let withLaptop = Displays.pick([laptop, second], saved: "")
        check("내장 화면이 주 화면이어도 외장 화면을 고른다", withLaptop?.display.name == "TYPE-C" && withLaptop?.reason == .only)
        let many = Displays.pick([laptop, second, monitor], saved: "")
        check("외장 화면이 여럿이면 정하지 못했다고 알린다", many?.reason == .ambiguous && many?.display.touchCapable == true)
        let chosen = Displays.pick([laptop, second, monitor], saved: "Monitor")
        check("고른 화면이 있으면 그것을 쓴다", chosen?.display.name == "Monitor" && chosen?.reason == .chosen)
        let missing = Displays.pick([laptop, second], saved: "Monitor")
        check("고른 화면이 빠져 있으면 자동으로 정한다", missing?.display.name == "TYPE-C" && missing?.reason == .only)
        let none = Displays.pick([laptop, sidecar], saved: "")
        check("외장 화면이 없으면 주 화면", none?.display.name == "Built-in" && none?.reason == .fallback)
        check("화면이 없으면 정하지 않는다", Displays.pick([], saved: "") == nil)
        check("고를 때는 터치 화면일 수 있는 화면에 표시를 띄운다",
              Displays.pickerTargets([laptop, second, monitor]).map(\.name) == ["TYPE-C", "Monitor"] && Displays.pickerTargets([panel, sidecar]).count == 2)

        let ref = GestureEngine.referencePointsPerMM
        check("화면이 알려 준 크기로 밀도를 구한다", abs(panel.pointsPerMM - ref) < 0.01 && abs(monitor.pointsPerMM - 4.288) < 0.01,
              "\(panel.pointsPerMM) \(monitor.pointsPerMM)")
        let unknown = display("?", 1920, 1080, mm: (0, 0), id: 5), bogus = display("?", 1920, 1080, mm: (16, 9), id: 6)
        check("크기를 모르거나 말이 안 되면 기준 밀도를 쓴다",
              !unknown.sizeKnown && unknown.pointsPerMM == ref && !bogus.sizeKnown && bogus.pointsPerMM == ref && Displays.sizeText(unknown) == nil)
        var turned = panel
        turned.bounds = CGRect(x: 0, y: 0, width: 1080, height: 1920)
        check("화면을 세로로 돌려도 밀도는 같다", abs(turned.pointsPerMM - panel.pointsPerMM) < 0.0001)
        check("시스템이 72dpi 로 어림한 크기는 믿지 않는다",
              Displays.isGuess(millimeters: 677.2, pixels: 1920) && !Displays.isGuess(millimeters: 409, pixels: 1920) && !Displays.isGuess(millimeters: 409, pixels: 0))
        check("크기를 글로 적는다", Displays.sizeText(panel) == "409 × 230 mm")

        func hit(_ x: Double, _ y: Double = 0.5, of count: Int) -> Int? { DisplayPicker.match(Touch(id: 0, x: x, y: y), count: count) }
        check("터치한 자리로 화면을 가려낸다", hit(0.34, of: 2) == 0 && hit(0.66, 0.46, of: 2) == 1 && hit(0.5, of: 1) == 0 && hit(0.74, of: 3) == 2)
        check("동그라미에서 먼 터치는 받지 않는다", hit(0.5, of: 2) == nil && hit(0.33, 0.9, of: 2) == nil && hit(0.05, of: 2) == nil && hit(0.5, of: 0) == nil)
        var apart = true
        for count in 1...5 {
            let xs = (0..<count).map { Double(DisplayPicker.target(index: $0, count: count).x) }
            // 동그라미는 화면 안에 있고, 받아들이는 범위가 옆 동그라미와 겹치지 않는다.
            if xs.contains(where: { $0 * 1280 < Double(DisplayPicker.radius) || (1 - $0) * 1280 < Double(DisplayPicker.radius) }) { apart = false }
            for (a, b) in zip(xs, xs.dropFirst()) where hit((a + b) / 2, of: count) != nil { apart = false }
        }
        check("화면마다 동그라미 자리가 겹치지 않는다", apart)

        // 기준값: 거리는 mm 이고, 기준 화면에서는 예전의 픽셀 기준과 같다
        let px = GestureSettings().scaled(by: ref)
        let close = abs(px.pinchTravel - 40) < 1 && abs(px.multiTapTravel - 30) < 1 && abs(px.fingerJoin - 90) < 1 && abs(px.scrollStart - 8) < 1
            && abs(px.dragStart - 12) < 1 && abs(px.zoomStart - 20) < 1 && abs(px.edgeWidth - 24) < 1 && abs(px.edgeDistance - 80) < 1
            && abs(px.swipeDistance - 0.07 * 1920) < 2
        check("기준 화면에서는 예전 픽셀 기준과 같다", close, "\(px)")
        let old = try? JSONDecoder().decode(Config.self, from: Data(#"{"swipeDistance":0.07,"pinchTravel":40,"edgeWidth":24}"#.utf8))
        check("예전 설정 파일의 픽셀 값은 mm 로 잘못 읽지 않는다", old?.pinchTravelMM == 8.5 && old?.swipeDistanceMM == 29 && old?.edgeWidthMM == 5)

        /// 세 손가락을 오른쪽으로 travel 포인트만큼 쓴다. density 는 화면 1mm 가 몇 포인트인지.
        func swipe(_ density: Double, travel: Double) -> [String] {
            var r = Rig()
            r.engine.pointsPerMM = density
            for i in 0...12 {
                let x = 600 + travel * Double(i) / 12
                r.frame([(0, x, 400), (1, x + 150, 380), (2, x + 300, 400)])
            }
            r.frame([])
            return r.rec.events
        }
        check("기준 화면: 29mm(136포인트)를 넘겨야 스와이프", swipe(ref, travel: 120) == [] && swipe(ref, travel: 150) == ["swipe3right"],
              "\(swipe(ref, travel: 120)) \(swipe(ref, travel: 150))")
        check("두 배 큰 화면에서는 같은 손동작이 절반의 포인트다", swipe(ref / 2, travel: 80) == ["swipe3right"] && swipe(ref / 2, travel: 60) == [],
              "\(swipe(ref / 2, travel: 80)) \(swipe(ref / 2, travel: 60))")
        check("두 배 촘촘한 화면에서는 같은 손동작이 두 배의 포인트다", swipe(ref * 2, travel: 150) == [] && swipe(ref * 2, travel: 300) == ["swipe3right"],
              "\(swipe(ref * 2, travel: 150)) \(swipe(ref * 2, travel: 300))")
        // 톡: 손가락이 4mm 흔들린 것은 화면이 촘촘해 포인트로는 커 보여도 톡이다
        func wobble(_ density: Double, by points: Double) -> [String] {
            var r = Rig()
            r.engine.pointsPerMM = density
            r.frame([(0, 600, 400), (1, 750, 380), (2, 900, 400)])
            r.frame([(0, 600 + points, 400), (1, 750, 380), (2, 900, 400)])
            r.frame([])
            return r.rec.events
        }
        check("톡의 흔들림도 mm 로 잰다", wobble(ref, by: 37) == [] && wobble(ref * 2, by: 37) == ["tap3"] && wobble(ref, by: 20) == ["tap3"],
              "\(wobble(ref, by: 37)) \(wobble(ref * 2, by: 37)) \(wobble(ref, by: 20))")
    }

    print("\n자체 시험: \(passed)개 통과, \(failed)개 실패")
    return failed == 0
}
