import SwiftUI
import Combine
import CoreBluetooth
import AVFoundation
import ReplayKit

struct BLEDeviceItem: Identifiable {
    let id: UUID
    let peripheral: CBPeripheral
    let name: String
    let rssi: Int
}

enum ElevatorCabinetType: String, CaseIterable {
    case wb = "WB"
    case gt = "GT"
    
    var inputRowCount: Int {
        switch self {
        case .wb: return 7
        case .gt: return 8
        }
    }
}

struct SelectedIOSignal: Equatable {
    let rowKey: String
    let bitIndex: Int
    let name: String
}

struct ElevatorErrorDetail: Identifiable, Hashable {
    let id: String
    let code: Int
    let errorName: String
    let condition: String
    let action: String
    let checkPoints: String
    let isUpdating: Bool
}

enum AppLanguage: String {
    case vi
    case en
}

// Một dòng LCD đã định dạng sẵn: mũi tên ở cột lề + 20 ký tự
struct LCDRow: Equatable {
    var leftArrow: String
    var chars: [Character]

    init(text: String) {
        let info = LCDLineText.formatLCDLine(text)
        self.leftArrow = info.leftArrow
        self.chars = info.chars
    }

    static let blank = LCDRow(text: "")
}

final class LCDDisplayModel: ObservableObject {
    @Published var rows: [LCDRow] = Array(repeating: LCDRow.blank, count: HyundaiHHTProtocol.lcdRows)
}

extension Array {
func item(at index: Int) -> Element? {
guard index >= 0 && index < count else { return nil }
return self[index]
}
mutating func setItem(at index: Int, value: Element) {
guard index >= 0 && index < count else { return }
self[index] = value
}
}
