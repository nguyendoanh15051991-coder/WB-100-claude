import SwiftUI
import Combine
import CoreBluetooth
import AVFoundation
import ReplayKit

// 3 chế độ chọn Board gọn nhẹ, tự động nhận diện WBVF / WBVF2 / GSP / HRGC
enum SelectedBoardType: String, CaseIterable, Identifiable {
    case wbvf = "WBVF"
    case gsp  = "GSP"
    case hrgc = "HRGC"
    
    var id: String { rawValue }
    
    // Danh sách chỉ số gói 22-byte cần gửi
    var pcbCodeIndices: [Int] {
        switch self {
        case .wbvf: return [0, 2] // Thử WBVF (0) trước, sau 500ms chưa có phản hồi thì gửi tiếp WBVF2 (2)
        case .gsp:  return [1]    // Gửi thẳng GSP / GT (1)
        case .hrgc: return []     // Không cần gửi mã PCB
        }
    }
}

struct HyundaiHHTProtocol {
    static let hm10Service      = CBUUID(string: "FFE0")
    static let hm10Char         = CBUUID(string: "FFE1")
    
    static let bt24AltService   = CBUUID(string: "FFF0")
    static let bt24AltReadChar  = CBUUID(string: "FFF1")
    static let bt24AltWriteChar = CBUUID(string: "FFF2")
    
    // MCU nRF52840 (module riêng): MCU giữ UART với tủ, chỉ gửi khung LCD 84 byte; app gửi sự kiện nhấn/nhả phím
    static let mcuService       = CBUUID(string: "7A1C0001-5B6E-4C3D-9E2A-1F0B8D4C6A01")
    static let mcuLcdChar       = CBUUID(string: "7A1C0002-5B6E-4C3D-9E2A-1F0B8D4C6A01")   // Notify + Read, 84 byte
    static let mcuKeyChar       = CBUUID(string: "7A1C0003-5B6E-4C3D-9E2A-1F0B8D4C6A01")   // Write, 1 byte (0 = nhả)
    static let mcuCtrlChar      = CBUUID(string: "7A1C0004-5B6E-4C3D-9E2A-1F0B8D4C6A01")   // Notify + Write, 20 byte thống kê
    
    // nRF52840 chế độ CẦU NỐI: chỉ chuyển byte UART <-> BLE, app xử lý như HM-10/BT24. STAT = bộ đếm chẩn đoán.
    static let brgService       = CBUUID(string: "7A1C0010-5B6E-4C3D-9E2A-1F0B8D4C6A01")
    static let brgRxChar        = CBUUID(string: "7A1C0011-5B6E-4C3D-9E2A-1F0B8D4C6A01")   // tủ -> app (Notify)
    static let brgTxChar        = CBUUID(string: "7A1C0012-5B6E-4C3D-9E2A-1F0B8D4C6A01")   // app -> tủ (Write)
    static let brgStatChar      = CBUUID(string: "7A1C0013-5B6E-4C3D-9E2A-1F0B8D4C6A01")   // Notify, 20 byte

    static let keyNUL: UInt8 = 0x00
    static let keyESC: UInt8 = 0x01
    static let keyUP:  UInt8 = 0x02
    static let keyDN:  UInt8 = 0x04
    static let keyENT: UInt8 = 0x08
    
    static let lcdRows = 4
    static let lcdCols = 20
    
    static let minHoldSeconds: Double = 0.08
    static let repeatIntervalSeconds: Double = 0.16
    
    static let wbSignalNames: [String: [String]] = [
        "INPUT_1": ["DS",   "MTR",  "MD",   "MU",      "MCS",  "AUTO",  "MC2",   "SA"],
        "INPUT_2": ["PLUM", "PLUH", "PLUL", "ULS",     "BKBS", "BKAC",  "BKAS",  "GS"],
        "INPUT_3": ["DZ",   "DL",   "UL",   "RBL",     "DLS",  "PLDL",  "PLDH",  "PLDM"],
        "INPUT_4": ["CCS",  "UCM",  "THS",  "ELDI",    "EQP",  "EQS",   "RBKI",  "FMR2"],
        "INPUT_5": ["ESCP", "BUF",  "GOV",  "UFL",     "DFL",  "UDC",   "CTOL",  "-"],
        "INPUT_6": ["-",    "-",    "-",    "INV_ERR", "P24V", "PLDH2", "PLUH2", "RDZ"],
        "INPUT_7": ["-",    "-",    "-",    "-",       "INIT", "RUNA",  "BKO",   "ZSP"]
    ]
    
