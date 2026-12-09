import SwiftUI
import Combine
import CoreBluetooth
import AVFoundation
import ReplayKit

// MARK: - MÔ PHỎNG CỬA THANG KHI CHẠY AUTO

enum LiftMotion: Equatable {
    case closed, closing, opening, opened
}

enum LiftDirection: Equatable {
    case up, down
}

struct LiftSimState: Equatable {
    var floor: String
    var motion: LiftMotion
    var direction: LiftDirection?
    var isMoveMode: Bool
}

enum LiftStatusReader {
    // floorIndex: số thứ tự tầng (3 trong "3(1 )" hoặc số bên phải "Auto_Drive   3")
    // floor: nhãn tầng trong ngoặc (1, B1...) — chỉ có ở màn hình trạng thái
    static func read(lines: [String]) -> (isAuto: Bool, isMoveMode: Bool, floor: String?, floorIndex: Int?, motion: LiftMotion?, direction: LiftDirection?) {
        guard lines.count == 4 else { return (false, false, nil, nil, nil, nil) }

        let upper = lines.map { $0.uppercased() }
        let compact = upper.map {
            $0.replacingOccurrences(of: " ", with: "")
              .replacingOccurrences(of: "_", with: "")
              .replacingOccurrences(of: "-", with: "")
        }

        // Màn hình trạng thái: dòng 1 dạng "3(1 )" / "2(B1)" = số thứ tự (nhãn tầng); bỏ qua (IND).
        let floorPattern = #"([0-9]{1,3})?\s*\(\s*(-?[0-9]{1,3}[A-Z]?|[A-Z]{1,2}[0-9]{0,2})\s*\)"#
        var floor: String?
        var floorIndex: Int?
        if let regex = try? NSRegularExpression(pattern: floorPattern),
           let m = regex.firstMatch(in: upper[0], range: NSRange(upper[0].startIndex..., in: upper[0])) {
            if let r = Range(m.range(at: 2), in: upper[0]) {
                floor = String(upper[0][r])
            }
            if let r = Range(m.range(at: 1), in: upper[0]) {
                floorIndex = Int(upper[0][r])
            }
        } else if !upper[0].contains("(") && !upper[0].contains(":") {
            // Màn hình menu trên board: "≡ Auto_Drive        3" — chỉ có số thứ tự ở cuối dòng 1, không có ngoặc
            let modeWords = ["AUTO", "MOVE", "ATT", "DRIVE", "DRV", "LANDING", "MROOM", "INSP", "TEST"]
            let row = upper[0].trimmingCharacters(in: .whitespaces)
            if modeWords.contains(where: { compact[0].contains($0) }),
               let r = row.range(of: #"[A-Z_)]\s+([0-9]{1,3})$"#, options: .regularExpression) {
                let digits = row[r].filter { $0.isNumber }
                floorIndex = Int(digits)
            }
        }

        // Trạng thái cửa và chiều chạy: dòng 2 là chế độ (Auto_Drive) thì Door_Closed / Run Up
        // nằm ở dòng 3, nên đọc cả dòng 2 và dòng 3 (dòng 2 ưu tiên).
        func doorMotion(_ row: String) -> LiftMotion? {
            if row.contains("DOORCLOSING") || row.contains("CLOSING") { return .closing }
            if row.contains("DOOROPENING") || row.contains("OPENING") { return .opening }
            if row.contains("DOORCLOSED") || row.contains("CLOSED") { return .closed }
            if row.contains("DOOROPENED") || row.contains("OPENED") || row.contains("OPESED") { return .opened }
            return nil
        }
        func runDirection(_ row: String) -> LiftDirection? {
            if row.contains("RUNDOWN") || row.contains("RUNDN") || row.contains("DOWNRUN") { return .down }
            if row.contains("RUNUP") || row.contains("UPRUN") { return .up }
            return nil
        }
        let direction: LiftDirection? = runDirection(compact[1]) ?? runDirection(compact[2])
        // Đang có "Run Up / Run Down" thì thang đang chạy => cửa chắc chắn ĐÓNG.
        // Bỏ qua chữ cửa còn sót lại trên LCD (dòng cũ chưa bị xóa hết, ví dụ "Run Up_Opened")
        // và chế độ MOVE(IND) cũng không được coi là cửa mở khi đang chạy.
        let motion: LiftMotion? = (direction != nil)
            ? .closed
            : (doorMotion(compact[1]) ?? doorMotion(compact[2]))

        // LCD thực tế hiện: Auto_Drive, Auto_Test, Auto_Landing, MOVE(IND)_Drv, ATT_Drive.
        // compact đã bỏ dấu cách, gạch dưới, gạch nối nên so khớp không phụ thuộc cách viết.
        let modeRows = compact[0...1]
        let hasNamedAutoMode = modeRows.contains { row in
            row.contains("AUTODRIVE") || row.contains("AUTODRV") ||
            row.contains("AUTOTEST") || row.contains("AUTOLANDING")
        }
        let hasMoveInd = modeRows.contains { $0.contains("MOVE(IND)") || $0.contains("MOVEIND") }
        let hasATTDrive = modeRows.contains { $0.contains("ATTDRIVE") || $0.contains("ATTDRV") }
        let isMoveMode = hasMoveInd
        let isAuto = hasNamedAutoMode || hasMoveInd || hasATTDrive

        return (isAuto, isMoveMode, floor, floorIndex, motion, direction)
    }
}

