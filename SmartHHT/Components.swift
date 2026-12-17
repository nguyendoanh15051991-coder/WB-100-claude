import SwiftUI
import Combine
import CoreBluetooth
import AVFoundation
import ReplayKit

struct LCDScreenView: View {
    @ObservedObject var lcd: LCDDisplayModel
    let flash: Bool
    var body: some View {
        GeometryReader { geo in
            // 20 ô dữ liệu + 2 ô lề trái/phải (0.6 * 2 = 1.2) -> tổng 21.2
            let innerWidth = max(200, geo.size.width - 42)
            let computedFontSize = (innerWidth / 21.2) * 1.32
            ZStack {
                VStack(alignment: .center, spacing: 5) {
                    ForEach(0..<4, id: \.self) { i in
                        LCDLineText(row: lcd.rows.item(at: i) ?? LCDRow.blank, fontSize: computedFontSize)
                            .equatable()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(Color(red: 0.56, green: 0.78, blue: 0.25))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.6), lineWidth: 4)
                )
                .shadow(color: .black.opacity(0.5), radius: 8, x: 0, y: 4)
                if flash {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white.opacity(0.75))
                        .transition(.opacity)
                }
            }
        }
        .frame(height: 132)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }
}

// Mỗi hàng GPIO chỉ vẽ lại khi dữ liệu của chính hàng đó đổi
struct IORowView: View, Equatable {
    let rowKey: String
    let names: [String]
    let bits: [String]?
    let selectedBit: Int?
    let large: Bool
    let onTap: (Int, String) -> Void

    static func == (lhs: IORowView, rhs: IORowView) -> Bool {
        lhs.rowKey == rhs.rowKey && lhs.names == rhs.names && lhs.bits == rhs.bits
            && lhs.selectedBit == rhs.selectedBit && lhs.large == rhs.large
    }

    var body: some View {
        if large {
            VStack(alignment: .leading, spacing: 3) {
                Text(rowKey)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.cyan.opacity(0.9))
                cellGroup(range: 0..<4)
                cellGroup(range: 4..<8)
            }
            .padding(.horizontal, 8)
        } else {
            HStack(spacing: 4) {
                Text(rowKey)
                    .font(.system(size: 9.2, weight: .bold, design: .monospaced))
                    .foregroundColor(.cyan.opacity(0.9))
                    .frame(width: 45, alignment: .leading)
                    .lineLimit(1)
                cellGroup(range: 0..<8)
            }
            .padding(.horizontal, 8)
        }
    }

    private func cellGroup(range: Range<Int>) -> some View {
        HStack(spacing: large ? 4 : 2) {
            ForEach(Array(range), id: \.self) { i in
                bitCell(bitIndex: i, name: names.item(at: i) ?? "-", bit: bits?.item(at: i))
            }
        }
    }

    @ViewBuilder
    private func bitCell(bitIndex: Int, name: String, bit: String?) -> some View {
        let nameSize: CGFloat = large ? 14 : 9
        let valueSize: CGFloat = large ? 19 : 11.5
        let cellPadding: CGFloat = large ? 5 : 1.5
        if name == "-" {
            VStack(spacing: 0.5) {
                Text("-")
                    .font(.system(size: nameSize, weight: .regular, design: .monospaced))
                    .foregroundColor(.gray.opacity(0.3))
                Text("-")
                    .font(.system(size: valueSize, weight: .regular, design: .monospaced))
                    .foregroundColor(.gray.opacity(0.25))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, cellPadding)
        } else {
            let isOne = (bit == "1")
            let isZero = (bit == "0")
            let isSelected = (selectedBit == bitIndex)
            let nameColor: Color = isOne
                ? Color(red: 0.25, green: 0.95, blue: 0.35)
                : (isZero ? Color(red: 1.0, green: 0.45, blue: 0.45) : Color.gray.opacity(0.85))
            let valColor: Color = isOne
                ? Color(red: 0.25, green: 0.95, blue: 0.35)
                : (isZero ? Color(red: 1.0, green: 0.35, blue: 0.35) : Color.gray.opacity(0.45))
            let bgColor: Color = isOne
                ? Color.green.opacity(0.24)
                : (isZero ? Color.red.opacity(0.22) : Color.white.opacity(0.03))
            let borderColor: Color = isSelected
                ? Color.yellow
                : (isOne ? Color.green.opacity(0.55) : (isZero ? Color.red.opacity(0.5) : Color.clear))
            let borderWidth: CGFloat = isSelected ? 1.5 : 0.8
            VStack(spacing: 0.5) {
                Text(name)
                    .font(.system(size: nameSize, weight: (isOne || isZero) ? .bold : .medium, design: .monospaced))
                    .foregroundColor(nameColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                Text(bit ?? "-")
                    .font(.system(size: valueSize, weight: .heavy, design: .monospaced))
                    .foregroundColor(valColor)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, cellPadding)
            .background(bgColor)
            .cornerRadius(4)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                onTap(bitIndex, name)
            }
        }
    }
}

