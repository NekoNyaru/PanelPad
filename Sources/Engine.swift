import Foundation
import CoreGraphics

// 패널이 보내는 보고를 손가락 목록으로 바꾸고(FrameAssembler), 손가락 움직임을 제스처로 바꾼다(GestureEngine).
// 이 파일은 기기나 화면에 직접 닿지 않는다. 그래서 --selftest 로 가상 입력만 넣어 검증할 수 있다.

/// 한 손가락. x, y 는 0...1 (패널 왼쪽 위가 0,0).
struct Touch: Equatable {
    var id: Int
    var x: Double
    var y: Double
}

/// WingCoolTouch 27c0:0858 의 터치 보고(보고 번호 0x0D) 형식. 자체 시험에서 가상 보고를 만들 때 쓴다.
/// 실제 해석은 기기의 설명서를 읽어 만든 TouchLayout(HIDDescriptor.swift)을 따른다.
///   [번호 0x0D] [손가락1: 5바이트] [손가락2: 5바이트] [스캔 시각 2바이트] [손가락 수 1바이트]
///   손가락 5바이트 = (bit0 닿음, bit4-7 손가락 번호), X 2바이트(0...16383), Y 2바이트(0...9599)
/// 손가락이 3개 이상이면 같은 형식의 보고를 연달아 보낸다. 첫 보고의 "손가락 수"가 전체 개수이고
/// 이어지는 보고는 0이다.
struct PanelFormat {
    static let reportID: UInt8 = 0x0D
    static let slotsPerReport = 2
    static let slotSize = 5
    static let xMax = 16383.0
    static let yMax = 9599.0
    static let bodyLength = slotsPerReport * slotSize + 3   // 13
}

/// 보고를 모아 한 프레임(그 순간 닿아 있는 손가락 전부)으로 만든다. 보고의 모양은 TouchLayout 이 알려 준다.
/// 손가락이 보고 하나의 자리 수보다 많으면 기기가 보고를 연달아 보낸다(첫 보고에만 전체 손가락 수가 있다).
final class FrameAssembler {
    let layout: TouchLayout
    private var expected = 0
    private var scanTime = -1
    private var pending: [Touch] = []        // 닿아 있는 손가락만
    private var taken = 0                    // 이번 프레임에서 읽은 자리 수(뗀 손가락 포함)

    init(layout: TouchLayout = .wingCool) { self.layout = layout }

    /// 보고 하나를 넣는다. 프레임이 완성되면 닿아 있는 손가락 목록을 돌려준다.
    func feed(_ bytes: [UInt8]) -> [Touch]? {
        var b = bytes[...]
        if layout.reportID != 0, b.count == layout.bodyLength + 1, b.first == layout.reportID { b = b.dropFirst() }
        guard b.count == layout.bodyLength else { return nil }
        let body = Array(b)
        guard let countField = layout.contactCount else {
            return read(body, slots: layout.slots.count, from: 0)   // 손가락 수를 알려 주지 않는 기기: 보고 하나가 한 프레임
        }
        let scan = layout.scanTime.map { TouchLayout.value(body, $0) } ?? -1
        let count = TouchLayout.value(body, countField)

        let continues = expected > 0 && taken < expected && (layout.scanTime == nil || scan == scanTime)
        if count > 0 && !continues {
            expected = count
            scanTime = scan
            pending = []
            taken = 0
        } else if expected == 0 {
            return count == 0 && allSlotsIdle(body) ? [] : nil   // 손가락이 없다는 보고
        }

        let take = max(0, min(layout.slots.count, expected - taken))
        pending += read(body, slots: take, from: taken)
        taken += take

        guard taken >= expected else { return nil }
        expected = 0
        return pending
    }

    func reset() { expected = 0; taken = 0; pending = [] }