// Bảng quy đổi số thứ tự tầng → nhãn tầng, học từ màn hình trạng thái "3(1 )".
// Ví dụ 3(1) → thang có 2 tầng hầm: 1=B2, 2=B1, 3=1. Ví dụ 4(1) → 3 tầng hầm: 1=B3, 2=B2, 3=B1.
struct FloorLabelMap {
    private(set) var labels: [Int: String] = [:]
    private(set) var basements: Int? = nil

    mutating func learn(index: Int, label: String) {
        let clean = label.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        if let b = Self.basementCount(index: index, label: clean), b != basements {
            // Số tầng hầm đổi (thang khác) thì bỏ các nhãn đã nhớ trước đó
            if basements != nil { labels.removeAll() }
            basements = b
        }
        labels[index] = clean
    }

    // "Bn" ở vị trí i → số tầng hầm = i + n - 1; tầng nổi k ở vị trí i → số tầng hầm = i - k
    static func basementCount(index: Int, label: String) -> Int? {
        let l = label.uppercased()
        if l.hasPrefix("B"), let n = Int(l.dropFirst()), n >= 1 {
            let b = index + n - 1
            return b >= 0 ? b : nil
        }
        if let k = Int(l), k >= 1 {
            let b = index - k
            return b >= 0 ? b : nil
        }
        return nil
    }

    func label(for index: Int) -> String {
        if let l = labels[index] { return l }
        guard let b = basements else { return String(index) }   // chưa học được thì hiện số thứ tự
        return index <= b ? "B\(b - index + 1)" : String(index - b)
    }

    mutating func reset() {
        labels.removeAll()
        basements = nil
    }
}

// Mô phỏng cửa thang tỉ lệ 18 rộng x 30 cao (khung thiết kế 300 x 500, nhân scale cho vừa vùng đen).
// Khung bao inox mảnh + viền LED, trán cửa có bảng LED (tầng + mũi tên), ngưỡng cửa nhôm,
// cabin vẽ phối cảnh 1 điểm tụ (trần đèn downlight, vách vàng champagne, gương khói, tay vịn, sàn đá hoa văn),
// 2 cánh inox sọc hairline.
struct LiftSimulationView: View {
    let state: LiftSimState
    let scale: CGFloat

    static let designWidth: CGFloat = 300
    static let designHeight: CGFloat = 500

    // Kích thước các phần (đơn vị thiết kế)
    private static let jambW: CGFloat = 22
    private static let headerH: CGFloat = 58
    private static let sillH: CGFloat = 10
    private static var openingW: CGFloat { designWidth - jambW * 2 }              // 256
    private static var openingH: CGFloat { designHeight - headerH - sillH }      // 432

