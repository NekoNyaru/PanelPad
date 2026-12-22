import Foundation

// 터치 화면이 "내 보고는 이렇게 생겼다"고 알려 주는 설명서(HID report descriptor)를 읽어,
// 손가락 자리·좌표·손가락 수가 보고의 몇 번째 비트에 있는지 알아낸다.
// 그래서 특정 제품에 맞춰 두지 않아도, Windows 용 멀티터치 규격을 따르는 터치 화면이면 같은 코드로 읽을 수 있다.
// 이 파일은 기기에 닿지 않는다. 설명서 바이트만 넣어 자체 시험으로 확인한다.

/// 터치 보고 하나의 모양. 비트 위치는 보고 번호 바이트를 뺀 본문 기준이다.
struct TouchLayout: Equatable {
    struct Field: Equatable {
        var bit: Int
        var size: Int
        var max: Int
    }

    /// 손가락 하나의 자리.
    struct Slot: Equatable {
        var tip: Field           // 닿아 있는가
        var id: Field?           // 손가락 번호(없으면 자리 순서를 번호로 쓴다)
        var x: Field
        var y: Field
    }

    /// 기기에 써 넣는 설정 보고의 한 칸(입력 방식).
    struct Feature: Equatable {
        var reportID: UInt8
        var bit: Int
        var size: Int
        var length: Int          // 보고 번호를 뺀 본문 바이트 수
    }

    var reportID: UInt8          // 0 이면 보고 번호가 없는 기기
    var slots: [Slot]
    var scanTime: Field?
    var contactCount: Field?
    var bodyLength: Int          // 보고 번호를 뺀 본문 바이트 수
    var maxContactsReport: UInt8?    // "최대 손가락 수"를 읽는 설정 보고 번호
    var maxContacts: Field?          // 그 보고 본문에서 값이 있는 자리
    var inputMode: Feature?          // 여러 손가락 보고로 바꾸는 설정

    /// WingCoolTouch 27c0:0858: 이 앱을 처음 만들 때 쓴 패널. 설명서를 읽지 못했을 때의 기준이자 자체 시험의 기준이다.
    ///   [손가락1: 5바이트] [손가락2: 5바이트] [스캔 시각 2바이트] [손가락 수 1바이트]
    ///   손가락 5바이트 = (bit0 닿음, bit4-7 손가락 번호), X 2바이트(0...16383), Y 2바이트(0...9599)
    static let wingCool = TouchLayout(
        reportID: 0x0D,
        slots: (0..<2).map { i in
            let base = i * 40
            return Slot(tip: Field(bit: base, size: 1, max: 1), id: Field(bit: base + 4, size: 4, max: 15),
                        x: Field(bit: base + 8, size: 16, max: 16383), y: Field(bit: base + 24, size: 16, max: 9599))
        },
        scanTime: Field(bit: 80, size: 16, max: 65535),
        contactCount: Field(bit: 96, size: 8, max: 127),
        bodyLength: 13,
        maxContactsReport: 0x0A,
        maxContacts: Field(bit: 0, size: 8, max: 10),
        inputMode: Feature(reportID: 0x21, bit: 0, size: 8, length: 2))

    /// 본문에서 한 칸의 값을 꺼낸다(낮은 비트부터).
    static func value(_ body: [UInt8], _ f: Field) -> Int {
        var v = 0
        for i in 0..<min(f.size, 32) {
            let bit = f.bit + i
            guard bit / 8 < body.count else { break }
            if body[bit / 8] & UInt8(1 << (bit % 8)) != 0 { v |= 1 << i }
        }
        return v
    }