    /// 앞에서부터 slots 개의 자리를 읽어 닿아 있는 손가락만 돌려준다. 번호 칸이 없는 기기는 자리 순서를 번호로 쓴다.
    private func read(_ body: [UInt8], slots: Int, from offset: Int) -> [Touch] {
        var out: [Touch] = []
        for (i, slot) in layout.slots.prefix(slots).enumerated() where TouchLayout.value(body, slot.tip) != 0 {
            let id = slot.id.map { TouchLayout.value(body, $0) } ?? (offset + i)
            let x = Double(TouchLayout.value(body, slot.x)) / Double(max(slot.x.max, 1))
            let y = Double(TouchLayout.value(body, slot.y)) / Double(max(slot.y.max, 1))
            out.append(Touch(id: id, x: min(max(x, 0), 1), y: min(max(y, 0), 1)))
        }
        return out
    }

    private func allSlotsIdle(_ body: [UInt8]) -> Bool {
        layout.slots.allSatisfy { TouchLayout.value(body, $0.tip) == 0 }
    }
}

enum SwipeDirection: String { case left, right, up, down }

/// 화면 가장자리. 그 가장자리에서 시작해 안쪽으로 쓸어 들어오는 동작에 쓴다.
enum ScreenEdge: String, CaseIterable { case left, right, top, bottom }

/// 제스처 엔진이 내보내는 동작. 실제 앱은 화면에 보내고, 자체 시험은 기록만 한다.
protocol GestureOutput: AnyObject {
    func scrollBegan(at point: CGPoint)
    func scroll(dx: Double, dy: Double)
    func scrollEnded(velocityX: Double, velocityY: Double)
    func swipe(fingers: Int, direction: SwipeDirection)
    func multiTap(fingers: Int)
    /// 네 손가락 이상을 한데 오므리거나(spread = false) 벌렸다(spread = true).
    func pinch(fingers: Int, spread: Bool)
    func edgeSwipe(_ edge: ScreenEdge)
    func tap(at point: CGPoint)
    func dragBegan(at point: CGPoint)
    func dragMoved(to point: CGPoint)
    func dragEnded(at point: CGPoint)
    func rightClick(at point: CGPoint)
    func zoomBegan(at point: CGPoint)
    /// distance: 두 손가락 사이 거리의 변화(픽셀, 벌리면 +). magnification: 직전 거리 대비 변화 비율.
    func zoom(distance: Double, magnification: Double)
    func zoomEnded()
    func note(_ text: String)
}

/// 거리는 모두 mm 로 적는다. 화면의 크기나 해상도가 달라도 같은 손동작이 같은 제스처가 되게 하려는 것이다.
/// 엔진이 화면의 밀도(1mm 가 몇 포인트인지, GestureEngine.pointsPerMM)를 곱해 포인트로 바꿔 쓴다.
struct GestureSettings {
    var swipeDistance = 29.0        // 스와이프로 인정하는 이동 거리(mm)
    var swipeSettle = 0.06          // 손가락 수가 늘어난 뒤 이 시간(초) 동안은 판정하지 않는다
    var scrollStart = 1.7           // 스크롤이 시작되는 이동 거리(mm)
    var dragStart = 2.5             // 한 손가락이 이만큼(mm) 움직이면 끌기로 본다
    var tapClick = true             // 한 손가락 터치를 누르기·끌기로 바꿀지
    var longPressRightClick = true  // 한 손가락으로 가만히 길게 누르면 우클릭
    var longPress = 0.6             // 길게 누르기로 보는 시간(초)
    var twoFingerTap = true         // 두 손가락으로 톡 치면 우클릭
    var tapMaxDuration = 0.3        // 톡 치기로 보는 최대 시간(초)
    var pinchZoom = true            // 두 손가락을 벌리거나 오므리면 확대·축소
    var zoomStart = 4.3             // 확대·축소가 시작되는 손가락 간격 변화(mm)
    var edges: Set<ScreenEdge> = [] // 가장자리 쓸기를 받을 가장자리(동작이 지정된 것만)
    var edgeWidth = 5.0             // 가장자리로 보는 폭(mm)
    var edgeDistance = 17.0         // 안쪽으로 이만큼(mm) 들어오면 가장자리 쓸기로 본다
    var multiTapDuration = 0.45     // 세·네 손가락 톡으로 보는 최대 시간(초). 여러 손가락은 닿고 떨어지는 데 시차가 있어 넉넉히 둔다
    var multiTapTravel = 6.4        // 세·네 손가락 톡에서 허용하는 흔들림(mm)
    var pinchTravel = 8.5           // 네 손가락 오므리기·벌리기: 손가락들이 가운데 쪽으로(또는 바깥으로) 평균 이만큼 움직이면 인정(mm)
    var fingerJoin = 19.0           // 사라졌다 다시 나타난 손가락을 같은 손가락으로 이어 붙이는 거리(mm)