    // Lưu vị trí cửa hiện tại để khi tín hiệu đổi giữa chừng, cửa chạy tiếp từ đúng vị trí.
    @State private var anchorMotion: LiftMotion = .opened
    @State private var anchorDate = Date()
    @State private var anchorOpenness: CGFloat = 1

    private static let travelSeconds: Double = 3.0
    private static let flickerHoldSeconds: Double = 1.5
    private var isDoorMoving: Bool { state.motion == .closing || state.motion == .opening }
    private func d(_ v: CGFloat) -> CGFloat { v * scale }

    private static let ledWarm = Color(red: 1.0, green: 0.95, blue: 0.77)
    private static let ledGlow = Color(red: 1.0, green: 0.88, blue: 0.55)

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(width: d(Self.designWidth), height: d(Self.headerH))
            HStack(spacing: 0) {
                jamb(outerOnLeft: true)
                    .frame(width: d(Self.jambW), height: d(Self.openingH))
                opening
                    .frame(width: d(Self.openingW), height: d(Self.openingH))
                jamb(outerOnLeft: false)
                    .frame(width: d(Self.jambW), height: d(Self.openingH))
            }
            sill
                .frame(width: d(Self.designWidth), height: d(Self.sillH))
        }
        .frame(width: d(Self.designWidth), height: d(Self.designHeight))
        .shadow(color: .black.opacity(0.6), radius: d(10), x: 0, y: d(4))
        .onAppear { begin(state.motion, initial: true) }
        .onChange(of: state.motion) { motion in begin(motion, initial: false) }
    }

    // MARK: Trán cửa inox + bảng LED
    private var header: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.78, green: 0.82, blue: 0.87),
                         Color(red: 0.58, green: 0.63, blue: 0.70),
                         Color(red: 0.44, green: 0.49, blue: 0.56)],
                startPoint: .top, endPoint: .bottom
            )
            VStack(spacing: 0) {
                Rectangle().fill(Color.white.opacity(0.55)).frame(height: max(0.5, d(1)))
                Spacer(minLength: 0)
                // Gờ dưới trán cửa đổ bóng xuống lòng cửa
                Rectangle().fill(Color.black.opacity(0.45)).frame(height: max(1, d(2.5)))
            }
            // LED viền trên khung bao
            VStack {
                Rectangle().fill(Self.ledWarm).frame(height: max(1, d(1.6)))
                    .shadow(color: Self.ledGlow, radius: d(5))
                    .padding(.horizontal, d(3))
                    .padding(.top, d(3))
                Spacer(minLength: 0)
            }
            // Bảng LED hiển thị tầng + mũi tên
            HStack(spacing: 0) {
                Text(state.floor)
                    .font(.system(size: d(20), weight: .heavy, design: .monospaced))
                    .foregroundColor(Color(red: 1.0, green: 0.62, blue: 0.16))
                    .shadow(color: Color(red: 1.0, green: 0.55, blue: 0.1).opacity(0.9), radius: d(4))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: d(46), alignment: .center)
                directionArrow
                    .frame(width: d(24), height: d(28))
            }
            .padding(.horizontal, d(10))
            .frame(width: d(110), height: d(32))
            .background(
                LinearGradient(colors: [Color(red: 0.07, green: 0.07, blue: 0.08), Color(red: 0.01, green: 0.01, blue: 0.02)],
                               startPoint: .top, endPoint: .bottom)
            )
            .clipShape(RoundedRectangle(cornerRadius: d(3)))
            .overlay(
                RoundedRectangle(cornerRadius: d(3))
                    .stroke(Color(red: 0.30, green: 0.33, blue: 0.38), lineWidth: max(1, d(1.5)))
            )
            .shadow(color: .black.opacity(0.5), radius: d(2), x: 0, y: d(1))
            .padding(.top, d(4))
        }
    }

    @ViewBuilder
    private var directionArrow: some View {
        if let dir = state.direction {
            // Mũi tên chạy lên / xuống liên tục khi thang đang chạy
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = CGFloat(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.5) / 0.5)
                Text(dir == .up ? "▲" : "▼")
                    .font(.system(size: d(14), weight: .bold))
                    .foregroundColor(dir == .up ? .green : .red)
                    .offset(y: dir == .up ? d(12 - 24 * t) : d(-12 + 24 * t))
                    .opacity(Double(sin(t * .pi)))
            }
            .clipped()
        } else {
            Color.clear
        }
    }

    // MARK: Trụ khung bao inox (mảnh) + LED viền ngoài
    private func jamb(outerOnLeft: Bool) -> some View {
        let dark = Color(red: 0.36, green: 0.41, blue: 0.48)
        let light = Color(red: 0.84, green: 0.88, blue: 0.92)
        let mid = Color(red: 0.60, green: 0.65, blue: 0.72)
        let stops: [Gradient.Stop] = [
            .init(color: dark, location: 0),
            .init(color: light, location: 0.35),
            .init(color: mid, location: 0.72),
            .init(color: dark, location: 1)
        ]
        return ZStack {
            LinearGradient(gradient: Gradient(stops: stops),
                           startPoint: outerOnLeft ? .leading : .trailing,
                           endPoint: outerOnLeft ? .trailing : .leading)
            HStack(spacing: 0) {
                if !outerOnLeft { Spacer(minLength: 0) }
                Rectangle().fill(Self.ledWarm).frame(width: max(1, d(1.6)))
                    .shadow(color: Self.ledGlow, radius: d(5))
                    .padding(.horizontal, d(3))
                if outerOnLeft { Spacer(minLength: 0) }
            }
            // Mép trong tối để lòng cửa lõm vào
            HStack(spacing: 0) {
                if outerOnLeft { Spacer(minLength: 0) }
                Rectangle().fill(Color.black.opacity(0.5)).frame(width: max(0.5, d(1.2)))
                if !outerOnLeft { Spacer(minLength: 0) }
            }
        }
    }

    // MARK: Ngưỡng cửa nhôm có rãnh trượt
    private var sill: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.80, green: 0.82, blue: 0.85), Color(red: 0.45, green: 0.48, blue: 0.52)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: d(2.2)) {
                Rectangle().fill(Color.black.opacity(0.45)).frame(height: max(0.5, d(1)))
                Rectangle().fill(Color.black.opacity(0.45)).frame(height: max(0.5, d(1)))
            }
            .padding(.horizontal, d(Self.jambW))
        }
    }

    // MARK: Lòng cửa: cabin phía sau, 2 cánh trượt phía trước, bóng đổ mép trong
    private var opening: some View {
        let innerW = d(Self.openingW)
        let innerH = d(Self.openingH)
        let leafW = innerW / 2
        return ZStack {
            CabinInterior()
                .equatable()
                .frame(width: innerW, height: innerH)
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isDoorMoving)) { context in
                let open = openness(at: context.date)
                HStack(spacing: 0) {
                    InoxDoorLeaf(isLeft: true)
                        .equatable()
                        .frame(width: leafW, height: innerH)
                        .offset(x: -leafW * open)
                    InoxDoorLeaf(isLeft: false)
                        .equatable()
                        .frame(width: leafW, height: innerH)
                        .offset(x: leafW * open)
                }
            }
            // Bóng đổ từ trán cửa và 2 trụ vào lòng cửa tạo chiều sâu
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: d(10))
                Spacer(minLength: 0)
            }
            HStack(spacing: 0) {
                LinearGradient(colors: [Color.black.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: d(7))
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, Color.black.opacity(0.35)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: d(7))
            }
        }
        .frame(width: innerW, height: innerH)
        .clipped()
    }

    // 0 = đóng kín, 1 = mở hoàn toàn.
    private func openness(at now: Date) -> CGFloat {
        let motion = isDoorMoving ? anchorMotion : state.motion
        return Self.doorPosition(motion, from: anchorOpenness, since: anchorDate, now: now)
    }

    private static func doorPosition(_ motion: LiftMotion, from: CGFloat, since: Date, now: Date) -> CGFloat {
        let progress = CGFloat(max(0, now.timeIntervalSince(since)) / travelSeconds)
        switch motion {
        case .closing: return max(0, from - progress)
        case .opening: return min(1, from + progress)
        case .opened: return 1
        case .closed: return 0
        }
    }

    private func begin(_ motion: LiftMotion, initial: Bool) {
        let now = Date()
        var start: CGFloat
        var holdPosition = false
        if initial {
            // Mới hiện: đặt cửa đúng trạng thái đang có
            start = (motion == .opened || motion == .closing) ? 1 : 0
        } else {
            start = Self.doorPosition(anchorMotion, from: anchorOpenness, since: anchorDate, now: now)
            // Chống nháy chữ trên LCD: vừa hiện Door_Closed (hoặc Door_Opened) chưa tới 1,5 s mà lại hiện
            // Door_Closing (Door_Opening) thì đó chỉ là nháy, giữ nguyên cửa — không bật mở lại rồi đóng lại.
            let elapsed = now.timeIntervalSince(anchorDate)
            if elapsed < Self.flickerHoldSeconds {
                if motion == .closing && anchorMotion == .closed { start = 0; holdPosition = true }
                if motion == .opening && anchorMotion == .opened { start = 1; holdPosition = true }
            }
        }
        if !holdPosition {
            if motion == .closing && start < 0.05 { start = 1 }
            if motion == .opening && start > 0.95 { start = 0 }
        }
        anchorMotion = motion
        anchorOpenness = start
        anchorDate = now
    }
}