struct ShareSheetView: UIViewControllerRepresentable {
    let item: Any
    func makeUIViewController(context: Context) -> UIActivityViewController {
        return UIActivityViewController(activityItems: [item], applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct SignalBarsView: View {
    let rssi: Int
    private var activeBars: Int {
        if rssi >= -60 { return 4 }
        if rssi >= -72 { return 3 }
        if rssi >= -85 { return 2 }
        return 1
    }
    private var barColor: Color {
        if rssi >= -65 { return .green }
        if rssi >= -80 { return .yellow }
        return .red
    }
    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            RoundedRectangle(cornerRadius: 1)
                .fill(activeBars >= 1 ? barColor : Color.gray.opacity(0.35))
                .frame(width: 2.5, height: 5)
            RoundedRectangle(cornerRadius: 1)
                .fill(activeBars >= 2 ? barColor : Color.gray.opacity(0.35))
                .frame(width: 2.5, height: 7.5)
            RoundedRectangle(cornerRadius: 1)
                .fill(activeBars >= 3 ? barColor : Color.gray.opacity(0.35))
                .frame(width: 2.5, height: 10)
            RoundedRectangle(cornerRadius: 1)
                .fill(activeBars >= 4 ? barColor : Color.gray.opacity(0.35))
                .frame(width: 2.5, height: 12.5)
        }
    }
}

struct FlagBarsIcon: View {
    let symbol: Character
    let width: CGFloat
    let height: CGFloat
    private var activeBars: (ul: Bool, dz: Bool, dl: Bool) {
        switch symbol {
        case Character("\u{E007}"): return (true, true, true)
        case Character("\u{E006}"): return (true, true, false)
        case Character("\u{E005}"): return (true, false, true)   // byte 5: trên + dưới
        case Character("\u{E004}"): return (true, false, false)
        case Character("\u{E003}"): return (false, true, true)   // byte 3: giữa + dưới
        default:                    return (false, false, false)
        }
    }
    var body: some View {
        let bars = activeBars
        let inkColor = Color(red: 0.05, green: 0.15, blue: 0.05)
        let barHeight = max(2.2, height * 0.14)
        let barWidth = width * 0.78
        VStack(spacing: max(2.5, height * 0.14)) {
            RoundedRectangle(cornerRadius: 0.8)
                .fill(bars.ul ? inkColor : Color.clear)
                .frame(width: barWidth, height: barHeight)
            RoundedRectangle(cornerRadius: 0.8)
                .fill(bars.dz ? inkColor : Color.clear)
                .frame(width: barWidth, height: barHeight)
            RoundedRectangle(cornerRadius: 0.8)
                .fill(bars.dl ? inkColor : Color.clear)
                .frame(width: barWidth, height: barHeight)
        }
        .frame(width: width, height: height)
    }
}

struct LCDLineText: View, Equatable {
    let row: LCDRow
    let fontSize: CGFloat

    // 20 ô dữ liệu giữ nguyên từng cột như app Android (cột 0 vẫn là cột 0, không dồn dòng, không đẩy ký tự ra lề).
    // Hai lề trái / phải là khoảng trống cân đối, tổng cộng mỗi dòng 22 ô.
    static func formatLCDLine(_ raw: String) -> (leftArrow: String, chars: [Character]) {
        let exact = raw.padding(toLength: HyundaiHHTProtocol.lcdCols, withPad: " ", startingAt: 0)
        return (" ", Array(exact.prefix(HyundaiHHTProtocol.lcdCols)))
    }

    var body: some View {
        let list = row.chars
        let marginWidth = fontSize * 0.6
        HStack(spacing: 0) {
            // Lề trái (1 ô)
            Text(row.leftArrow)
                .font(.system(size: fontSize * 0.9, weight: .bold, design: .monospaced))
                .foregroundColor(Color(red: 0.05, green: 0.15, blue: 0.05))
                .frame(width: marginWidth)
            // 20 ô dữ liệu, đúng cột như Android
            Group {
                charCell(list, 0); charCell(list, 1); charCell(list, 2); charCell(list, 3); charCell(list, 4)
                charCell(list, 5); charCell(list, 6); charCell(list, 7); charCell(list, 8); charCell(list, 9)
            }
            Group {
                charCell(list, 10); charCell(list, 11); charCell(list, 12); charCell(list, 13); charCell(list, 14)
                charCell(list, 15); charCell(list, 16); charCell(list, 17); charCell(list, 18); charCell(list, 19)
            }
            // Lề phải (1 ô) cùng bề rộng với lề trái
            Color.clear
                .frame(width: marginWidth, height: 1)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func charCell(_ list: [Character], _ idx: Int) -> some View {
        let ch: Character = list.item(at: idx) ?? Character(" ")
        if HyundaiHHTProtocol.flagSymbols.contains(ch) {
            FlagBarsIcon(symbol: ch, width: fontSize * 0.68, height: fontSize * 0.95)
                .frame(maxWidth: .infinity)
        } else {
            Text(String(ch))
                .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                .foregroundColor(Color(red: 0.05, green: 0.15, blue: 0.05))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity)
        }
    }
}

struct HHTButton: View {
    let title: String
    let icon: String
    let color: Color
    let isEnabled: Bool
    let onPressDown: () -> Void
    let onPressUp: () -> Void
    @GestureState private var isPressed = false

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.subheadline.bold())
            Text(title)
                .font(.footnote.bold())
        }
        .frame(maxWidth: .infinity)
        .frame(height: 60)
        .background(isPressed ? color.opacity(0.6) : color)
        .foregroundColor(.white)
        .cornerRadius(14)
        .opacity(isEnabled ? 1.0 : 0.35)
        .scaleEffect(isPressed ? 0.94 : 1.0)
        .animation(.easeOut(duration: 0.06), value: isPressed)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(isPressed ? Color.white.opacity(0.7) : Color.white.opacity(0.2), lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(0.4), radius: isPressed ? 1 : 4, x: 0, y: isPressed ? 1 : 3)
        .contentShape(Rectangle())
        .allowsHitTesting(isEnabled)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isPressed) { _, state, _ in
                    if isEnabled {
                        state = true
                    }
                }
        )
        .onChange(of: isPressed) { pressed in
            if pressed {
                onPressDown()
            } else {
                onPressUp()
            }
        }
        .onDisappear {
            onPressUp()
        }
    }
}