    /// 거리를 모두 k 배 한 것. 엔진이 mm 를 포인트로 바꿀 때 쓴다.
    func scaled(by k: Double) -> GestureSettings {
        var s = self
        s.swipeDistance *= k; s.scrollStart *= k; s.dragStart *= k; s.zoomStart *= k
        s.edgeWidth *= k; s.edgeDistance *= k; s.multiTapTravel *= k; s.pinchTravel *= k; s.fingerJoin *= k
        return s
    }
}

final class GestureEngine {
    /// 설정(거리는 mm). 판정에는 이것을 지금 화면의 포인트로 바꾼 px 를 쓴다.
    var settings = GestureSettings() { didSet { px = settings.scaled(by: pointsPerMM) } }
    var screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    /// 화면 1mm 가 몇 포인트인지. 화면이 알려 준 실제 크기로 정한다(Displays.pointsPerMM). 모르면 기준 밀도.
    var pointsPerMM = GestureEngine.referencePointsPerMM { didSet { px = settings.scaled(by: pointsPerMM) } }
    /// 크기를 알 수 없는 화면에 쓰는 밀도: 너비 1920포인트에 409mm 인 화면(약 18.5인치). 기준값을 처음 맞춘 화면이다.
    static let referencePointsPerMM = 1920.0 / 409.0
    private var px = GestureSettings().scaled(by: GestureEngine.referencePointsPerMM)
    weak var output: GestureOutput?

    private var active = false
    private var maxCount = 0
    private var lastTime = 0.0
    private var startTime = 0.0

    // 한 손가락 누르기·끌기
    private var firstPoint = CGPoint.zero
    private var lastPoint = CGPoint.zero
    private var maxMove = 0.0
    private var dragging = false
    private var didDrag = false
    private var longPressed = false
    private var edgeCandidate: ScreenEdge?
    private var edgeFired = false

    // 두 손가락 스크롤
    private var scrollIDs: Set<Int> = []
    private var scrollPrev = CGPoint.zero
    private var scrollTravel = CGPoint.zero
    private var scrolling = false
    private var velocity = CGPoint.zero
    private var scrollPrevTime = 0.0
    private var lastMoveTime = 0.0
    private var didScroll = false

    // 두 손가락 톡 치기, 확대·축소
    private var twoPoint: CGPoint?
    private var pinchStart = 0.0
    private var pinchPrev = 0.0
    private var zooming = false
    private var didZoom = false

    // 세·네 손가락 스와이프
    private var swipeCount = 0
    private var swipeStart = CGPoint.zero
    private var swipeSince = 0.0
    private var swipeFired = false
    private var swipeTravel = 0.0

    // 손가락 따라가기. 여러 손가락이 함께 움직이면 패널이 손가락을 잠깐씩 놓치고 번호도 바꿔 준다
    // (오므리는 동안 손가락 수가 4→3→2→4 로 흔들린다). 그래서 손가락 수나 번호에 기대지 않고,
    // 사라진 자리 가까이에 다시 나타난 손가락을 같은 손가락으로 이어 붙여 처음 자리와 지금 자리를 기억한다.
    private struct Track {
        var id: Int
        var start: CGPoint
        var last: CGPoint
    }
    private var tracks: [Track] = []
    private var handCenter = CGPoint.zero    // 손가락이 가장 많이 닿았던 순간의 가운데