    /// 설명서 바이트를 읽는다. 터치 화면(손가락 자리가 하나라도 있는 보고)이 아니면 nil.
    static func parse(_ descriptor: [UInt8]) -> TouchLayout? {
        struct Usage: Equatable { var page: Int, id: Int }
        let digitizer = 0x0D, desktop = 0x01
        let touchScreen = Usage(page: digitizer, id: 0x04), configuration = Usage(page: digitizer, id: 0x0E)
        let finger = Usage(page: digitizer, id: 0x22)

        // 전역 값(다음 항목들에 계속 적용), 지역 값(다음 입력 항목 하나에만 적용)
        var page = 0, logicalMax = 0, reportSize = 0, reportCount = 0, reportID = 0
        var usages: [Usage] = []
        var usageMin: Usage?, usageMax: Usage?
        var collections: [Usage] = []
        var fingerIndex = -1                      // 지금 들어와 있는 손가락 묶음의 순번
        var fingerStack: [Int] = []
        var inputBits: [Int: Int] = [:], featureBits: [Int: Int] = [:]

        // 손가락 묶음마다 모은 칸. 보고 번호별로 나눠 담는다.
        struct Partial { var tip: Field?, id: Field?, x: Field?, y: Field? }
        var partial: [Int: [Int: Partial]] = [:]  // 보고 번호 → 손가락 순번 → 칸
        var scan: [Int: Field] = [:], count: [Int: Field] = [:]
        var maxContacts: UInt8?, maxField: Field?
        var mode: (id: Int, bit: Int, size: Int)?

        var i = 0
        while i < descriptor.count {
            let prefix = descriptor[i]
            if prefix == 0xFE {                   // 긴 항목: 건너뛴다
                guard i + 1 < descriptor.count else { break }
                i += 3 + Int(descriptor[i + 1])
                continue
            }
            let size = [0, 1, 2, 4][Int(prefix & 0x03)], type = Int(prefix >> 2) & 0x03, tag = Int(prefix >> 4)
            guard i + size < descriptor.count else { break }
            var data = 0
            for b in 0..<size { data |= Int(descriptor[i + 1 + b]) << (8 * b) }
            i += 1 + size

            switch (type, tag) {
            case (1, 0x0): page = data
            case (1, 0x2): logicalMax = data
            case (1, 0x7): reportSize = data
            case (1, 0x8): reportID = data
            case (1, 0x9): reportCount = data
            case (2, 0x0): usages.append(size == 4 ? Usage(page: data >> 16, id: data & 0xFFFF) : Usage(page: page, id: data))
            case (2, 0x1): usageMin = Usage(page: page, id: data)
            case (2, 0x2): usageMax = Usage(page: page, id: data)
            case (0, 0xA):                        // 묶음 시작
                let u = usages.first ?? Usage(page: page, id: 0)
                collections.append(u)
                if u == finger {
                    fingerIndex += 1
                    fingerStack.append(fingerIndex)
                } else {
                    fingerStack.append(-1)
                }
                usages = []; usageMin = nil; usageMax = nil
            case (0, 0xC):                        // 묶음 끝
                _ = collections.popLast()
                _ = fingerStack.popLast()
                usages = []; usageMin = nil; usageMax = nil
            case (0, 0x8), (0, 0xB):              // 입력 / 설정(feature)
                let isInput = tag == 0x8, constant = data & 0x01 != 0
                var offset = (isInput ? inputBits : featureBits)[reportID] ?? 0
                for n in 0..<reportCount {
                    defer { offset += reportSize }
                    guard !constant else { continue }
                    let u: Usage
                    if n < usages.count { u = usages[n] }
                    else if let last = usages.last { u = last }
                    else if let lo = usageMin, let hi = usageMax, lo.id + n <= hi.id { u = Usage(page: lo.page, id: lo.id + n) }
                    else { continue }
                    let field = Field(bit: offset, size: reportSize, max: logicalMax)
                    let inTouchScreen = collections.contains(touchScreen)
                    let slot = fingerStack.last(where: { $0 >= 0 })
                    if isInput, inTouchScreen {
                        if let slot, collections.last == finger {
                            var p = partial[reportID]?[slot] ?? Partial()
                            switch (u.page, u.id) {
                            case (digitizer, 0x42): p.tip = p.tip ?? field
                            case (digitizer, 0x51): p.id = p.id ?? field
                            case (desktop, 0x30): p.x = p.x ?? field
                            case (desktop, 0x31): p.y = p.y ?? field
                            default: break
                            }
                            partial[reportID, default: [:]][slot] = p
                        } else if u == Usage(page: digitizer, id: 0x56) {
                            scan[reportID] = scan[reportID] ?? field
                        } else if u == Usage(page: digitizer, id: 0x54) {
                            count[reportID] = count[reportID] ?? field
                        }
                    } else if !isInput {
                        if u == Usage(page: digitizer, id: 0x55), maxContacts == nil {
                            maxContacts = UInt8(truncatingIfNeeded: reportID)
                            maxField = field
                        }
                        if u == Usage(page: digitizer, id: 0x52), collections.contains(configuration), mode == nil {
                            mode = (reportID, offset, reportSize)
                        }
                    }
                }
                if isInput { inputBits[reportID] = offset } else { featureBits[reportID] = offset }
                usages = []; usageMin = nil; usageMax = nil
            case (0, _):                          // 출력 등 다른 주 항목: 지역 값만 비운다
                usages = []; usageMin = nil; usageMax = nil
            default:
                break
            }
        }

        // 손가락 자리가 가장 많은 보고를 터치 보고로 본다.
        let candidates = partial.mapValues { slots in
            slots.sorted { $0.key < $1.key }.compactMap { _, p -> Slot? in
                guard let tip = p.tip, let x = p.x, let y = p.y, x.max > 0, y.max > 0 else { return nil }
                return Slot(tip: tip, id: p.id, x: x, y: y)
            }
        }
        guard let best = candidates.max(by: { ($0.value.count, -$0.key) < ($1.value.count, -$1.key) }), !best.value.isEmpty else { return nil }
        let id = best.key
        return TouchLayout(
            reportID: UInt8(truncatingIfNeeded: id), slots: best.value, scanTime: scan[id], contactCount: count[id],
            bodyLength: ((inputBits[id] ?? 0) + 7) / 8, maxContactsReport: maxContacts, maxContacts: maxField,
            inputMode: mode.map { Feature(reportID: UInt8(truncatingIfNeeded: $0.id), bit: $0.bit, size: $0.size,
                                          length: ((featureBits[$0.id] ?? 0) + 7) / 8) })
    }

    /// "입력 방식" 설정 보고를 만든다(보고 번호 포함). mode: 0 = 마우스 흉내, 2 = 여러 손가락 보고.
    func inputModeReport(_ mode: Int) -> [UInt8]? {
        guard let f = inputMode else { return nil }
        var body = [UInt8](repeating: 0, count: max(f.length, (f.bit + f.size + 7) / 8))
        for i in 0..<f.size where mode & (1 << i) != 0 {
            body[(f.bit + i) / 8] |= UInt8(1 << ((f.bit + i) % 8))
        }
        return [f.reportID] + body
    }
}