    static let gtSignalNames: [String: [String]] = [
        "INPUT_1": ["BKAC2",  "BKAC1",  "MC3",    "MC2",    "INIT",   "DN",     "UP",     "UDC"],
        "INPUT_2": ["THS",    "EQP",    "EQS",    "MTH",    "BKCS",   "BKBS",   "BKAS",   "P24V"],
        "INPUT_3": ["PLUL2",  "SLD_L",  "FLR_CFM","EEO",    "NOR",    "ELDERR", "ELDI",   "RBKI"],
        "INPUT_4": ["SA",     "GS",     "SA_GEAR","DL",     "UL",     "DZ_L",   "DZ_U",   "SLD_U"],
        "INPUT_5": ["DS",     "BYPS_I", "DSC",    "DZC",    "UDFL",   "GOV",    "BUF",    "ESTOP"],
        "INPUT_6": ["PARK_M", "FMR_M",  "FMR2",   "RBL",    "PIT_DN", "PIT_UP", "PIT_INS","XCCS"],
        "INPUT_7": ["BTS",    "INT2A",  "-",      "-",      "-",      "-",      "-",      "-"],
        "INPUT_8": ["UCM_DET","UCM_TMP","RUNA",   "BKO",    "ZSP",    "DLS",    "ULS",    "INV_ERR"]
    ]
    
    static let wbDescriptions: [String: String] = [
        "DS":      "Rơ-le công tắc cửa tầng — Tín hiệu liên động cửa tầng trên bo SAF",
        "MTR":     "Rơ-le nhiệt động cơ — Kiểm tra trạng thái nhiệt của máy kéo",
        "MD":      "Chạy xuống bằng tay — Tín hiệu chạy xuống trong chế độ kiểm tra",
        "MU":      "Chạy lên bằng tay — Tín hiệu chạy lên trong chế độ kiểm tra",
        "MCS":     "Chế độ kiểm tra trong phòng máy — Tín hiệu xác nhận chế độ kiểm tra phòng máy",
        "AUTO":    "Chế độ tự động — Tín hiệu xác nhận chế độ Auto",
        "MC2":     "Công tắc tơ từ MC2 — Trạng thái hoạt động của công tắc tơ MC2 trong tủ điều khiển",
        "SA":      "Rơ-le an toàn — Trạng thái hoạt động của rơ-le SA trên bo SAF",
        "PLUM":    "Công tắc giảm tốc chiều lên / vị trí giữa — Tín hiệu công tắc giảm tốc ",
        "PLUH":    "Công tắc giảm tốc chiều lên / vị trí cao — Tín hiệu công tắc giảm tốc ",
        "PLUL":    "Công tắc giảm tốc chiều lên / vị trí thấp — Tín hiệu công tắc giảm tốc ",
        "ULS":     "Công tắc giới hạn trên — Tín hiệu công tắc giới hạn hành trình trên",
        "BKBS":    "Công tắc phanh B — Tín hiệu phanh B",
        "BKAC":    "Tiếp điểm từ BKA — Tín hiệu tiếp điểm từ BKA",
        "BKAS":    "Công tắc phanh A — Tín hiệu phanh A",
        "GS":      "Công tắc cửa tầng — Tín hiệu rơ-le cửa tầng trên bo SAF",
        "DZ":      "Vùng cửa tầng — Tín hiệu nhận biết vùng cửa tầng",
        "DL":      "Vùng bằng tầng phía dưới — Tín hiệu vùng bằng tầng phía dưới",
        "UL":      "Vùng bằng tầng phía trên — Tín hiệu vùng bằng tầng phía trên",
        "RBL":     "Giới hạn chạy — Tín hiệu giới hạn chạy",
        "DLS":     "Công tắc giới hạn dưới — Tín hiệu công tắc giới hạn hành trình dưới",
        "PLDL":    "Công tắc giảm tốc chiều xuống / vị trí thấp — Tín hiệu công tắc giảm tốc",
        "PLDH":    "Công tắc giảm tốc chiều xuống / vị trí cao — Tín hiệu công tắc giảm tốc",
        "PLDM":    "Công tắc giảm tốc chiều xuống / vị trí giữa — Tín hiệu công tắc giảm tốc",
        "CCS":     "Công tắc xích bù — Tín hiệu công tắc xích bù",
        "UCM":     "Chuyển động cabin ngoài ý muốn — Tín hiệu đầu vào từ bo UCMP",
        "THS":     "Công tắc nhiệt — Tín hiệu truyền dữ liệu nhiệt khi sử dụng CRT",
        "ELDI":    "Đầu vào thiết bị cứu hộ tự động — Tín hiệu đầu vào ELD",
        "EQP":     "Động đất sóng P — Tín hiệu động đất sóng P",
        "EQS":     "Động đất sóng S — Tín hiệu động đất sóng S",
        "RBKI":    "Đầu vào phanh cáp — Tín hiệu đầu vào phanh cáp",
        "FMR2":    "Rơ-le cứu hỏa 2 — Tín hiệu rơ-le chế độ cứu hỏa số 2",
        "ESCP":    "Công tắc dừng khẩn cấp trong tủ điều khiển — Tín hiệu công tắc dừng khẩn cấp trong tủ điều khiển",
        "BUF":     "Bộ giảm chấn — Tín hiệu bộ giảm chấn hố pit",
        "GOV":     "Bộ khống chế vượt tốc — Tín hiệu bộ khống chế vượt tốc trên phòng máy",
        "UFL":     "Công tắc giới hạn trên cùng — Tín hiệu giới hạn trên cùng",
        "DFL":     "Công tắc giới hạn dưới cùng — Tín hiệu giới hạn dưới cùng",
        "UDC":     "Xác nhận hướng lên / xuống — Tín hiệu xác nhận chiều chạy lên hoặc xuống",
        "CTOL":    "Công tắc giới hạn nóc cabin — Tín hiệu công tắc giới hạn nóc cabin (loại MRL)",
        "INV_ERR": "Lỗi biến tần — Tín hiệu đầu vào báo lỗi biến tần",
        "P24V":    "Tín hiệu đường nguồn P24V",
        "PLDH2":   "Công tắc giảm tốc chiều xuống / vị trí cao 2 — Tín hiệu công tắc giảm tốc",
        "PLUH2":   "Công tắc giảm tốc chiều lên / vị trí cao 2 — Tín hiệu công tắc giảm tốc",
        "RDZ":     "Vùng cửa sau — Tín hiệu nhận biết vùng cửa sau",
        "INIT":    "Khởi tạo truyền động — Xác định việc đo tổng chiều cao giếng thang đã hoàn tất hay chưa",
        "RUNA":    "Tín hiệu RUN_A — Tín hiệu đầu vào RUN",
        "BKO":     "Tín hiệu nhả phanh — Tín hiệu xác nhận phanh đã nhả",
        "ZSP":     "Tín hiệu tốc độ bằng không — Kiểm tra máy kéo đã dừng hay chưa"
    ]
    