    private func follow(_ touches: [Touch], _ pts: [CGPoint]) {
        var freeTouch = Set(touches.indices), freeTrack = Set(tracks.indices)
        func dist(_ i: Int, _ j: Int) -> Double { Double(hypot(pts[i].x - tracks[j].last.x, pts[i].y - tracks[j].last.y)) }
        // 번호가 같은 것끼리 먼저, 남은 것은 가까운 것끼리 잇는다.
        for sameID in [true, false] {
            var pairs: [(d: Double, i: Int, j: Int)] = []
            for i in freeTouch {
                for j in freeTrack where !sameID || tracks[j].id == touches[i].id {
                    let d = dist(i, j)
                    if d <= px.fingerJoin { pairs.append((d, i, j)) }
                }
            }
            for p in pairs.sorted(by: { $0.d < $1.d }) where freeTouch.contains(p.i) && freeTrack.contains(p.j) {
                freeTouch.remove(p.i)
                freeTrack.remove(p.j)
                tracks[p.j].last = pts[p.i]
                tracks[p.j].id = touches[p.i].id
            }
        }
        for i in freeTouch.sorted() { tracks.append(Track(id: touches[i].id, start: pts[i], last: pts[i])) }
    }

    /// 손가락들이 가운데로 모인 평균 거리(+), 흩어진 평균 거리(−).
    private var gather: Double {
        func far(_ p: CGPoint) -> Double { Double(hypot(p.x - handCenter.x, p.y - handCenter.y)) }
        return tracks.reduce(0.0) { $0 + far($1.start) - far($1.last) } / Double(max(maxCount, 1))
    }