// Nội thất cabin vẽ phối cảnh 1 điểm tụ (vẽ 1 lần, không vẽ lại khi cửa chạy):
// trần tối có tấm đèn + 4 downlight, đèn hắt LED quanh trần, vách inox bạc chia ô có chỉ inox sáng (cùng tông cửa tầng),
// tường hậu có gương khói ở giữa, tay vịn inox tường hậu, (không có bảng gọi tầng, không tay vịn 2 vách bên),
// sàn đá xám trắng có viền và hoa văn thoi, phản chiếu ánh đèn; viền tối quanh mép tạo chiều sâu.
private struct CabinInterior: View, Equatable {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let k = max(0.2, w / 256)

            // Mặt tường hậu (xa nhất) thu nhỏ 0,58 lần; nội suy phối cảnh theo độ sâu z (0 = mép cửa, 1 = tường hậu)
            let backScale: CGFloat = 0.58
            let back = CGRect(x: w * (1 - backScale) / 2, y: h * 0.15, width: w * backScale, height: h * 0.61)
            let depthK = 1 / backScale - 1
            func s(_ z: CGFloat) -> CGFloat { (1 - 1 / (1 + depthK * z)) / (1 - backScale) }
            func pt(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CGPoint {
                let t = s(z)
                let minX = back.minX * t, minY = back.minY * t
                let maxX = w + (back.maxX - w) * t, maxY = h + (back.maxY - h) * t
                return CGPoint(x: minX + (maxX - minX) * x, y: minY + (maxY - minY) * y)
            }
            func sizeAt(_ z: CGFloat) -> CGFloat { 1 - (1 - backScale) * s(z) }
            func quad(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> Path {
                var p = Path()
                p.move(to: a); p.addLine(to: b); p.addLine(to: c); p.addLine(to: d)
                p.closeSubpath()
                return p
            }
            func line(_ a: CGPoint, _ b: CGPoint) -> Path {
                var p = Path(); p.move(to: a); p.addLine(to: b); return p
            }
            func grad(_ colors: [Color], _ a: CGPoint, _ b: CGPoint) -> GraphicsContext.Shading {
                .linearGradient(Gradient(colors: colors), startPoint: a, endPoint: b)
            }

            let champLight = Color(red: 0.84, green: 0.87, blue: 0.91)
            let champ = Color(red: 0.60, green: 0.65, blue: 0.72)
            let champDark = Color(red: 0.28, green: 0.32, blue: 0.38)
            let gold = Color(red: 0.93, green: 0.95, blue: 0.98)
            let goldDark = Color(red: 0.45, green: 0.50, blue: 0.57)
            let warm = Color(red: 1.0, green: 0.93, blue: 0.78)

            ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(Color(red: 0.08, green: 0.07, blue: 0.06)))

            // ---- Trần ----
            let ceiling = quad(pt(0, 0, 0), pt(1, 0, 0), pt(1, 0, 1), pt(0, 0, 1))
            ctx.fill(ceiling, with: grad([Color(red: 0.06, green: 0.07, blue: 0.08), Color(red: 0.17, green: 0.19, blue: 0.22)],
                                         CGPoint(x: w / 2, y: 0), CGPoint(x: w / 2, y: back.minY)))
            let panel = quad(pt(0.14, 0, 0.12), pt(0.86, 0, 0.12), pt(0.86, 0, 0.88), pt(0.14, 0, 0.88))
            ctx.fill(panel, with: .color(warm.opacity(0.10)))
            ctx.stroke(panel, with: .color(gold.opacity(0.55)), lineWidth: max(0.5, 0.8 * k))
            // Downlight
            for (x, z) in [(0.3, 0.3), (0.7, 0.3), (0.3, 0.72), (0.7, 0.72)] as [(CGFloat, CGFloat)] {
                let c = pt(x, 0, z)
                let r = 8 * k * sizeAt(z)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 2.2, y: c.y - r * 0.9, width: r * 4.4, height: r * 1.8)),
                         with: .radialGradient(Gradient(colors: [warm.opacity(0.55), warm.opacity(0)]),
                                               center: c, startRadius: 0, endRadius: r * 2.2))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.7, y: c.y - r * 0.28, width: r * 1.4, height: r * 0.56)),
                         with: .color(.white))
            }

            // ---- Vách trái / phải ----
            for side in [CGFloat(0), CGFloat(1)] {
                let wall = quad(pt(side, 0, 0), pt(side, 0, 1), pt(side, 1, 1), pt(side, 1, 0))
                ctx.fill(wall, with: grad([champDark, champ, champLight],
                                          CGPoint(x: side == 0 ? 0 : w, y: h / 2),
                                          CGPoint(x: side == 0 ? back.minX : back.maxX, y: h / 2)))
                // Ô vách: đường ghép đứng + chỉ inox sáng ngang
                for z in [CGFloat(0.33), CGFloat(0.66)] {
                    ctx.stroke(line(pt(side, 0.04, z), pt(side, 0.92, z)), with: .color(champDark.opacity(0.8)), lineWidth: max(0.5, 1.1 * k))
                }
                for y in [CGFloat(0.06), CGFloat(0.90)] {
                    ctx.stroke(line(pt(side, y, 0), pt(side, y, 1)), with: .color(gold.opacity(0.75)), lineWidth: max(0.5, 0.9 * k))
                }
                // Len chân tường tối
                ctx.fill(quad(pt(side, 0.94, 0), pt(side, 0.94, 1), pt(side, 1, 1), pt(side, 1, 0)), with: .color(Color(red: 0.10, green: 0.11, blue: 0.13)))
            }

            // ---- Tường hậu: 2 tấm inox bạc + gương khói giữa ----
            ctx.fill(Path(back), with: grad([champLight, champ], CGPoint(x: back.midX, y: back.minY), CGPoint(x: back.midX, y: back.maxY)))
            let mirror = CGRect(x: back.minX + back.width * 0.27, y: back.minY + back.height * 0.07,
                                width: back.width * 0.46, height: back.height * 0.80)
            ctx.fill(Path(mirror), with: grad([Color(red: 0.22, green: 0.21, blue: 0.22), Color(red: 0.09, green: 0.09, blue: 0.10)],
                                              CGPoint(x: mirror.minX, y: mirror.minY), CGPoint(x: mirror.maxX, y: mirror.maxY)))
            // Vệt phản chiếu chéo trên gương
            var gleam = ctx
            gleam.clip(to: Path(mirror))
            for (off, wd) in [(CGFloat(0.15), CGFloat(0.18)), (CGFloat(0.45), CGFloat(0.07))] {
                let x0 = mirror.minX + mirror.width * off
                gleam.fill(quad(CGPoint(x: x0, y: mirror.maxY), CGPoint(x: x0 + mirror.width * wd, y: mirror.maxY),
                                CGPoint(x: x0 + mirror.width * (wd + 0.5), y: mirror.minY), CGPoint(x: x0 + mirror.width * 0.5, y: mirror.minY)),
                           with: .color(.white.opacity(0.07)))
            }
            ctx.stroke(Path(mirror), with: .color(gold), lineWidth: max(0.5, 1.2 * k))
            for x in [back.minX + back.width * 0.135, back.maxX - back.width * 0.135] {
                ctx.stroke(line(CGPoint(x: x, y: back.minY + back.height * 0.04), CGPoint(x: x, y: back.maxY - back.height * 0.08)),
                           with: .color(champDark.opacity(0.6)), lineWidth: max(0.5, 0.8 * k))
            }
            ctx.fill(Path(CGRect(x: back.minX, y: back.maxY - back.height * 0.06, width: back.width, height: back.height * 0.06)),
                     with: .color(Color(red: 0.10, green: 0.11, blue: 0.13)))
            // Tay vịn tường hậu
            ctx.fill(quad(pt(0.03, 0.55, 1), pt(0.97, 0.55, 1), pt(0.97, 0.575, 1), pt(0.03, 0.575, 1)),
                     with: grad([gold, goldDark], pt(0.5, 0.55, 1), pt(0.5, 0.575, 1)))

            // ---- Sàn đá kem có viền + hoa văn thoi ----
            let floor = quad(pt(0, 1, 0), pt(1, 1, 0), pt(1, 1, 1), pt(0, 1, 1))
            ctx.fill(floor, with: grad([Color(red: 0.93, green: 0.94, blue: 0.95), Color(red: 0.72, green: 0.75, blue: 0.79)],
                                       CGPoint(x: w / 2, y: h), CGPoint(x: w / 2, y: back.maxY)))
            for i in 1..<4 {
                let x = CGFloat(i) / 4
                ctx.stroke(line(pt(x, 1, 0), pt(x, 1, 1)), with: .color(Color.black.opacity(0.10)), lineWidth: max(0.5, 0.6 * k))
            }
            for z in [CGFloat(0.25), CGFloat(0.5), CGFloat(0.75)] {
                ctx.stroke(line(pt(0, 1, z), pt(1, 1, z)), with: .color(Color.black.opacity(0.10)), lineWidth: max(0.5, 0.6 * k))
            }
            let inlay = quad(pt(0.08, 1, 0.06), pt(0.92, 1, 0.06), pt(0.92, 1, 0.92), pt(0.08, 1, 0.92))
            ctx.stroke(inlay, with: .color(Color(red: 0.25, green: 0.28, blue: 0.33)), lineWidth: max(0.5, 1.6 * k))
            let diamond = quad(pt(0.5, 1, 0.22), pt(0.74, 1, 0.48), pt(0.5, 1, 0.74), pt(0.26, 1, 0.48))
            ctx.fill(diamond, with: .color(Color(red: 0.35, green: 0.40, blue: 0.47).opacity(0.35)))
            ctx.stroke(diamond, with: .color(goldDark), lineWidth: max(0.5, 1 * k))
            // Ánh đèn phản chiếu trên sàn bóng
            let glowC = pt(0.5, 1, 0.45)
            ctx.fill(Path(ellipseIn: CGRect(x: glowC.x - w * 0.32, y: glowC.y - h * 0.05, width: w * 0.64, height: h * 0.10)),
                     with: .radialGradient(Gradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0)]),
                                           center: glowC, startRadius: 0, endRadius: w * 0.32))

            // ---- Cạnh giao các mặt ----
            let edge = GraphicsContext.Shading.color(Color.black.opacity(0.35))
            ctx.stroke(line(pt(0, 0, 1), pt(0, 1, 1)), with: edge, lineWidth: max(0.5, 0.8 * k))
            ctx.stroke(line(pt(1, 0, 1), pt(1, 1, 1)), with: edge, lineWidth: max(0.5, 0.8 * k))
            ctx.stroke(line(pt(0, 1, 1), pt(1, 1, 1)), with: edge, lineWidth: max(0.5, 0.8 * k))

            // ---- Đèn hắt LED quanh trần ----
            ctx.drawLayer { layer in
                layer.addFilter(.blur(radius: 4 * k))
                var cove = Path()
                cove.move(to: pt(0, 0.02, 0))
                cove.addLine(to: pt(0, 0.02, 1))
                cove.addLine(to: pt(1, 0.02, 1))
                cove.addLine(to: pt(1, 0.02, 0))
                layer.stroke(cove, with: .color(warm.opacity(0.9)), lineWidth: 3 * k)
            }
            var coveLine = Path()
            coveLine.move(to: pt(0, 0.02, 0))
            coveLine.addLine(to: pt(0, 0.02, 1))
            coveLine.addLine(to: pt(1, 0.02, 1))
            coveLine.addLine(to: pt(1, 0.02, 0))
            ctx.stroke(coveLine, with: .color(warm), lineWidth: max(0.5, 0.8 * k))

            // ---- Viền tối quanh mép: ánh sáng tập trung giữa cabin ----
            ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)),
                     with: .radialGradient(Gradient(colors: [Color.black.opacity(0), Color.black.opacity(0.45)]),
                                           center: CGPoint(x: w / 2, y: h * 0.45), startRadius: h * 0.18, endRadius: h * 0.72))
        }
    }
}