    static let gtDescriptions: [String: String] = [
        "BKAC2": "Tiếp điểm từ BKA 2 (DC) — Tín hiệu xác nhận công tắc tơ BKA2 (DC) trong mạch điều khiển",
        "BKAC1": "Tiếp điểm từ BKA 1 (DC) — Tín hiệu xác nhận công tắc tơ BKA1 (DC) trong mạch điều khiển",
        "MC3": "Công tắc tơ từ MC3 — Tín hiệu xác nhận trạng thái công tắc tơ MC3 trong tủ điều khiển",
        "MC2": "Công tắc tơ từ MC2 — Tín hiệu xác nhận trạng thái công tắc tơ MC2 trong tủ điều khiển",
        "INIT": "Công tắc khởi tạo chế độ chạy — Tín hiệu trạng thái bật/tắt của công tắc INIT",
        "DN": "Nút chạy xuống bằng tay — Tín hiệu nút nhấn chạy xuống bằng tay",
        "UP": "Nút chạy lên bằng tay — Tín hiệu nút nhấn chạy lên bằng tay",
        "UDC": "Xác nhận nút nhấn lên/xuống — Tín hiệu xác nhận trạng thái các nút UP và DOWN",
        "THS": "Rơ-le nhiệt phòng máy — Tín hiệu điều khiển quạt khi sử dụng tùy chọn CRT",
        "EQP": "Công tắc động đất sóng P — Tín hiệu đầu vào phát hiện sóng P",
        "EQS": "Công tắc động đất sóng S — Tín hiệu đầu vào phát hiện sóng S",
        "MTH": "Công tắc nhiệt động cơ — Tín hiệu công tắc bảo vệ quá nhiệt động cơ",
        "BKCS": "Công tắc xác nhận phanh C — Tín hiệu xác nhận phanh C đã mở",
        "BKBS": "Công tắc xác nhận phanh B — Tín hiệu xác nhận phanh B đã mở",
        "BKAS": "Công tắc xác nhận phanh A — Tín hiệu xác nhận phanh A đã mở",
        "P24V": "Điện áp dương 24V — Tín hiệu đầu vào của đường nguồn P24V",
        "PLUL2": "Công tắc giảm tốc phía trên — Tín hiệu đầu vào của công tắc giảm tốc PLUL2",
        "SLD_L": "Công tắc giới hạn kiểm tra tốc độ phía dưới — Tín hiệu xác nhận quá trình giảm tốc",
        "FLR_CFM": "Công tắc giới hạn tầng trên cùng và tầng dưới cùng — Tín hiệu xác nhận vị trí tầng trên cùng và tầng dưới cùng",
        "EEO": "Công tắc chạy bằng tay tại phòng máy — Tín hiệu đầu vào chế độ vận hành bằng tay tại phòng máy",
        "NOR": "Công tắc chạy tự động tại phòng máy — Tín hiệu đầu vào chế độ vận hành tự động tại phòng máy",
        "ELDERR": "Tín hiệu lỗi thiết bị cứu hộ khẩn cấp — Tín hiệu đầu vào báo lỗi thiết bị ELD",
        "ELDI": "Thiết bị cứu hộ khẩn cấp — Tín hiệu đầu vào của thiết bị ELD",
        "RBKI": "Công tắc phanh cáp — Tín hiệu đầu vào của công tắc phanh cáp",
        "SA": "Xác nhận đường an toàn — Tín hiệu xác nhận trạng thái mạch an toàn",
        "GS": "Giám sát cửa cabin — Tín hiệu xác nhận cửa cabin đã đóng",
        "SA_GEAR": "Thiết bị an toàn — Tín hiệu kích hoạt thiết bị an toàn",
        "DL": "Cảm biến vùng cửa phía dưới — Tín hiệu cảm biến vùng cửa tầng ở phía dưới",
        "UL": "Cảm biến vùng cửa phía trên — Tín hiệu cảm biến vùng cửa tầng ở phía trên",
        "DZ_L": "Cảm biến vùng cửa DZ_L — Tín hiệu cảm biến vùng cửa tầng ở phía trong",
        "DZ_U": "Cảm biến vùng cửa DZ_U — Tín hiệu cảm biến vùng cửa tầng ở phía ngoài",
        "SLD_U": "Công tắc giới hạn kiểm tra tốc độ phía trên — Tín hiệu xác nhận quá trình giảm tốc",
        "DS": "Giám sát cửa tầng — Tín hiệu xác nhận trạng thái liên động cửa tầng",
        "BYPS_I": "Đầu vào BYPASS — Tín hiệu đầu vào của chế độ vận hành bỏ qua",
        "DSC": "Xác nhận công tắc cửa — Tín hiệu phát hiện tiếp điểm DS1 và DS2 bị dính",
        "DZC": "Xác nhận vùng cửa — Tín hiệu phát hiện tiếp điểm cảm biến tầng DZ_U (X1) và DZ_L (X2) bị dính",
        "UDFL": "Công tắc giới hạn cuối hành trình lên/xuống — Tín hiệu giới hạn cuối hành trình theo chiều lên và chiều xuống",
        "GOV": "Thiết bị khống chế vượt tốc (GOVERNOR) — Tín hiệu kích hoạt thiết bị khống chế vượt tốc",
        "BUF": "Thiết bị giảm chấn (BUFFER) — Tín hiệu kích hoạt thiết bị giảm chấn",
        "ESTOP": "Công tắc dừng khẩn cấp trong tủ điều khiển — Tín hiệu kích hoạt công tắc dừng khẩn cấp E-Stop tại phòng máy",
        "PARK_M": "Chế độ PARKING (đỗ thang) — Tín hiệu đầu vào chế độ đỗ thang theo mã GB",
        "FMR_M": "Chế độ FIRE MAN RETURN — Tín hiệu gọi thang về tầng cứu hỏa theo mã GB",
        "FMR2": "Chế độ FIRE MAN RETURN 2 — Tín hiệu đầu vào chế độ vận hành dành cho lính cứu hỏa theo mã GB",
        "RBL": "Chế độ RUN BY LIMIT — Tín hiệu đầu vào chế độ chạy theo giới hạn",
        "PIT_DN": "Nút PIT DOWN — Tín hiệu nút nhấn DOWN tại hộp điều khiển trong hố PIT",
        "PIT_UP": "Nút PIT UP — Tín hiệu nút nhấn UP tại hộp điều khiển trong hố PIT",
        "PIT_INS": "Công tắc PIT INS — Tín hiệu công tắc kiểm tra (Inspection) tại hộp điều khiển trong hố PIT",
        "CCS": "Công tắc giới hạn xích bù — Công tắc phát hiện tình trạng chùng xích bù/cáp bù",
        "BTS": "Công tắc giới hạn độ căng dây đai — Tín hiệu đầu vào phát hiện dây đai bị chùng hoặc đứt",
        "INT2A": "Tiếp điểm liên động cửa tầng dưới cùng (tầng tuyệt đối số 1) — Tín hiệu xác nhận trạng thái tiếp điểm công tắc khóa cửa tầng dưới cùng",
        "UCM_DET": "Tín hiệu chuyển động cabin ngoài ý muốn — Tín hiệu phát hiện chuyển động cabin ngoài ý muốn (UCM)",
        "UCM_TMP": "Tín hiệu dự phòng phát hiện chuyển động cabin ngoài ý muốn — Tín hiệu dự phòng cho chức năng phát hiện UCM",
        "RUNA": "Tín hiệu RUNA — Tín hiệu RUNA được gửi từ biến tần",
        "BKO": "Tín hiệu BKO — Tín hiệu BKO được gửi từ biến tần",
        "ZSP": "Tín hiệu tốc độ bằng không (Zero Speed) — Tín hiệu xác nhận tốc độ bằng không được gửi từ biến tần",
        "DLS": "Công tắc giới hạn hành trình xuống — Tín hiệu phát hiện trạng thái công tắc giới hạn DLS",
        "ULS": "Công tắc giới hạn hành trình lên — Tín hiệu phát hiện trạng thái công tắc giới hạn ULS",
        "INV_ERR": "LỖI BIẾN TẦN — Tín hiệu đầu vào báo lỗi từ biến tần"
    ]
    static let wbDescriptionsEN: [String: String] = [
        "DS":      "Door Switch (Hatch door) relay — Interlock signal is correct or not in the SAF board",
        "MTR":     "Motor Thermal Relay — Check the thermal of Traction Machine",
        "MD":      "Manual Down — In case of Inspection mode, Down signal",
        "MU":      "Manual Up — In case of Inspection mode, Up signal",
        "MCS":     "Machine Room Inspection Mode — In case of machine room inspection mode",
        "AUTO":    "Auto Mode — In case of Auto mode",
        "MC2":     "Magnetic Contactor 2 — Operation MC2 (Magnetic contactor) in the C/P",
        "SA":      "Safety Relay — Operation SA relay in the SAF board",
        "PLUM":    "Compulsion decelerate switch - Up / Middle position — Compulsion decelerate switch signal",
        "PLUH":    "Compulsion decelerate switch - Up / High position — Compulsion decelerate switch signal",
        "PLUL":    "Compulsion decelerate switch - Up / Low position — Compulsion decelerate switch signal",
        "ULS":     "Up Limit Switch — Up limit switch input signal",
        "BKBS":    "Brake B Switch — B Brake input signal",
        "BKAC":    "BKA Magnetic Contact — BKA magnetic contact signal",
        "BKAS":    "Brake A Switch — A Brake input signal",
        "GS":      "Gate Switch — Gate relay input signal in the SAF board",
        "DZ":      "Door Zone — Door zone sensing input signal",
        "DL":      "Down Landing Area — Down landing area input signal",
        "UL":      "Up Landing Area — Up landing area input signal",
        "RBL":     "Run By Limit — Run by limit input signal",
        "DLS":     "Down Limit Switch — Down limit switch input signal",
        "PLDL":    "Compulsion decelerate switch - Down / Low position — Compulsion decelerate switch signal",
        "PLDH":    "Compulsion decelerate switch - Down / High position — Compulsion decelerate switch signal",
        "PLDM":    "Compulsion decelerate switch - Down / Middle position — Compulsion decelerate switch signal",
        "CCS":     "Compensate Chain Switch — Compensate chain switch input signal",
        "UCM":     "Unintended Car Movement — UCMP Board input signal",
        "THS":     "Thermal Switch — When it uses CRT, through this signal can thermal data.",
        "ELDI":    "Emergency Landing Device Input — ELD input signal",
        "EQP":     "Earthquake P-wave — Earthquake P-wave input signal",
        "EQS":     "Earthquake S-wave — Earthquake S-wave input signal",
        "RBKI":    "Rope Brake Input — Rope brake input signal",
        "FMR2":    "Fire Man Relay 2 — Fireman-2 relay input signal",
        "ESCP":    "Emergency Stop switch in Control Panel — E-STOP Switch signal in Control Panel",
        "BUF":     "Buffer — Buffer signal",
        "GOV":     "Governor — Governor signal",
        "UFL":     "Up Final Limit Switch — Up final limit signal",
        "DFL":     "Down Final Limit Switch — Down final limit signal",
        "UDC":     "Up Down Confirm — Up, Down direction confirm signal",
        "CTOL":    "Car Top Limit Switch — Car top limit switch signal (MRL type)",
        "INV_ERR": "Inverter Error — Inverter error input signal",
        "P24V":    "P24V line input signal",
        "PLDH2":   "Compulsion decelerate switch - Down / High-2 position — Compulsion decelerate switch signal",
        "PLUH2":   "Compulsion decelerate switch - Up / High-2 position — Compulsion decelerate switch signal",
        "RDZ":     "Rear Door Zone — Rear direction door zone sensing signal",
        "INIT":    "Initial Drive — Judging if overall height measurement is completed",
        "RUNA":    "RUN_A — RUN signal input signal",
        "BKO":     "Brake Out Signal — Brake out input signal",
        "ZSP":     "Zero Speed Signal — Zero speed signal checking whether T/M is stop state or not."
    ]
    static let gtDescriptionsEN: [String: String] = [
        "BKAC2": "BKA magnetic Contact 2 (DC) — BKA2 Magnetic Contactor2 Confirm Signal(DC)",
        "BKAC1": "BKA magnetic Contact 1 (DC) — BKA1 Magnetic Contactor1 Confirm Signal(DC)",
        "MC3": "Magnetic Contactor 3 — Control Panel MC3 Magnetic Contactor Confirm Signal",
        "MC2": "Magnetic Contactor 2 — Control Panel MC2 Magnetic Contactor Confirm Signal",
        "INIT": "Initial Drive Switch — Init Switch On/Off Signal",
        "DN": "Manual Down Button — Manual Drive Down Button Signal",
        "UP": "Manual Up Button — Manual Drive Up Button Signal",
        "UDC": "Up Down Button Confirm — UP, Down Button Confirm Signal",
        "THS": "Machine Room Thermal Relay — Fan Control Signal(When CRT Option Is Used)",
        "EQP": "Earthquake P-wave switch — P-wave Input Signal",
        "EQS": "Earthquake S-wave switch — S-wave Input Signal",
        "MTH": "Motor Thermal switch — Motor Thermal Switch Signal",
        "BKCS": "Brake C switch — C Brake Open Confirm Signal",
        "BKBS": "Brake B switch — B Brake Open Confirm Signal",
        "BKAS": "Brake A switch — A Brake Open Confirm Signal",
        "P24V": "Positive 24 Voltage — P24V Line Input Signal",
        "PLUL2": "Forced Deceleration Switch (Top Side) — PLUL2 Forced Deceleration Switch Input Signal",
        "SLD_L": "LIMIT SWITCH (Bottom Side Speed Sensing) — Deceleration Verification Switch Input Signal",
        "FLR_CFM": "LIMIT SWITCH (Top and Bottom Floor) — Top and Bottom Floor Verification Switch Input Signal",
        "EEO": "Machine Room Manual Drive Switch — Machine Room Manual Drive Input Signal",
        "NOR": "Machine Room Auto Drive Switch — Machine Room Auto Drive Input Signal",
        "ELDERR": "Emergency Landing Device Error Signal — ELD Error Input Signal",
        "ELDI": "Emergency Landing Device — ELD Input Signal",
        "RBKI": "Rope Brake Switch — Rope Brake Input Signal",
        "SA": "SAFETY Line Confirm — Safety Line Confirm Signal",
        "GS": "Monitoring Car Door — Car Door Closed Confirmation Signal",
        "SA_GEAR": "SAFT Device — Safety Device Activation Signal",
        "DL": "Down Door Zone Sensor — Down Landing Sensor Door Zone Signal",
        "UL": "Up Door Zone Sensor — Up Landing Sensor Door Zone Signal",
        "DZ_L": "Door Zone Sensor_L — Landing Sensor Door Zone Signal (Inner Side)",
        "DZ_U": "Door Zone Sensor_U — Landing Sensor Door Zone Signal (Outer Side)",
        "SLD_U": "LIMIT SWITCH (Top Side Speed Sensing) — Deceleration Verification Switch Input Signal",
        "DS": "Monitoring Hall Door — Hall Door Interlock Confirmation Signal",
        "BYPS_I": "BYPASS_INPUT — Bypass Operation Input Signal",
        "DSC": "DOOR SWITCH CONFIRM — DS1, DS2 Weld Detection Signal",
        "DZC": "DOOR ZONE CONFIRM — Landing Sensor DZ_U (X1), DZ_L (X2) Weld Detection Signal",
        "UDFL": "Up/Down Final Limit Switch — Up/Down Final Limit Signal",
        "GOV": "GOVERNOR Device — Governor Activation Signal",
        "BUF": "BUFFER Device — Buffer Activation Signal",
        "ESTOP": "Emergency Stop Switch in Control Panel — Machine Room E-Stop Switch Activation Signal",
        "PARK_M": "PARKING — Parking Operation Input Signal (GB Code)",
        "FMR_M": "FIRE MAN RETURN — Fire Recall Input Signal (GB Code)",
        "FMR2": "FIRE MAN RETURN 2 — Firefighter Operation Input Signal (GB Code)",
        "RBL": "RUN BY LIMIT — Run-by-Limit Input Signal",
        "PIT_DN": "PIT DOWN — PIT Station DOWN Button Signal",
        "PIT_UP": "PIT UP — PIT Station UP Button Signal",
        "PIT_INS": "PIT INS — PIT Station Inspection Switch Signal",
        "CCS": "LIMIT SWITCH (COMPEN CHAIN) — Compensation Rope Slack Detection Switch",
        "BTS": "LIMIT SWITCH (BELT TENSION) — Belt Tension (Breakage) Detection Switch Input Signal",
        "INT2A": "Bottom Floor (Absolute Floor 1) Interlock Switch Contact Confirmation Signal",
        "UCM_DET": "Unintended Car Movement Signal — UCM Detection Signal",
        "UCM_TMP": "Unintended Car Movement Signal — UCM Detection Backup Signal",
        "RUNA": "RUNA Signal — RUNA Signal From Inverter",
        "BKO": "BKO Signal — BKO Signal From Inverter",
        "ZSP": "Zero Speed Signal — Zero Speed Signal From Inverter",
        "DLS": "DOWN LIMIT SWITCH — DLS Limit Switch Detection Signal",
        "ULS": "UP LIMIT SWITCH — ULS Limit Switch Detection Signal",
        "INV_ERR": "INVERTER ERROR — Inverter Error Input Signal"
    ]
    static func description(for name: String, cabinetType: ElevatorCabinetType, language: AppLanguage = .vi) -> String {
        if language == .en {
            switch cabinetType {
            case .wb:
                return wbDescriptionsEN[name] ?? (name + " — GPIO input signal (WB cabinet).")
            case .gt:
                return gtDescriptionsEN[name] ?? (name + " — GPIO input signal (GT cabinet).")
            }
        }
        switch cabinetType {
        case .wb:
            return wbDescriptions[name] ?? (name + " — Tín hiệu đầu vào GPIO (tủ WB).")
        case .gt:
            return gtDescriptions[name] ?? (name + " — Tín hiệu đầu vào GPIO (tủ GT).")
        }
    }
    static func signalNames(for type: ElevatorCabinetType) -> [String: [String]] {
        switch type {
        case .wb: return wbSignalNames
        case .gt: return gtSignalNames
        }
    }
    static let positionTable: [UInt8] = {
        var table: [UInt8] = []
        // Hàng 0 (0..<20): 0x80...0x93 -> byte & 0x7F = 0x00...0x13
        for i in 0..<20 { table.append(UInt8(0x00 + i)) }
        // Hàng 1 (20..<40): 0xC0...0xD3 -> byte & 0x7F = 0x40...0x53
        for i in 0..<20 { table.append(UInt8(0x40 + i)) }
        // Hàng 2 (40..<60): 0x94...0xA7 -> byte & 0x7F = 0x14...0x27
        for i in 0..<20 { table.append(UInt8(0x14 + i)) }
        // Hàng 3 (60..<80): 0xD4...0xE7 -> byte & 0x7F = 0x54...0x67
        for i in 0..<20 { table.append(UInt8(0x54 + i)) }
        return table
    }()