    /// 손 전체가 한쪽으로 옮겨 간 거리.
    private var drift: Double {
        guard !tracks.isEmpty else { return 0 }
        let sum = tracks.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.last.x - $1.start.x, y: $0.y + $1.last.y - $1.start.y) }
        return Double(hypot(sum.x, sum.y)) / Double(tracks.count)
    }

    /// 가장 많이 움직인 손가락이 움직인 거리.
    private var fingerMove: Double {
        tracks.reduce(0.0) { max($0, Double(hypot($1.last.x - $1.start.x, $1.last.y - $1.start.y))) }
    }

    var isActive: Bool { active }
    var lastFrameTime: Double { lastTime }

    func frame(_ touches: [Touch], time: Double) {
        lastTime = time
        let n = touches.count
        if n == 0 { end(time: time); return }

        let pts = touches.map(point)
        let c = centroid(pts)
        if !active {
            active = true
            startTime = time
            maxCount = 0
            firstPoint = c
            lastPoint = c
            maxMove = 0
            dragging = false
            didDrag = false
            longPressed = false
            scrollIDs = []
            scrolling = false
            didScroll = false
            velocity = .zero
            twoPoint = nil
            zooming = false
            didZoom = false
            swipeCount = 0
            swipeFired = false
            swipeTravel = 0
            tracks = []
            edgeFired = false
            edgeCandidate = n == 1 ? edge(at: c) : nil
        }
        if n > maxCount { handCenter = c }
        maxCount = max(maxCount, n)
        follow(touches, pts)

        // 네 손가락 이상 오므리기·벌리기. 지금 보이는 손가락 수와 상관없이, 이어 붙인 손가락들의 움직임으로 판정한다.
        // 톡은 손가락이 전혀 움직이지 않으므로 여기에 걸리지 않는다.
        if maxCount >= 4 && !swipeFired {
            let g = gather
            if abs(g) >= px.pinchTravel && abs(g) > drift {
                swipeFired = true
                output?.pinch(fingers: maxCount, spread: g < 0)
            }
        }

        // 한 손가락: 가만히 있다 떼면 누르기(end 에서 처리), 움직이면 끌기, 가만히 오래 누르면 우클릭.
        // 누르는 신호는 움직이기 시작할 때에야 보낸다. 그래야 둘째 손가락이 조금 늦게 닿아도 엉뚱한 클릭이 나지 않는다.
        if n == 1 && maxCount == 1 {
            maxMove = max(maxMove, hypot(c.x - firstPoint.x, c.y - firstPoint.y))
            lastPoint = c
            // 가장자리에서 시작했으면 안쪽으로 쓸어 들어오는지 먼저 본다. 가장자리를 따라 움직이면 평소의 끌기로 돌아간다.
            if let edge = edgeCandidate, !edgeFired, !longPressed {
                let (inward, along) = split(edge, from: firstPoint, to: c)
                if inward >= px.edgeDistance && inward > along * 1.2 {
                    edgeFired = true
                    output?.edgeSwipe(edge)
                } else if along >= px.dragStart * 2 && along > inward {
                    edgeCandidate = nil
                }
            }
            let waitingForEdge = edgeCandidate != nil
            if settings.tapClick && !longPressed && !edgeFired {
                if !dragging && maxMove >= px.dragStart && !waitingForEdge {
                    dragging = true
                    didDrag = true
                    output?.dragBegan(at: firstPoint)
                }
                if dragging {
                    output?.dragMoved(to: c)
                } else if settings.longPressRightClick && maxMove < px.dragStart && time - startTime >= settings.longPress {
                    // 메뉴가 뜬 뒤에는 손가락을 움직이거나 떼어도 더 보내지 않는다.
                    longPressed = true
                    edgeCandidate = nil
                    output?.rightClick(at: firstPoint)
                }
            }
        } else if dragging {
            dragging = false
            output?.dragEnded(at: lastPoint)
        }

        if n >= 3 {
            if scrolling { finishScroll(time: time, coast: false) }
            finishZoom()
            if n > swipeCount {
                swipeCount = n
                swipeStart = c
                swipeSince = time
            } else if n == swipeCount {
                swipeTravel = max(swipeTravel, Double(hypot(c.x - swipeStart.x, c.y - swipeStart.y)))
            }
            if n == swipeCount && !swipeFired && time - swipeSince >= settings.swipeSettle {
                let dx = Double(c.x - swipeStart.x), dy = Double(c.y - swipeStart.y)
                let need = px.swipeDistance
                if abs(dx) >= need && abs(dx) > abs(dy) * 1.4 {
                    swipeFired = true
                    output?.swipe(fingers: swipeCount, direction: dx < 0 ? .left : .right)
                } else if abs(dy) >= need && abs(dy) > abs(dx) * 1.4 {
                    swipeFired = true
                    output?.swipe(fingers: swipeCount, direction: dy < 0 ? .up : .down)
                }
            }
            return
        }

        // 세 손가락 이상이 한 번이라도 닿았으면, 떼는 도중에 스크롤이 튀지 않게 끝까지 무시한다.
        guard n == 2 && maxCount == 2 else {
            if scrolling && n < 2 { finishScroll(time: time, coast: true) }
            finishZoom()
            scrollIDs = []
            return
        }

        let gap = Double(hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y))
        let ids = Set(touches.map(\.id))
        if ids != scrollIDs {
            scrollIDs = ids
            scrollPrev = c
            scrollPrevTime = time
            pinchPrev = gap
            if twoPoint == nil { twoPoint = c }
            if !scrolling && !zooming {
                scrollTravel = .zero
                pinchStart = gap
            }
            return
        }
        let dx = Double(c.x - scrollPrev.x), dy = Double(c.y - scrollPrev.y)
        let dt = max(time - scrollPrevTime, 0.001)
        scrollPrev = c
        scrollPrevTime = time

        if zooming {
            let change = gap - pinchPrev
            if change != 0 {
                output?.zoom(distance: change, magnification: change / max(pinchPrev, 1))
                pinchPrev = gap
            }
            return
        }
        if !scrolling {
            // 아직 스크롤인지 확대·축소인지 정하지 않았다. 두 손가락이 같은 쪽으로 가면 스크롤,
            // 간격이 이동 거리보다 더 많이 변하면 확대·축소로 본다. 한 번 정하면 손을 뗄 때까지 바꾸지 않는다.
            scrollTravel.x += dx
            scrollTravel.y += dy
            let travel = Double(hypot(scrollTravel.x, scrollTravel.y))
            let spread = abs(gap - pinchStart)
            let pinching = settings.pinchZoom && spread >= travel * 1.2
            if pinching && spread >= px.zoomStart {
                zooming = true
                didZoom = true
                pinchPrev = gap
                output?.zoomBegan(at: c)
                return
            }
            guard travel >= px.scrollStart && !pinching else { return }
            scrolling = true
            didScroll = true
            velocity = .zero
            lastMoveTime = time
            output?.scrollBegan(at: c)
            return
        }
        // 속도는 초당 픽셀. 최근 움직임에 더 무게를 둔다.
        velocity = CGPoint(x: velocity.x * 0.6 + dx / dt * 0.4, y: velocity.y * 0.6 + dy / dt * 0.4)
        if dx != 0 || dy != 0 {
            lastMoveTime = time
            output?.scroll(dx: dx, dy: dy)
        }
    }

    /// 스크롤을 끝낸다. 손가락이 멈춘 채로 떨어졌으면 관성 없이 끝낸다.
    private func finishScroll(time: Double, coast: Bool) {
        scrolling = false
        let moving = coast && time - lastMoveTime <= 0.08
        output?.scrollEnded(velocityX: moving ? Double(velocity.x) : 0, velocityY: moving ? Double(velocity.y) : 0)
    }

    private func finishZoom() {
        guard zooming else { return }
        zooming = false
        output?.zoomEnded()
    }

    /// 손가락이 모두 떨어졌거나, 보고가 끊겨서 강제로 끝낼 때.
    func end(time: Double) {
        guard active else { return }
        active = false
        let moved = didScroll || didZoom || didDrag
        if dragging {
            dragging = false
            output?.dragEnded(at: lastPoint)
        } else if scrolling {
            finishScroll(time: time, coast: true)
        } else if zooming {
            finishZoom()
        } else if settings.tapClick && maxCount == 1 && maxMove < px.dragStart && !longPressed && !edgeFired {
            output?.tap(at: firstPoint)
        } else if maxCount >= 3 && maxCount <= 5 && !swipeFired && !moved
                    && swipeTravel < px.multiTapTravel && fingerMove < px.multiTapTravel,
                  time - startTime <= settings.multiTapDuration {
            // 세 손가락 이상을 댔다가 바로 뗐다. 손가락 하나라도 움직였으면 톡이 아니다.
            output?.multiTap(fingers: maxCount)
        } else if settings.twoFingerTap && maxCount == 2 && !moved, let p = twoPoint,
                  time - startTime <= settings.tapMaxDuration {
            // 두 손가락을 댔다가 바로 뗐다: 두 손가락의 가운데에서 우클릭.
            output?.rightClick(at: p)
        }
    }

    /// 그 점이 동작이 지정된 가장자리에 있으면 그 가장자리. 모서리에서는 좌우를 먼저 본다.
    private func edge(at p: CGPoint) -> ScreenEdge? {
        let w = CGFloat(px.edgeWidth)
        let order: [(ScreenEdge, Bool)] = [
            (.left, p.x - screen.minX <= w), (.right, screen.maxX - p.x <= w),
            (.top, p.y - screen.minY <= w), (.bottom, screen.maxY - p.y <= w),
        ]
        return order.first { $0.1 && settings.edges.contains($0.0) }?.0
    }

    /// 움직임을 "가장자리에서 안쪽으로"와 "가장자리를 따라" 두 성분으로 나눈다.
    private func split(_ edge: ScreenEdge, from a: CGPoint, to b: CGPoint) -> (inward: Double, along: Double) {
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
        switch edge {
        case .left: return (dx, abs(dy))
        case .right: return (-dx, abs(dy))
        case .top: return (dy, abs(dx))
        case .bottom: return (-dy, abs(dx))
        }
    }

    private func point(_ t: Touch) -> CGPoint {
        CGPoint(x: screen.minX + t.x * screen.width, y: screen.minY + t.y * screen.height)
    }

    private func centroid(_ p: [CGPoint]) -> CGPoint {
        let s = p.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: s.x / CGFloat(p.count), y: s.y / CGFloat(p.count))
    }
}