// Cánh cửa inox sọc hairline đứng (seed cố định nên hoa văn không đổi) + vệt sáng chéo
private struct InoxDoorLeaf: View, Equatable {
    let isLeft: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.58, green: 0.63, blue: 0.70),
                         Color(red: 0.84, green: 0.87, blue: 0.91),
                         Color(red: 0.62, green: 0.67, blue: 0.74)],
                startPoint: isLeft ? .leading : .trailing,
                endPoint: isLeft ? .trailing : .leading
            )
            Canvas { ctx, size in
                var seed: UInt64 = isLeft ? 71 : 113
                func next() -> CGFloat {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat(seed >> 33) / CGFloat(UInt64(1) << 31)
                }
                for _ in 0..<180 {
                    let x = next() * size.width
                    let y0 = next() * size.height * 0.5
                    let len = size.height * (0.4 + next() * 0.6)
                    let light = next() > 0.5
                    let op = 0.05 + next() * 0.10
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: y0))
                    p.addLine(to: CGPoint(x: x, y: min(size.height, y0 + len)))
                    ctx.stroke(p, with: .color((light ? Color.white : Color.black).opacity(op)), lineWidth: 0.5)
                }
            }
            // Vệt sáng chéo phản chiếu đèn sảnh
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .white.opacity(0), location: 0.25),
                    .init(color: .white.opacity(0.22), location: 0.45),
                    .init(color: .white.opacity(0), location: 0.62)
                ]),
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            // Mép giáp nhau tối + mép ngoài có bóng
            HStack(spacing: 0) {
                if isLeft {
                    LinearGradient(colors: [Color.black.opacity(0.25), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 4)
                    Spacer(minLength: 0)
                    Rectangle().fill(Color(red: 0.18, green: 0.21, blue: 0.26)).frame(width: 1)
                } else {
                    Rectangle().fill(Color.white.opacity(0.5)).frame(width: 0.5)
                    Spacer(minLength: 0)
                    LinearGradient(colors: [.clear, Color.black.opacity(0.25)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 4)
                }
            }
        }
    }
}