    static func lcdCellIndex(forAddressByte byte: UInt8) -> Int? {
        guard (byte & 0x80) == 0x80 else { return nil }
        let posValue = byte & 0x7F
        return positionTable.firstIndex(of: posValue)
    }
    static let flagSymbols: Set = [
        Character("\u{E007}"),
        Character("\u{E006}"),
        Character("\u{E005}"),
        Character("\u{E004}"),
        Character("\u{E003}")
    ]
    static func decodeHHTByte(_ byte: UInt8) -> Character {
        switch byte {
        case 1:   return Character("▲")
        case 2:   return Character("▼")
        case 3:   return Character("\u{E003}")
        case 4:   return Character("\u{E004}")
        case 5:   return Character("\u{E005}")
        case 6:   return Character("\u{E006}")
        case 7:   return Character("\u{E007}")
        case 126: return Character("→")
        case 127: return Character("←")
        case 32...125:
            return Character(UnicodeScalar(byte))
        default:
            return Character(" ")
        }
    }
    // MARK: - Hyundai Official Session Security (Ported 100% from libLegacy_Session.so)
    static let sessionCrcTable: [UInt16] = [
        0, 49345, 49537, 320, 49921, 960, 640, 49729,
        50689, 1728, 1920, 51009, 1280, 50625, 50305, 1088,
        52225, 3264, 3456, 52545, 3840, 53185, 52865, 3648,
        2560, 51905, 52097, 2880, 51457, 2496, 2176, 51265,
        55297, 6336, 6528, 55617, 6912, 56257, 55937, 6720,
        7680, 57025, 57217, 8000, 56577, 7616, 7296, 56385,
        5120, 54465, 54657, 5440, 55041, 6080, 5760, 54849,
        53761, 4800, 4992, 54081, 4352, 53697, 53377, 4160,
        61441, 12480, 12672, 61761, 13056, 62401, 62081, 12864,
        13824, 63169, 63361, 14144, 62721, 13760, 13440, 62529,
        15360, 64705, 64897, 15680, 65281, 16320, 16000, 65089,
        64001, 15040, 15232, 64321, 14592, 63937, 63617, 14400,
        10240, 59585, 59777, 10560, 60161, 11200, 10880, 59969,
        60929, 11968, 12160, 61249, 11520, 60865, 60545, 11328,
        58369, 9408, 9600, 58689, 9984, 59329, 59009, 9792,
        8704, 58049, 58241, 9024, 57601, 8640, 8320, 57409,
        40961, 24768, 24960, 41281, 25344, 41921, 41601, 25152,
        26112, 42689, 42881, 26432, 42241, 26048, 25728, 42049,
        27648, 44225, 44417, 27968, 44801, 28608, 28288, 44609,
        43521, 27328, 27520, 43841, 26880, 43457, 43137, 26688,
        30720, 47297, 47489, 31040, 47873, 31680, 31360, 47681,
        48641, 32448, 32640, 48961, 32000, 48577, 48257, 31808,
        46081, 29888, 30080, 46401, 30464, 47041, 46721, 30272,
        29184, 45761, 45953, 29504, 45313, 29120, 28800, 45121,
        20480, 37057, 37249, 20800, 37633, 21440, 21120, 37441,
        38401, 22208, 22400, 38721, 21760, 38337, 38017, 21568,
        39937, 23744, 23936, 40257, 24320, 40897, 40577, 24128,
        23040, 39617, 39809, 23360, 39169, 22976, 22656, 38977,
        34817, 18624, 18816, 35137, 19200, 35777, 35457, 19008,
        19968, 36545, 36737, 20288, 36097, 19904, 19584, 35905,
        17408, 33985, 34177, 17728, 34561, 18368, 18048, 34369,
        33281, 17088, 17280, 33601, 16640, 33217, 32897, 16448
    ]
    static func makeSeed(_ b0: UInt8, _ b1: UInt8) -> (UInt8, UInt8) {
        let idx1 = Int(~b0)
        let v2 = Int(sessionCrcTable[idx1]) ^ 0xFF
        let idx2 = (v2 ^ Int(b1)) & 0xFF
        let v3 = Int(sessionCrcTable[idx2]) ^ (v2 >> 8)
        let highByte = UInt8((v3 >> 8) & 0xFF)
        let lowByte = UInt8(v3 & 0xFF)
        return (highByte, lowByte)
    }
    static func makeSession() -> Data {
        while true {
            let r0 = UInt8.random(in: 0x20...0xFF)
            let r1 = UInt8.random(in: 0x20...0xFF)
            let r2 = UInt8.random(in: 0x20...0xFF)
            let r3 = UInt8.random(in: 0x20...0xFF)
            let s1 = makeSeed(r0, r1)
            let s2 = makeSeed(r2, r3)
            if s1.0 >= 0x20 && s1.1 >= 0x20 && s2.0 >= 0x20 && s2.1 >= 0x20 {
                return Data([r0, r1, s1.0, s1.1, r2, r3, s2.0, s2.1])
            }
        }
    }
    static func verifySession(_ data: Data) -> Bool {
        let bytes = Array(data)
        guard bytes.count >= 8 else { return false }
        for offset in 0...(bytes.count - 8) {
            let s1 = makeSeed(bytes[offset], bytes[offset + 1])
            let s2 = makeSeed(bytes[offset + 4], bytes[offset + 5])
            if bytes[offset + 2] == s1.0 &&
               bytes[offset + 3] == s1.1 &&
               bytes[offset + 6] == s2.0 &&
               bytes[offset + 7] == s2.1 {
                return true
            }
        }
        return false
    }
    static let pcbHandshakeCodes: [String] = [
        "WBHHTWBSMARTHHT00012",   // WBVF
        "GTHHT000000000000012",   // GSP / GT
        "WBHHTWBSMARTHHT00112"    // WBVF2
    ]
    static func pcbHandshakePacket(index: Int) -> Data {
        guard pcbHandshakeCodes.indices.contains(index) else { return Data() }
        var packet = Data(pcbHandshakeCodes[index].utf8)
        packet.append(contentsOf: [0x01, 0x00])
        return packet
    }
}
