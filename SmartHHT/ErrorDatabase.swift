import SwiftUI

// MARK: - KHO DỮ LIỆU MÃ LỖI TỦ WB & GT (TIẾNG VIỆT CHUYÊN NGÀNH THANG MÁY)
final class ElevatorErrorDatabase {
static let shared = ElevatorErrorDatabase()
    private var cache: [ElevatorCabinetType: [ElevatorErrorDetail]] = [:]
    private let cacheLock = NSLock()

    // Danh sách được ghép 1 lần rồi lưu lại, không ghép lại mỗi lần tra cứu
    func errors(for cabinet: ElevatorCabinetType) -> [ElevatorErrorDetail] {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let cached = cache[cabinet] { return cached }
        let list: [ElevatorErrorDetail]
        switch cabinet {
        case .wb: list = Self.wbErrorsPart1 + Self.wbErrorsPart2
        case .gt: list = Self.gtErrorsPart1 + Self.gtErrorsPart2
        }
        cache[cabinet] = list
        return list
    }

    // Trả về bản mã lỗi theo ngôn ngữ đang chọn (dữ liệu gốc tiếng Việt giữ nguyên để dò lỗi)
    func localized(_ err: ElevatorErrorDetail, language: AppLanguage) -> ElevatorErrorDetail {
        guard language == .en else { return err }
        if err.isUpdating {
            // Mục tạo từ tên trên LCD (chưa có trong bảng) thì giữ nguyên tên lỗi
            let keepName = !err.errorName.hasPrefix("MÃ ")
            return ElevatorErrorDetail(id: err.id, code: err.code,
                                       errorName: keepName ? err.errorName : "CODE " + String(format: "%03d", err.code),
                                       condition: "Updating", action: "Updating", checkPoints: "Updating",
                                       isUpdating: true)
        }
        guard let t = ElevatorErrorDatabase.englishTexts[err.id], t.count == 3 else { return err }
        return ElevatorErrorDetail(id: err.id, code: err.code, errorName: err.errorName,
                                   condition: t[0], action: t[1], checkPoints: t[2], isUpdating: false)
    }
    static func make(_ cab: String, _ code: Int, _ name: String, _ cond: String, _ act: String, _ check: String) -> ElevatorErrorDetail {
        ElevatorErrorDetail(id: cab + "-" + String(code), code: code, errorName: name, condition: cond, action: act, checkPoints: check, isUpdating: false)
    }
    
    static func updating(_ cab: String, _ code: Int) -> ElevatorErrorDetail {
        let codeStr = code < 10 ? ("00" + String(code)) : (code < 100 ? ("0" + String(code)) : String(code))
        return ElevatorErrorDetail(id: cab + "-" + String(code), code: code, errorName: "MÃ " + codeStr, condition: "Đang cập nhật", action: "Đang cập nhật", checkPoints: "Đang cập nhật", isUpdating: true)
    }
}
