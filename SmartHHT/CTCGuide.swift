import SwiftUI

// Hướng dẫn chỉnh thông số mở / đóng cửa của tủ CTC (Figure 6.1 – 6.4)
enum CTCOperation {
    case open, close
}

struct CTCGuideItem {
    let titleEN: String
    let titleVI: String
    let pathsEN: [String]
    let pathsVI: [String]
}

enum CTCOperationGuide {
    // Câu tiếng Việt cho đường dẫn menu: arrow "↑" = tăng, "↓" = giảm
    private static func vi(_ path: String, _ arrow: String = "", _ prefix: String = "") -> String {
        let action: String
        switch arrow {
        case "↑": action = "tăng giá trị ↑"
        case "↓": action = "giảm giá trị ↓"
        default: action = "chỉnh giá trị"
        }
        return prefix + "Vào " + path + " và " + action + "."
    }

    private static func g(_ en: String, _ vi: String, _ pathsEN: [String], _ pathsVI: [String]) -> CTCGuideItem {
        CTCGuideItem(titleEN: en, titleVI: vi, pathsEN: pathsEN, pathsVI: pathsVI)
    }

    // ===================== WB =====================
    static let wbOpen: [CTCGuideItem] = [
        g("Adjust the parameters when noise is heard at the start of door opening operation.",
          "Chỉnh khi có tiếng ồn lúc cửa bắt đầu mở.",
          ["Go to 02_PROGRAM → 01_CONTROL → 06_OP_ACCEL_POINT and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 06_OP_ACCEL_POINT")]),
        g("Creep section speed at the start of the opening operation",
          "Tốc độ đoạn chạy chậm (creep) khi bắt đầu mở cửa.",
          ["Go to 02_PROGRAM → 01_CONTROL → 05_OP_START_CREEP_MPM and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 05_OP_START_CREEP_MPM")]),
        g("Acceleration during the opening operation",
          "Gia tốc khi mở cửa.",
          ["Go to 02_PROGRAM → 01_CONTROL → 07_OP_ACCEL and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 07_OP_ACCEL")]),
        g("Deceleration during the opening operation",
          "Giảm tốc khi mở cửa.",
          ["Go to 02_PROGRAM → 01_CONTROL → 08_OP_DECCEL and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 08_OP_DECCEL")]),
        g("Adjust the deceleration distance during the opening operation.",
          "Chỉnh quãng đường giảm tốc khi mở cửa.",
          ["Go to 02_PROGRAM → 01_CONTROL → 10_OP_DEC_OFFSET and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 10_OP_DEC_OFFSET")]),
        g("Movement distance after the OPL sensor signal is detected.",
          "Quãng đường cửa chạy tiếp sau khi nhận tín hiệu cảm biến OPL (giới hạn mở).",
          ["Go to 02_PROGRAM → 01_CONTROL → 11_OP_PTN9_LENGTH and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 11_OP_PTN9_LENGTH")]),
        g("Adjust the parameter in case of vibrations when opening starts or closing ends",
          "Chỉnh khi cửa bị rung lúc bắt đầu mở hoặc lúc kết thúc đóng.",
          ["Go to 02_PROGRAM → 04_FACTORY → 08_WSC_2h and adjust the value."],
          [vi("02_PROGRAM → 04_FACTORY → 08_WSC_2h")]),
        g("Adjust the parameter in case of a stack effect of opening operations",
          "Chỉnh khi bị hiệu ứng ống khói (stack effect – gió lùa giếng thang) lúc mở cửa.",
          ["① Go to 02_PROGRAM → 04_FACTORY → 01_OPEN_TQ_LIMIT and adjust the value ↑.",
           "② Go to 02_PROGRAM → 04_FACTORY → 13_OPEN_STANDSTILL and adjust the value ↑.",
           "③ Go to 02_PROGRAM → 01_CONTROL → 10_OP_DEC_OFFSET and adjust the value ↑.",
           "④ Go to 02_PROGRAM → 01_CONTROL → 11_OP_PTN9_LENGTH and adjust the value ↑."],
          [vi("02_PROGRAM → 04_FACTORY → 01_OPEN_TQ_LIMIT", "↑", "① "),
           vi("02_PROGRAM → 04_FACTORY → 13_OPEN_STANDSTILL", "↑", "② "),
           vi("02_PROGRAM → 01_CONTROL → 10_OP_DEC_OFFSET", "↑", "③ "),
           vi("02_PROGRAM → 01_CONTROL → 11_OP_PTN9_LENGTH", "↑", "④ ")])
    ]

    static let wbClose: [CTCGuideItem] = [
        g("Creep section door speed during the closing operation",
          "Tốc độ cửa ở đoạn chạy chậm (creep) khi đóng.",
          ["Go to 02_PROGRAM → 01_CONTROL → 15_CL_CREEP_SPD and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 15_CL_CREEP_SPD")]),
        g("Acceleration during the closing operation",
          "Gia tốc khi đóng cửa.",
          ["Go to 02_PROGRAM → 01_CONTROL → 12_CL_ACCEL and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 12_CL_ACCEL")]),
        g("Deceleration during the closing operation",
          "Giảm tốc khi đóng cửa.",
          ["Go to 02_PROGRAM → 01_CONTROL → 14_CL_DECEL and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 14_CL_DECEL")]),
        g("Max. door operation speed related to the closing power",
          "Tốc độ đóng cửa tối đa (liên quan đến lực đóng).",
          ["Go to 02_PROGRAM → 01_CONTROL → 13_CL_MAX_SPEED and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 13_CL_MAX_SPEED")]),
        g("Adjust the deceleration distance during the closing operation.",
          "Chỉnh quãng đường giảm tốc khi đóng cửa.",
          ["Go to 02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET")]),
        g("Movement distance after the CLL sensor signal is detected",
          "Quãng đường cửa chạy tiếp sau khi nhận tín hiệu cảm biến CLL (giới hạn đóng).",
          ["Go to 02_PROGRAM → 01_CONTROL → 17_CL_PTN9_LENGTH and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 17_CL_PTN9_LENGTH")]),
        g("Adjust the parameter in case of a stack effect of closing operations\n(if a door-collision noise occurs during the closing operation after the hall door spring changed,)",
          "Chỉnh khi bị hiệu ứng ống khói lúc đóng cửa\n(khi có tiếng va đập lúc đóng cửa sau khi đã thay/chỉnh lò xo cửa tầng).",
          ["⑤ Go to 02_PROGRAM → 04_FACTORY → 02_CLOSE_TQ_LIMIT and adjust the value ↑.",
           "⑥ Go to 02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET and adjust the value ↑."],
          [vi("02_PROGRAM → 04_FACTORY → 02_CLOSE_TQ_LIMIT", "↑", "⑤ "),
           vi("02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET", "↑", "⑥ ")]),
        g("Adjust the parameter when a door-collision noise occurs during the closing operation.",
          "Chỉnh khi có tiếng va đập cửa lúc đóng.",
          ["① Go to 02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET and adjust the value.",
           "② Go to 02_PROGRAM → 01_CONTROL → 15_CL_CREEP_SPD and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET", "", "① "),
           vi("02_PROGRAM → 01_CONTROL → 15_CL_CREEP_SPD", "", "② ")]),
        g("[Re-opening] Deceleration distance offset during the re-opening operation",
          "[Mở lại cửa] Bù quãng đường giảm tốc khi cửa đang đóng thì mở lại (re-open).",
          ["Go to 02_PROGRAM → 01_CONTROL → 18_Re-OP_DEC_OFFSET and adjust the value."],
          [vi("02_PROGRAM → 01_CONTROL → 18_Re-OP_DEC_OFFSET")]),
        g("[Re-opening] Door opening distance when re-opening is a short run",
          "[Mở lại cửa] Quãng đường mở cửa khi mở lại kiểu chạy ngắn (SHORT RUN).",
          ["Go to 02_PROGRAM → 04_FACTORY → 23_S_RETURN_ZONE and adjust the value."],
          [vi("02_PROGRAM → 04_FACTORY → 23_S_RETURN_ZONE")])
    ]

    // ===================== GT =====================
    static let gtOpen: [CTCGuideItem] = [
        g("Make an adjustment if noise occurs right after the door opens.",
          "Chỉnh khi có tiếng ồn ngay sau khi cửa bắt đầu mở.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 06_OP_ACCEL_POINT value"],
          [vi("02_PROGRAM → 01_CONTROL → 06_OP_ACCEL_POINT")]),
        g("Speed in the creep section upon open start",
          "Tốc độ đoạn chạy chậm (creep) khi bắt đầu mở cửa.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 05_OP_START_CREEP_MPM value"],
          [vi("02_PROGRAM → 01_CONTROL → 05_OP_START_CREEP_MPM")]),
        g("Acceleration upon open operation",
          "Gia tốc khi mở cửa.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 07_OP_ACCEL value"],
          [vi("02_PROGRAM → 01_CONTROL → 07_OP_ACCEL")]),
        g("Deceleration upon open operation",
          "Giảm tốc khi mở cửa.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 08_OP_DECCEL value"],
          [vi("02_PROGRAM → 01_CONTROL → 08_OP_DECCEL")]),
        g("Deceleration distance adjustment upon open operation",
          "Chỉnh quãng đường giảm tốc khi mở cửa.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 10_OP_DEC_OFFSET value"],
          [vi("02_PROGRAM → 01_CONTROL → 10_OP_DEC_OFFSET")]),
        g("Movement distance after entering the OPL sensor",
          "Quãng đường cửa chạy tiếp sau khi vào cảm biến OPL (giới hạn mở).",
          ["02_PROGRAM → 01_CONTROL → Adjust the 11_OP_PTN9_LENGTH value"],
          [vi("02_PROGRAM → 01_CONTROL → 11_OP_PTN9_LENGTH")]),
        g("Adjustment parameters when vibrations are generated at the beginning of open operation or at the end of close operation",
          "Chỉnh khi cửa bị rung lúc bắt đầu mở hoặc lúc kết thúc đóng.",
          ["02_PROGRAM → 04_FACTORY → Adjust 08_WSC_2h value"],
          [vi("02_PROGRAM → 04_FACTORY → 08_WSC_2h")]),
        g("When there is a stack effect, adjust the parameters related to open operation (after taking a measure to increase the spring tension).",
          "Khi bị hiệu ứng ống khói (stack effect), chỉnh các thông số mở cửa (sau khi đã tăng lực căng lò xo).",
          ["02_PROGRAM → 04_FACTORY → Adjust the 01_OPEN_TQ_LIMIT value ↑",
           "02_PROGRAM → 04_FACTORY → Adjust the 13_OPEN_STANDSTILL value ↑",
           "02_PROGRAM → 01_CONTROL → Adjust the 10_OP_DEC_OFFSET value ↓",
           "02_PROGRAM → 01_CONTROL → Adjust the 11_OP_PTN9_LENGTH value↑(2~3mm)"],
          [vi("02_PROGRAM → 04_FACTORY → 01_OPEN_TQ_LIMIT", "↑"),
           vi("02_PROGRAM → 04_FACTORY → 13_OPEN_STANDSTILL", "↑"),
           vi("02_PROGRAM → 01_CONTROL → 10_OP_DEC_OFFSET", "↓"),
           "Vào 02_PROGRAM → 01_CONTROL → 11_OP_PTN9_LENGTH và tăng giá trị ↑ (2~3mm)."])
    ]

    static let gtClose: [CTCGuideItem] = [
        g("Door speed in the creep section in close operation",
          "Tốc độ cửa ở đoạn chạy chậm (creep) khi đóng.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 15_CL_CREEP_SPD value"],
          [vi("02_PROGRAM → 01_CONTROL → 15_CL_CREEP_SPD")]),
        g("Acceleration upon close operation",
          "Gia tốc khi đóng cửa.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 12_CL_ACCEL value"],
          [vi("02_PROGRAM → 01_CONTROL → 12_CL_ACCEL")]),
        g("Deceleration upon close operation",
          "Giảm tốc khi đóng cửa.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 14_CL_DECEL value"],
          [vi("02_PROGRAM → 01_CONTROL → 14_CL_DECEL")]),
        g("Maximum door speed related to the closing force",
          "Tốc độ đóng cửa tối đa (liên quan đến lực đóng).",
          ["02_PROGRAM → 01_CONTROL → Adjust the 13_CL_MAX_SPEED value"],
          [vi("02_PROGRAM → 01_CONTROL → 13_CL_MAX_SPEED")]),
        g("Deceleration distance adjustment for close operation",
          "Chỉnh quãng đường giảm tốc khi đóng cửa.",
          ["02_PROGRAM → 01_CONTROL → Adjust the 16_CL_DEC_OFFSET value"],
          [vi("02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET")]),
        g("Movement distance after entering the CLL sensor",
          "Quãng đường cửa chạy tiếp sau khi vào cảm biến CLL (giới hạn đóng).",
          ["02_PROGRAM → 01_CONTROL → Adjust the 17_CL_PTN9_LENGTH value"],
          [vi("02_PROGRAM → 01_CONTROL → 17_CL_PTN9_LENGTH")]),
        g("Adjustment parameters in case of a stack effect in close operation\n(If an impact noise occurs during close operation due to spring tension after taking an action to increase the spring tension)",
          "Chỉnh khi bị hiệu ứng ống khói lúc đóng cửa\n(khi có tiếng va đập lúc đóng do lực lò xo, sau khi đã tăng lực căng lò xo).",
          ["02_PROGRAM → 04_FACTORY → Adjust the 02_CLOSE_TQ_LIMIT value ↑",
           "02_PROGRAM → 01_CONTROL → Adjust the 16_CL_DEC_OFFSET value ↑"],
          [vi("02_PROGRAM → 04_FACTORY → 02_CLOSE_TQ_LIMIT", "↑"),
           vi("02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET", "↑")]),
        g("Adjustment parameters when collision sound occurs at the hall door while closing",
          "Chỉnh khi có tiếng va đập ở cửa tầng lúc đóng.",
          ["① 02_PROGRAM → 01_CONTROL → Adjust the 16_CL_DEC_OFFSET value",
           "② 02_PROGRAM → 01_CONTROL → Adjust the 15_CL_CREEP_SPD value"],
          [vi("02_PROGRAM → 01_CONTROL → 16_CL_DEC_OFFSET", "", "① "),
           vi("02_PROGRAM → 01_CONTROL → 15_CL_CREEP_SPD", "", "② ")]),
        g("[Reopen] Deceleration distance offset for close operation",
          "[Mở lại cửa] Bù quãng đường giảm tốc khi cửa đang đóng thì mở lại (reopen).",
          ["02_PROGRAM → 01_CONTROL → Adjust the 18_Re-OP_DEC_OFFSET value"],
          [vi("02_PROGRAM → 01_CONTROL → 18_Re-OP_DEC_OFFSET")]),
        g("[Reopen] Door open distance when reopen operation is SHORT RUN",
          "[Mở lại cửa] Quãng đường mở cửa khi mở lại kiểu chạy ngắn (SHORT RUN).",
          ["02_PROGRAM → 04_FACTORY → Adjust the 23_S_RETURN_ZONE value"],
          [vi("02_PROGRAM → 04_FACTORY → 23_S_RETURN_ZONE")])
    ]

    static func items(cabinet: ElevatorCabinetType, operation: CTCOperation) -> [CTCGuideItem] {
        switch (cabinet, operation) {
        case (.gt, .open): return gtOpen
        case (.gt, .close): return gtClose
        case (.wb, .open): return wbOpen
        case (.wb, .close): return wbClose
        }
    }
}
