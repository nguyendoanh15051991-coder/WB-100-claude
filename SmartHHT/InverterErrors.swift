import SwiftUI

// MARK: - MÃ LỖI BIẾN TẦN (WBVF & GT GTLX/SS INVERTER — 2. MONITOR / 1.3 ERROR)

struct InverterErrorDetail: Identifiable, Equatable {
    let id: String
    let name: String            // tên như trong tài liệu, ví dụ "OC FAULT"
    let lcdAliases: [String]    // tên rút gọn hiện trên LCD, ví dụ "FR ERR"
    let descriptionVI: String
    let descriptionEN: String
    let checkVI: String
    let checkEN: String

    func description(_ lang: AppLanguage) -> String { lang == .vi ? descriptionVI : descriptionEN }
    func checkPoints(_ lang: AppLanguage) -> String { lang == .vi ? checkVI : checkEN }
}

enum InverterErrorDatabase {
    // Khối kiểm tra encoder dùng chung cho nhiều lỗi (WB)
    private static let encEN = """
     ✓ Check encoder power
       - Synchronous motor: 5V
       - Induction motor: 15V)
       and encoder signal.
     ✓ If the setting of initial angle is wrong, Over current can be occurred.
     ✓ In case of Induction motor, need to check wiring of the encoder.
    """
    private static let encVI = """
     ✓ Kiểm tra nguồn cấp encoder
       - Động cơ đồng bộ (Synchronous): 5V
       - Động cơ không đồng bộ (Induction): 15V
       và tín hiệu encoder.
     ✓ Cài đặt góc từ ban đầu (initial angle) sai có thể gây quá dòng.
     ✓ Với động cơ không đồng bộ, cần kiểm tra đấu dây encoder.
    """
    private static let encPowerEN = """
     ✓ Check encoder power
       - Synchronous motor: 5V
       - Induction motor: 15V)
       and encoder signal.
     ✓ In case of Induction motor, need to check wiring of the encoder.
    """
    private static let encPowerVI = """
     ✓ Kiểm tra nguồn cấp encoder
       - Động cơ đồng bộ (Synchronous): 5V
       - Động cơ không đồng bộ (Induction): 15V
       và tín hiệu encoder.
     ✓ Với động cơ không đồng bộ, cần kiểm tra đấu dây encoder.
    """
    private static let dcLinkEN = """
     ✓ [MONITOR] – [DC LINK VOLT]
     ✓ Measure P, BK on terminal block to check DC voltages
       If both values are different as ±10V, adjust DC LINK SCALE
     ✓ [FACTORY] – [DC LINK SCALE]
    """
    private static let dcLinkVI = """
     ✓ [MONITOR] – [DC LINK VOLT]
     ✓ Đo điện áp DC giữa hai cực P, BK trên cầu đấu
       Nếu hai giá trị lệch nhau quá ±10V thì chỉnh DC LINK SCALE
     ✓ [FACTORY] – [DC LINK SCALE]
    """
    private static let angleEN = """
    1. Check the encoder power and signal
    \(encEN)
    2. Set the initial angle so that BASIC → ROTOR POSITION value to be ±1V or less during the manual operation.
     By Changing the U-angle value, make sure to set under ±1V ROTOR POS value.
     [When change the u-angle value, please change by 0.03. → please press reset button → check the ROTOR POS value.]
     Menu: 3. MOTOR / 4. FACTORY → 11. U-ANGLE (2.14) → ROTOR POS : 0.7V
    """
    private static let angleVI = """
    1. Kiểm tra nguồn và tín hiệu encoder
    \(encVI)
    2. Chỉnh góc từ ban đầu sao cho giá trị BASIC → ROTOR POSITION đạt ±1V trở xuống khi chạy tay (manual).
     Thay đổi giá trị U-ANGLE để ROTOR POS nhỏ hơn ±1V.
     [Mỗi lần chỉnh U-ANGLE thay đổi 0.03 → nhấn nút reset → kiểm tra lại giá trị ROTOR POS.]
     Menu: 3. MOTOR / 4. FACTORY → 11. U-ANGLE (2.14) → ROTOR POS : 0.7V
    """
    private static let outputEN = """
    1. Check the inverter output and motor connection.
     ✓ Check whether the U,V,W line is interchanged or not.
    2. Check if inverter output contactor(MC2) is properly working. Refer to COL.1, 3, 5, 9 in electric diagram.
     2-1. Check the COL. 1 section in MC2 operation.
     2-2. Check the COL. 3 section in MC2 operation.
     2-3. Check the COL. 5 section in MC2 operation.
     2-4. Check the COL. 9 section in MC2 operation.
    3. Check the IGBT status in the gate board.
     ✓ Select Diode checking mode. Check Whether IGBT is broken or not.
       <multimeter display> 0.70V: Normal / 0L: Abnormal
    """
    private static let outputVI = """
    1. Kiểm tra đầu ra biến tần và dây nối động cơ.
     ✓ Kiểm tra các dây U, V, W có bị đấu đảo (lẫn pha) không.
    2. Kiểm tra khởi động từ đầu ra biến tần (MC2) có hoạt động đúng không. Xem COL.1, 3, 5, 9 trên sơ đồ điện.
     2-1. Kiểm tra phần COL.1 khi MC2 tác động.
     2-2. Kiểm tra phần COL.3 khi MC2 tác động.
     2-3. Kiểm tra phần COL.5 khi MC2 tác động.
     2-4. Kiểm tra phần COL.9 khi MC2 tác động.
    3. Kiểm tra tình trạng IGBT trên bo kích (Gate board).
     ✓ Để đồng hồ ở thang đo diode, kiểm tra IGBT có bị hỏng không.
       Đồng hồ hiện 0.70V: bình thường / 0L: hỏng
    """

    // Bảng gốc WB (giữ nguyên)
    static let all: [InverterErrorDetail] = [
        InverterErrorDetail(
            id: "OCFAULT", name: "OC FAULT", lcdAliases: [],
            descriptionVI: "Quá dòng tại cảm biến dòng của biến tần.",
            descriptionEN: "Over current occurred to the inverter current sensor.",
            checkVI: """
            1. Kiểm tra công suất biến tần và cài đặt động cơ có đúng không.
             ✓ Công suất biến tần > công suất động cơ
             (Xem 1. INVERTER SEL và 1. MOTOR CAPACIT trên HHT)
            2. Kiểm tra điện trở đo dòng (sensing resistor) R27, R30, R33 trên bo mạch chính có đúng với công suất biến tần không.
             3.9kW: 60Ω | 5.5~7.5kW: 30Ω | 11kW: 20Ω
             15kW: 30Ω | 22kW: 20Ω | 30kW: 15Ω
            3. Encoder bị lỗi cũng có thể gây OC FAULT.
            \(encVI)
            4. Kiểm tra phanh có hoạt động bình thường không.
            """,
            checkEN: """
            1. Check whether inverter capacity and motor setting are correct.
             ✓ Inverter > Motor Capacity
             (Check the capacity of Inverter and Motor: 1. INVERTER SEL / 1. MOTOR CAPACIT)
            2. Check whether main board's sensing resistors (R27, R30, and R33) are matched as inverter capacity.
             3.9kW: 60Ω | 5.5~7.5kW: 30Ω | 11kW: 20Ω
             15kW: 30Ω | 22kW: 20Ω | 30kW: 15Ω
            3. If there is a problem in the encoder, OC FAULT can be occurred.
            \(encEN)
            4. Check whether the brakes are work properly.
            """),
        InverterErrorDetail(
            id: "OVFAULT", name: "OV FAULT", lcdAliases: [],
            descriptionVI: "Quá áp DC Link (800V). Kiểm tra nguồn điện vào 3 pha. Nếu điện áp vào từ 560V trở lên sẽ báo lỗi quá áp.",
            descriptionEN: "DC Link over-voltage (800V) occurred. Check 3-phsae input power. If input voltage is 560V or higher, over-voltage error occurs",
            checkVI: """
            1. Đo điện áp DC Link thực tế và chỉnh DC LINK SCALE để giá trị thực tế bằng giá trị DC Link hiện trên HHT.
            \(dcLinkVI)
            2. Nếu OV FAULT xảy ra khi thang chạy tái sinh (hãm tái sinh), dùng đồng hồ đo kiểm tra điện trở hãm có bình thường không.
             ✓ Thông số điện trở hãm khác nhau tuỳ công suất biến tần và tốc độ thang.
             ✓ Cần so sánh giá trị ohm đo thực tế với giá trị định mức ghi trên điện trở.
             * Nếu điện trở hãm bình thường thì lỗi do mạch kích IGBT (IGBT Gating): thay bo mạch chính hoặc thay biến tần.
            3. Với biến tần loại tái sinh năng lượng, nếu mất nguồn khi thang đang chạy có thể báo lỗi quá áp.
            """,
            checkEN: """
            1. Check actual DC Link voltage and adjust DC Link Scale to make same both actual value and DC Link on HHT.
            \(dcLinkEN)
            2. If OV FAULT occurs during the regeneration operation, measure with tester to check braking resistor is normal.
             ✓ Braking resistor's Spec is different according to Inverter capacity and Elevator speed.
             ✓ Need to check actual ohm and rated ohm on the resistor.
             * If braking resistor is normal, it is the defect of IGBT Gating, so replace main board or replace inverter.
            3. In regenerative type inverter, if power is blocked during running of the elevator, over- voltage error may occur.
            """),
        InverterErrorDetail(
            id: "UVFAULT", name: "UV FAULT", lcdAliases: [],
            descriptionVI: "Điện áp DC Link giảm dưới 400V, phần mềm báo lỗi thấp áp.",
            descriptionEN: "DC Link voltage is dropped under 400V and software error occurred.",
            checkVI: """
            1. Kiểm tra nguồn điện vào 3 pha. Nếu điện áp vào giảm dưới 280V sẽ báo UV FAULT.
            2. Đo điện áp DC Link thực tế và chỉnh DC LINK SCALE để giá trị thực tế bằng giá trị DC Link hiện trên HHT.
            \(dcLinkVI)
            3. Kiểm tra cầu chì (Fuse) bên trong tủ biến tần có bị đứt không.
            """,
            checkEN: """
            1. Check 3-phase input power. If input voltage is dropped under 280V, UV FAULT occurs.
            2. Check actual DC Link voltage and adjust DC Link Scale to make same both actual value and DC Link on HHT.
            \(dcLinkEN)
            3. Check whether there is Fuse disconnection or not.
            """),
        InverterErrorDetail(
            id: "INVOVLOAD", name: "INV OV LOAD", lcdAliases: [],
            descriptionVI: "Dòng quá tải đi vào biến tần gây lỗi. Ngưỡng dòng quá tải định mức như bên dưới.",
            descriptionEN: "Overload current is input to inverter to cause the error. The rated overload current is as follows.",
            checkVI: """
            1. Kiểm tra công suất biến tần và cài đặt động cơ trên HHT.
             ✓ Công suất biến tần > công suất động cơ
            2. Khi thang chạy, dòng động cơ phải thấp hơn dòng định mức. Nếu cao hơn dòng định mức, kiểm tra cân bằng tải (đối trọng).
             Điều kiện báo quá tải (dòng quá tải – thời gian phát hiện):
             - Từ 200% dòng định mức trở lên – 10 giây
             - 150%~200% dòng định mức – 20 giây
             - 120%~150% dòng định mức – 30 giây
             ✓ Kiểm tra cân bằng ở 50% tải
            3. Với động cơ đồng bộ, cài đặt góc từ ban đầu sai có thể gây quá dòng dẫn đến lỗi quá tải.
             Với động cơ không đồng bộ, kiểm tra đấu dây encoder có bình thường không.
            """,
            checkEN: """
            1. Check inverter capacity and motor setting on HHT.
             ✓ Inverter > Motor Capacity
            2. During the running, the motor current should be lower than the rated current. If it is higher than the rated current, check elevator balance.
             Condition for Overload current (Overload Current – Detect Time):
             - 200% of the rated current or higher – 10 Sec.
             - 150%~200% of the rated current – 20 Sec.
             - 120%~150% of the rated current – 30 Sec.
             ✓ Balance check: 50% Load
            3. For Synchronous motor, if the initial angle setting is incorrect, over-current may cause overload error.
             For Induction motor, check if the encoder wiring is normal.
            """),
        InverterErrorDetail(
            id: "OVERSPEED", name: "OVER SPEED", lcdAliases: [],
            descriptionVI: "Động cơ chạy bằng hoặc vượt giá trị cài đặt thì báo lỗi. Ngưỡng quá tốc mặc định là 120% tốc độ định mức, có thể thay đổi tại FACTORY → OS LEVEL.",
            descriptionEN: "If the motor operates at the set value or higher, an error occurs. Over-speed setting value is set to 120% of the rated speed, and it can be changed in FACTORY OS LEVEL",
            checkVI: """
            1. So sánh thông số trên tủ biến tần với menu trên HHT.
             ✓ Công suất biến tần > công suất động cơ
             (Kiểm tra công suất biến tần và động cơ tại 1. INVERTER SEL)
            """,
            checkEN: """
            1. Compare between the inverter stack with HHT menu.
             ✓ Inverter > Motor Capacity
             (Check the capacity of Inverter and Motor: 1. INVERTER SEL)
            """),
        InverterErrorDetail(
            id: "VERSIONERR", name: "VERSION ERR", lcdAliases: [],
            descriptionVI: "Do chưa khởi tạo lại biến tần sau khi cập nhật phần mềm bo mạch chính biến tần hoặc thay bo mạch chính mới. Khởi tạo tại FACTORY → INIT EEPROM. Ghi lại dữ liệu biến tần trước khi khởi tạo.",
            descriptionEN: "It is caused by not initializing the inverter when the inverter main board is updated or it is replaced with a new main board. Initialize in FACTORY INIT EEPROM. Memorize the inverter data before the initialization.",
            checkVI: """
            1. Kiểm tra EEPROM VERSION, so sánh phiên bản cập nhật với phiên bản gốc.
            2. Thực hiện menu INIT EEPROM rồi kiểm tra lại.
             Menu: 01 INVERTER MENU → 04 FACTORY → 46. EEPROM VERSION (V1.44)
             → 47. INIT EEPROM: OFF → nhấn UP → ON
            """,
            checkEN: """
            1. Check the EEPROM VERSION and then compare between update version and original version.
            2. Implement INIT EEPROM menu, and then check again.
             Menu: 01 INVERTER MENU → 04 FACTORY → 46. EEPROM VERSION (V1.44)
             → 47. INIT EEPROM: OFF → UP → ON
            """),
        InverterErrorDetail(
            id: "SPDDISAGR", name: "SPD DISAGR", lcdAliases: [],
            descriptionVI: "Lỗi do sai lệch giữa tốc độ đặt và tốc độ thực tế của động cơ. Ngưỡng sai lệch có thể thay đổi tại INTERFACE → SPD WID.",
            descriptionEN: "It is an error caused by the deviation between the reference speed and the actual speed of the motor and it can be changed in INTERFACE SPD WID",
            checkVI: """
            1. Kiểm tra công suất biến tần và cài đặt động cơ.
             ✓ So sánh dữ liệu trên HHT với nhãn thông số (name tag) của biến tần.
               Inverter menu → 2. Program → 4. Factory: 01 INVERTER CAPACIT, 02 MOTOR TYPE, 05 INPUT VOLTAGE
            2. Kiểm tra dây nối giữa biến tần và động cơ.
             Kiểm tra các bu lông U, V, W đã siết chặt chưa. Kiểm tra cáp encoder có đi tách xa dây động lực không.
            3. Khi khởi động, dòng động cơ phải nhỏ hơn dòng định mức. Nếu lớn hơn, kiểm tra cân bằng tải (đối trọng).
             ✓ Xem trang 5, 6: phần kiểm tra INV. CURRENT và xung hành trình (Road pulse).
            4. Kiểm tra bu lông bắt encoder đã siết chặt chưa.
             ✓ Chốt (key) encoder có thể lỏng do rung hoặc dừng đột ngột → siết chặt bu lông encoder (3 mm).
            """,
            checkEN: """
            1. Check the inverter capacity and motor setting
             ✓ Compare between HHT data and inverter name tag.
               Inverter menu → 2. Program → 4. Factory: 01 INVERTER CAPACIT, 02 MOTOR TYPE, 05 INPUT VOLTAGE
            2. Check the inverter and motor connection.
             Please check whether U, V, W bolt are fasten fully or not. Also check whether encoder cable made spacing from power line.
            3. During the activation, the motor current must be smaller than the rated current. If it is greater than the rated current, check the elevator balance.
             ✓ Refer to page 5, 6 INV. CURRENT and Road pulse checking part.
            4. Check the whether encoder bolt is fasten fully or not.
             ✓ The encoder key is loosened depending on vibration or sudden stop. → Fully tighten the encoder bolts (3 mm)
            """),
        InverterErrorDetail(
            id: "MTROVHEAT", name: "MTR OV HEAT", lcdAliases: [],
            descriptionVI: "Lỗi quá nhiệt động cơ (động cơ không đồng bộ).\nXảy ra khi nhiệt độ động cơ từ 110°C trở lên.",
            descriptionEN: "Motor overheated error(Induction motor)\nIt is caused when the motor temperature is 110˚C or above.",
            checkVI: """
            1. Kiểm tra dây cảm biến nhiệt động cơ.
             ✓ MTH → THC
             ✓ N24 → TH1
             ✓ MTH <--> RTH (cầu nối JUMPER)
            2. Kiểm tra cảm biến nhiệt động cơ và giắc nối trên bo mạch chính (CN21, CN20).
            """,
            checkEN: """
            1. Check the cable about Motor heat line.
             ✓ MTH → THC
             ✓ N24 → TH1
             ✓ MTH <--> RTH (JUMPER)
            2. Check the motor heat sensor, and the connection of mainboard. (CN21, CN20)
            """),
        InverterErrorDetail(
            id: "EEPROMERR", name: "EEPROM ERR", lcdAliases: [],
            descriptionVI: "Lỗi EEPROM: phần lưu trữ dữ liệu biến tần bị hỏng.\nĐây là lỗi bộ nhớ trên bo mạch chính, cần thay bo mạch chính.",
            descriptionEN: "EEPROM defect error there is a defect in the inverter data storage parts.\nIt is the memory defect in the main board, and you need to replace the main board.",
            checkVI: """
            1. Trước tiên, ghi lại dữ liệu gốc của biến tần.
             [1. Inverter menu → 2. Program: ghi chép toàn bộ dữ liệu phần Program] (01 CONTROL, 02 INTERFACE, 03 MOTOR, 04 FACTORY)
            2. Thay bo mạch chính.
            3. Nhập lại dữ liệu gốc vào bo mạch chính mới.
            """,
            checkEN: """
            1. first, write the original inverter data.
             [1. inverter menu → 2. program → please memo all data of program part.] (01 CONTROL, 02 INTERFACE, 03 MOTOR, 04 FACTORY)
            2. Replace the main board.
            3. Insert original data at new main board.
            """),
        InverterErrorDetail(
            id: "BKSWFLT", name: "BK SW FLT", lcdAliases: [],
            descriptionVI: "Phanh không hoạt động, hoặc tín hiệu kiểm tra phanh có vấn đề.",
            descriptionEN: "The brake is not working, or there is a problem in he brake check signal.",
            checkVI: """
            1. Kiểm tra trạng thái công tắc phanh và tín hiệu công tắc phanh có đúng không.
            2. Kiểm tra rơ le phanh theo đường tín hiệu phanh. Xem COL.5 trên sơ đồ điện.
             ✓ Đo điện áp, kiểm tra có đúng không. Các điểm đo xem COL5 trên sơ đồ điện.
            """,
            checkEN: """
            1. Check whether the brake switch status and brake switch signal are correct or not.
            2. Check brake relay according to the brake signal line. Refer to COL.5 in electric diagram.
             ✓ Measure the voltage, check the whether it is correct or not. Those points refer to COL5 in electric diagram.
            """),
        InverterErrorDetail(
            id: "FRERROR", name: "FR ERROR", lcdAliases: ["FR ERR"],
            descriptionVI: "Tín hiệu chạy lên (UP) và chạy xuống (DOWN) vào cùng lúc.",
            descriptionEN: "Simultaneous input of UP and DOWN signals.",
            checkVI: """
            1. Kiểm tra đấu nối giữa cầu đấu công tắc UP và DOWN. Xem COL 6, 8 trên sơ đồ điện.
             Khi nhấn nút lên hoặc xuống, kiểm tra tín hiệu có vào cùng lúc không.
             Tín hiệu ONU, OND dùng chung đường P24, kiểm tra đường DC 24V có bị nối tắt (jumper) không.
            2. Nếu đường dây UP và DOWN đúng thì phải thay bo mạch chính.
            """,
            checkEN: """
            1. Check the between UP and Down switch terminal connection. Refer to COL 6, 8 in electric diagram.
             When press up or down button, check whether the signal simultaneous input.
             ONU, OND signals use P24 line. So please check whether the DC 24V line has jumper.
            2. If the up and down line is correct, it should replace the mainboard.
            """),
        InverterErrorDetail(
            id: "DLAERR", name: "DLA ERR", lcdAliases: [],
            descriptionVI: "Tín hiệu cờ bằng tầng (VANE) có vấn đề.",
            descriptionEN: "There is a problem in the VANE signal.",
            checkVI: """
            1. Kiểm tra giắc cáp CN_T3 có cắm chắc không (tiếp xúc kém / tiếp xúc tốt).
            2. Kiểm tra đèn báo của cảm biến và lắp đặt cờ bằng tầng (Vane).
             ✓ Kiểm tra nguồn cấp vào cảm biến có đúng không.
             ✓ Kiểm tra lắp đặt theo phương đứng và phương ngang có đúng không.
             ✓ Kiểm tra thứ tự tín hiệu ra.
               Ví dụ) Chạy lên: DL → DZ1, DZ2 → UL
                      Chạy xuống: UL → DZ1, DZ2 → DL
            """,
            checkEN: """
            1. Check CN_T3 cable connection status. (<bad connection> / <good connection>)
            2. Check the LCD operation and level Vane installation.
             ✓ Check whether the power input correctly or not.
             ✓ Whether Vertical, horizontal installation status correct or not.
             ✓ Check Output signal procedure.
               Ex) UP : DL → DZ1, DZ2 → UL
                   Down : UL → DZ1, DZ2 → DL
            """),
        InverterErrorDetail(
            id: "ANGLEERR", name: "ANGLE ERR", lcdAliases: [],
            descriptionVI: "Sai số góc từ ban đầu của động cơ chưa lớn nên thang vẫn chạy được, nhưng tốc độ càng cao thì khả năng báo lỗi càng tăng.",
            descriptionEN: "The motor initial angle error is not big, so it may be activated, but as the speed gets higher, the possibility error increases.",
            checkVI: angleVI, checkEN: angleEN),
        InverterErrorDetail(
            id: "ENCODERUVWERR", name: "ENCODER UVW ERR", lcdAliases: ["ENC UVW ERR"],
            descriptionVI: "Lỗi do không có tín hiệu U, V, W của encoder.",
            descriptionEN: "It is an error caused by no encoder U,V,W signal input",
            checkVI: """
            1. Kiểm tra nguồn và tín hiệu encoder
            \(encVI)
            2. Kiểm tra các bu lông U, V, W đã siết đúng chưa.
             ✓ Kiểm tra các dây U, V, W có bị đấu đảo (lẫn pha) không.
            """,
            checkEN: """
            1. Check the encoder power and signal
            \(encEN)
            2. Check whether the U,V,W of bolt are correctly fasten or not.
             ✓ Check whether the U,V,W line is interchanged or not.
            """),
        InverterErrorDetail(
            id: "EARTHFLT", name: "EARTH FLT", lcdAliases: [],
            descriptionVI: "Lỗi chạm đất (rò điện xuống đất) ở biến tần.",
            descriptionEN: "Inverter grounding error occurred.",
            checkVI: outputVI, checkEN: outputEN),
        InverterErrorDetail(
            id: "CMDOFFERR", name: "CMD OFF ERR", lcdAliases: [],
            descriptionVI: "Đang chạy nhưng mất tín hiệu lệnh chiều chạy (direction).",
            descriptionEN: "During the driving, there is no direction input signal.",
            checkVI: """
            Kiểm tra lỗi của hệ thống (System).
             [2] System menu → 2. Information view → 2. Fault analysis → Fault History
             Trình tự lệnh CMD (Command):
             1. Bộ điều khiển MCU (hệ thống) quyết định cho thang chạy tới tầng nào dựa trên trạng thái cửa và trạng thái truyền thông.
             2. MCU (hệ thống) gửi các dữ liệu này cho DSP (biến tần).
             3. Biến tần chỉ điều khiển động cơ chạy và dừng đúng tại tầng đích.
            """,
            checkEN: """
            Check the System error.
             [2] System menu → 2. information view → 2. fault analysis → Fault History
             CMD(Command) Procedure
             1. the MCU(system) controller determines whether the elevator is to be sent to the floor by getting the door state, the communication state.
             2. The MCU(system) sent these data to DSP(inverter).
             3. The inverter only drives the motor and controls it so that it can fit on the destination floor.
            """),
        InverterErrorDetail(
            id: "ANGLEOVER", name: "ANGLE OVER", lcdAliases: [],
            descriptionVI: "Sai số góc từ ban đầu của động cơ quá lớn nên động cơ không khởi động được.",
            descriptionEN: "Because the motor initial angle error is big, the motor cannot be activated.",
            checkVI: angleVI, checkEN: angleEN),
        InverterErrorDetail(
            id: "CPWATDOG", name: "CP WATDOG", lcdAliases: ["CP WATCHDOG"],
            descriptionVI: "Lỗi watch-dog ở bộ điều khiển cấp trên.\nNếu bộ điều khiển cấp trên không hoạt động bình thường, ngắt nguồn chính rồi cấp điện lại.",
            descriptionEN: "There is a watch-dog problem in the upper level controller.\nIf the upper level controller is not working properly, disconnect the main power and apply the power again.",
            checkVI: """
            (Nút RESET SW, đèn WD LED trên bo mạch)
            1. Tắt cầu dao nguồn chính.
            2. Sau 1 phút, bật lại cầu dao nguồn chính.
            3. Nếu vẫn lỗi như cũ, nhấn nút reset.
            4. Đã làm các bước trên mà vẫn lỗi thì thay bo mạch chính.
            """,
            checkEN: """
            (RESET SW, WD LED)
            1. turn off Main power switch.
            2. After 1 minute, turn on Main power switch.
            3. If the same problem occurs, press reset button.
            4. In spite that take action like this, if the problem remains, please change the main board.
            """),
        InverterErrorDetail(
            id: "ENCODERUVWSEQ", name: "ENCODER UVW SEQ", lcdAliases: ["ENC UVW SEQ"],
            descriptionVI: "Tín hiệu U, V, W của encoder có vấn đề (sai thứ tự).",
            descriptionEN: "There is a signal problem of encoder U, V and W signal.",
            checkVI: """
            1. Kiểm tra giá trị sin/cos có đúng không.
             ✓ Ở chế độ kiểm tra (inspection), giá trị sin/cos không ảnh hưởng tới vận hành. Nhưng sau lần chạy đầu tiên, nếu thông số này sai, biến tần sẽ báo lỗi "ENCODER UVW SEQ".
            2. Nếu giá trị sin/cos đúng, kiểm tra tình trạng encoder.
             ✓ Nếu dây động lực (U, V, W) đi quá gần dây encoder sẽ gây nhiễu tín hiệu encoder.
             ✓ Kiểm tra thêm việc bắt cố định encoder.
            """,
            checkEN: """
            1. Check whether the sin/cos value is correct or not.
             ✓ In case of inspection mode, The operation hasn't effect on Sin/cos value. But, after initial driving, If This parameter is problem, The inverter would be fault like "ENCODER UVW SEQ".
            2. If the sin/cos value is correct, please check the encoder status.
             ✓ If between power and encoder line is close, It would be interfered encoder signal.
             ✓ Please also check the encoder fixing status.
            """),
        InverterErrorDetail(
            id: "OUTPUTERR", name: "OUTPUT ERR", lcdAliases: [],
            descriptionVI: "Lỗi chạm đất (rò điện xuống đất) ở biến tần.",
            descriptionEN: "Inverter grounding error occurred.",
            checkVI: outputVI, checkEN: outputEN),
        InverterErrorDetail(
            id: "SENCUVWSEQ", name: "SENC UVW SEQ", lcdAliases: [],
            descriptionVI: "Tín hiệu C, D của encoder Sincos có vấn đề.",
            descriptionEN: "There is a signal problem of Sincos encoder C, D.",
            checkVI: """
            1. Kiểm tra nguồn và bo encoder.
            \(encPowerVI)
            2. Nếu nguồn và bo encoder không có vấn đề thì phải thay encoder.
            """,
            checkEN: """
            1. Check the encoder power and board.
            \(encPowerEN)
            2. If there is no problem in encoder power and board, it should replace the encoder.
            """),
        InverterErrorDetail(
            id: "SINCOSENCERR", name: "SINCOS ENC ERR", lcdAliases: [],
            descriptionVI: "Tín hiệu A, B của encoder Sincos có vấn đề.",
            descriptionEN: "There is a signal problem of Sincos encoder A, B.",
            checkVI: """
            1. Kiểm tra nguồn và bo encoder.
            \(encPowerVI)
            2. Nếu nguồn và bo encoder không có vấn đề thì phải thay encoder.
            """,
            checkEN: """
            1. Check the encoder power and board.
            \(encPowerEN)
            2. If there is no problem in encoder power and board, it should replace the encoder.
            """),
        InverterErrorDetail(
            id: "IGBTFAULT", name: "IGBT FAULT", lcdAliases: [],
            descriptionVI: "Hỏng IGBT của biến tần.",
            descriptionEN: "Inverter IGBT failure",
            checkVI: """
            1. Kiểm tra công suất biến tần và cài đặt động cơ có đúng không.
             ✓ Công suất biến tần > công suất động cơ
             (Kiểm tra công suất biến tần và động cơ tại 1. INVERTER SEL, so với nhãn thông số trên tủ biến tần)
            2. Kiểm tra nguồn bo kích GATE (24V), nguồn bo SMPS và bo mạch chính.
             ✓ Nếu có thể, thay thử các bo này bằng bo tốt khác để xác định bo nào hỏng.
             * Nếu vẫn tiếp tục báo lỗi IGBT thì IGBT đã bị hỏng.
            """,
            checkEN: """
            1. Check whether inverter capacity and motor setting are correct.
             ✓ Inverter > Motor Capacity
             (Check the capacity of Inverter and Motor: 1. INVERTER SEL)
            2. Check GATE Board power(24V), SMPS power and the Main Board.
             ✓ If possible, replace those boards with other normal boards to know it is faulty or not.
             * If IGBT error continues, IGBT is damaged.
            """)
    ]

    // MARK: - Bảng lỗi biến tần riêng cho tủ GT (GTLX/SS — Motor Drive Unit Manual)
    private static let gtHWOverCurrentCheckEN = """
    ✓ Check the inverter capacity data setting.
    ✓ Check the sensing resistor value of main board by the inverter capacity is correct. Refer to the table of FACTORY CURRENT SCALE for it.
    ✓ Check the encoder power and encoder signals connection that over-current may occur if it wasn't.
      Case synchronous motor, the incorrect setting of MOTOR→ MOTOR U ANGLE, it can be occurred. Case induction motor, check the encoder connection.
    ✓ Check the brake is open normally when motor start to rotation.
    """
    private static let gtHWOverCurrentCheckVI = """
    ✓ Kiểm tra cài đặt công suất biến tần (FACTORY → INVERTER CAPACIT).
    ✓ Kiểm tra giá trị điện trở cảm biến dòng (sensing resistor) trên bo mạch chính có đúng theo công suất biến tần không. Tham khảo bảng FACTORY CURRENT SCALE.
    ✓ Kiểm tra nguồn cấp encoder và cáp tín hiệu encoder; quá dòng có thể xảy ra nếu encoder bị lỗi hoặc mất kết nối.
      Với động cơ đồng bộ (synchronous motor): cài đặt sai MOTOR → MOTOR U ANGLE có thể gây lỗi. Với động cơ không đồng bộ (induction motor): kiểm tra đấu dây encoder.
    ✓ Kiểm tra phanh có mở bình thường khi động cơ bắt đầu quay không.
    """

    private static let gtIGBTCheckEN = """
    ✓ Check the data setting of inverter capacity (FACTORY→ INVERTER CAPACIT)and motor selection (MOTOR→ MOTOR SELECT).
    ✓ Check the MC2 and brake operation, inverter connection is normal.
    ✓ Check the 24V gate power, SMPS power channel, main board is broken.
    ✓ If this fault is happened continuously and the elevator doesn't work, IGBT is broken.
    """
    private static let gtIGBTCheckVI = """
    ✓ Kiểm tra cài đặt công suất biến tần (FACTORY → INVERTER CAPACIT) và lựa chọn động cơ (MOTOR → MOTOR SELECT).
    ✓ Kiểm tra hoạt động của công tắc tơ MC2, hoạt động của phanh và kết nối biến tần có bình thường không.
    ✓ Kiểm tra nguồn kích cổng IGBT 24V (gate power), kênh nguồn SMPS và bo mạch chính có bị hỏng không.
    ✓ Nếu lỗi này xảy ra liên tục và thang máy không hoạt động được, IGBT đã bị hỏng.
    """

    private static let gtConIGBTCheckEN = """
    ✓ Check the data setting of inverter capacity (FACTORY→ INVERTER CAPACIT)and motor selection(MOTOR→ MOTOR SELECT).
    ✓ Check the MC2 and brake operation, inverter connection is normal.
    ✓ Check the 24V gate power, SMPS power channel, main board is broken.
    ✓ If this fault is happened continuously and the elevator doesn't work, converter IGBT is broken.
    """
    private static let gtConIGBTCheckVI = """
    ✓ Kiểm tra cài đặt công suất biến tần (FACTORY → INVERTER CAPACIT) và lựa chọn động cơ (MOTOR → MOTOR SELECT).
    ✓ Kiểm tra hoạt động của công tắc tơ MC2, hoạt động của phanh và kết nối biến tần có bình thường không.
    ✓ Kiểm tra nguồn kích cổng IGBT 24V (gate power), kênh nguồn SMPS và bo mạch chính có bị hỏng không.
    ✓ Nếu lỗi này xảy ra liên tục và thang máy không hoạt động được, IGBT bộ converter đã bị hỏng.
    """

    private static let gtGridPllCheckEN = """
    ✓ Check the 3 phase voltage level of the NFB in the control panel is normal.
    ✓ Check the terminal connection and sequence of the input voltage in converter.
    ✓ Check the inverter power board and main board is normal.
    """
    private static let gtGridPllCheckVI = """
    ✓ Kiểm tra mức điện áp 3 pha tại NFB trong tủ điều khiển có bình thường không.
    ✓ Kiểm tra đấu nối cầu đấu và thứ tự pha điện áp đầu vào bộ converter.
    ✓ Kiểm tra bo công suất biến tần (power board) và bo mạch chính có bình thường không.
    """

    static let gtList: [InverterErrorDetail] = [
        InverterErrorDetail(
            id: "GT_CON_OCA_HW", name: "CON OCA H/W", lcdAliases: ["CON OCA HW"],
            descriptionVI: "Cảm biến dòng pha R trên bộ converter (bộ tái sinh năng lượng) phát hiện dòng vượt quá dòng tham chiếu, gây lỗi quá dòng phần cứng.",
            descriptionEN: "The R phase current sensor on the converter has more than a reference current, resulting in a hardware detection overcurrent error.",
            checkVI: gtHWOverCurrentCheckVI, checkEN: gtHWOverCurrentCheckEN),
        InverterErrorDetail(
            id: "GT_INV_OCA_HW", name: "INV OCA H/W", lcdAliases: ["INV OCA HW"],
            descriptionVI: "Cảm biến dòng pha U trên biến tần phát hiện dòng vượt quá dòng tham chiếu, gây lỗi quá dòng phần cứng.",
            descriptionEN: "The U phase current sensor on the inverter has more than a reference current, resulting in a hardware detection overcurrent error.",
            checkVI: gtHWOverCurrentCheckVI, checkEN: gtHWOverCurrentCheckEN),
        InverterErrorDetail(
            id: "GT_CON_OCB_HW", name: "CON OCB H/W", lcdAliases: ["CON OCB HW"],
            descriptionVI: "Cảm biến dòng pha S trên bộ converter (bộ tái sinh năng lượng) phát hiện dòng vượt quá dòng tham chiếu, gây lỗi quá dòng phần cứng.",
            descriptionEN: "The S phase current sensor on the converter has more than a reference current, resulting in a hardware detection overcurrent error.",
            checkVI: gtHWOverCurrentCheckVI, checkEN: gtHWOverCurrentCheckEN),
        InverterErrorDetail(
            id: "GT_INV_OCB_HW", name: "INV OCB H/W", lcdAliases: ["INV OCB HW"],
            descriptionVI: "Cảm biến dòng pha V trên biến tần phát hiện dòng vượt quá dòng tham chiếu, gây lỗi quá dòng phần cứng.",
            descriptionEN: "The V phase current sensor on the inverter has more than a reference current, resulting in a hardware detection overcurrent error.",
            checkVI: gtHWOverCurrentCheckVI, checkEN: gtHWOverCurrentCheckEN),
        InverterErrorDetail(
            id: "GT_CON_OCC_HW", name: "CON OCC HW", lcdAliases: ["CON OCC H/W"],
            descriptionVI: "Cảm biến dòng pha T trên bộ converter (bộ tái sinh năng lượng) phát hiện dòng vượt quá dòng tham chiếu, gây lỗi quá dòng phần cứng.",
            descriptionEN: "The T phase current sensor on the converter has more than a reference current, resulting in a hardware detection overcurrent error.",
            checkVI: gtHWOverCurrentCheckVI, checkEN: gtHWOverCurrentCheckEN),
        InverterErrorDetail(
            id: "GT_INV_OCC_HW", name: "INV OCC HW", lcdAliases: ["INV OCC H/W"],
            descriptionVI: "Cảm biến dòng pha W trên biến tần phát hiện dòng vượt quá dòng tham chiếu, gây lỗi quá dòng phần cứng.",
            descriptionEN: "The W phase current sensor on the inverter has more than a reference current, resulting in a hardware detection overcurrent error.",
            checkVI: gtHWOverCurrentCheckVI, checkEN: gtHWOverCurrentCheckEN),
        InverterErrorDetail(
            id: "GT_CON_IGBT", name: "CON IGBT FAULT", lcdAliases: [],
            descriptionVI: "Phát hiện quá dòng hoặc lỗi nguồn kích cổng (gate power) tại IGBT bộ converter (bộ tái sinh năng lượng).",
            descriptionEN: "The over current or gate power fault in converter IGBT was detected",
            checkVI: gtConIGBTCheckVI, checkEN: gtConIGBTCheckEN),
        InverterErrorDetail(
            id: "GT_INV_IGBT", name: "INV IGBT FAULT", lcdAliases: [],
            descriptionVI: "Phát hiện quá dòng hoặc lỗi nguồn kích cổng (gate power) tại IGBT biến tần.",
            descriptionEN: "The over current or gate power fault in inverter IGBT was detected",
            checkVI: gtIGBTCheckVI, checkEN: gtIGBTCheckEN),
        InverterErrorDetail(
            id: "GT_MAIN_BD_PWR_OFF", name: "MAIN BD POWER OFF", lcdAliases: ["MAIN BD POWR OFF"],
            descriptionVI: "Đã xảy ra tình trạng mất nguồn bo mạch chính. Nếu lỗi này xảy ra khi tủ điều khiển đang bật nguồn (power ON), kiểm tra các mục bên dưới.",
            descriptionEN: "It was happened the main board power was off. If this fault is happened with power ON of control panel, check the below.",
            checkVI: """
            ✓ Kiểm tra đấu nối đầu vào và đầu ra của SMPS biến tần, và kết nối cáp nguồn CN1 trên bo mạch chính.
            ✓ Kiểm tra bo mạch chính biến tần và SMPS có bình thường không.
            """,
            checkEN: """
            ✓ Check the input and output connection of Inverter SMPS, the CN1 power cable connection of main board.
            ✓ Check the inverter main board and SMPS is normal.
            """),
        InverterErrorDetail(
            id: "GT_INV_OH_FLT", name: "INV OH FLT", lcdAliases: ["INV OH FAULT"],
            descriptionVI: "Xảy ra quá nhiệt tại IGBT biến tần.",
            descriptionEN: "Overheat occurred in inverter IGBT.",
            checkVI: """
            ✓ Kiểm tra dòng ra định mức (MONITOR → BASIC → INV.CURRENT:) theo công suất biến tần khi thang chạy đủ tốc độ ở chế độ tự động (auto) phải nhỏ hơn thông số dòng định mức dưới đây:
              ■ Dòng ra định mức theo công suất biến tần: 5.5kW: 11A, 9kW: 18A, 14kW: 29A, 17.5kW: 35A
              ■ Nếu dữ liệu MONITOR → BASIC → INV.CURRENT: vượt quá thông số dòng định mức, kiểm tra cài đặt công suất biến tần (FACTORY → INVERTER CAPACIT) và lựa chọn động cơ (MOTOR → MOTOR SELECT).
              ■ Kiểm tra kết nối và trạng thái tín hiệu encoder, đấu nối động cơ, hoạt động phanh và cân bằng cơ khí (đối trọng) có bình thường không.
            ✓ Kiểm tra quạt tản nhiệt (heatsink FAN) biến tần có hoạt động bình thường không.
            """,
            checkEN: """
            ✓ Check the rated output current (MONITOR→ BASIC→ INV.CURRENT:) by inverter capacity for driving an elevator at full speed in the auto operation is less than below rated current specification.
              ■ The rated output current by inverter capacity 5.5kW: 11A, 9kW: 18A, 14kW: 29A, 17.5kW : 35A
              ■ if MONITOR→ BASIC→ INV.CURRENT: data exceed current specification, check the data setting of inverter capacity (FACTORY→ INVERTER CAPACIT)and motor selection (MOTOR→ MOTOR SELECT).
              ■ Check the encoder connection and signal status, motor connection and brake operation, mechanical setting (counter weight) is normal.
            ✓ Check the inverter heatsink FAN operation is normal.
            """),
        InverterErrorDetail(
            id: "GT_CONV_OH_FLT", name: "CONV OH FLT", lcdAliases: ["CONV OH FAULT"],
            descriptionVI: "Xảy ra quá nhiệt tại IGBT bộ converter (bộ tái sinh năng lượng).",
            descriptionEN: "Overheat occurred in converter IGBT.",
            checkVI: """
            ✓ Kiểm tra dòng ra định mức (MONITOR → BASIC → CON.CURRENT:) theo công suất biến tần khi thang chạy đủ tốc độ ở chế độ tự động (auto) phải nhỏ hơn thông số dòng định mức dưới đây:
              ■ Dòng ra định mức theo công suất biến tần: 5.5kW: 11A, 9kW: 18A, 14kW: 29A, 17.5kW: 35A
              ■ Nếu dữ liệu MONITOR → BASIC → INV.CURRENT: vượt quá thông số dòng định mức, kiểm tra cài đặt công suất biến tần (FACTORY → INVERTER CAPACIT) và lựa chọn động cơ (MOTOR → MOTOR SELECT).
              ■ Kiểm tra kết nối và trạng thái tín hiệu encoder, đấu nối động cơ, hoạt động phanh và cân bằng cơ khí (đối trọng) có bình thường không.
            ✓ Kiểm tra quạt tản nhiệt (heatsink FAN) biến tần có hoạt động bình thường không.
            """,
            checkEN: """
            ✓ Check the rated output current (MONITOR→ BASIC→ CON.CURRENT:) by inverter capacity for driving an elevator at full speed in the auto operation is less than the below rated current specification.
              ■ The rated output current by inverter capacity 5.5kW: 11A, 9kW: 18A, 14kW: 29A, 17.5kW : 35A
              ■ if MONITOR→ BASIC→ INV.CURRENT: data exceeded current specification, check the data setting of inverter capacity (FACTORY→ INVERTER CAPACIT)and motor selection (MOTOR→ MOTOR SELECT).
              ■ Check the encoder connection and signal status, motor connection and brake operation, mechanical setting (counter weight) is normal.
            ✓ Check the inverter heatsink FAN operation is normal.
            """),
        InverterErrorDetail(
            id: "GT_OVER_SPEED", name: "OVER SPEED FAULT", lcdAliases: ["OVER SPEED"],
            descriptionVI: "Phát hiện động cơ vượt quá mức tốc độ cài đặt trong biến tần. Ngưỡng quá tốc độ được đặt mặc định là 115% tốc độ định mức, có thể thay đổi tại FACTORY → OS LEVEL ngoại trừ khi chạy tự động (auto).",
            descriptionEN: "The over speed of motor exceeding the speed setting level in inverter was detected. The over speed level is set at 115% for the rated speed. But it can be changed at FACTORY OS LEVEL except for the auto operation.",
            checkVI: """
            ✓ Kiểm tra giá trị FACTORY → OS LEVEL.
            ✓ Kiểm tra tín hiệu encoder và đấu nối nguồn cấp encoder.
            ✓ Kiểm tra encoder, bo mạch chính và tình trạng lắp đặt encoder gắn trên động cơ có bình thường không.
            """,
            checkEN: """
            ✓ Check the FACTORY OS LEVEL value.
            ✓ Check the encoder signal and power connection.
            ✓ Check the encoder and main board, attached encoder status to motor is normal.
            """),
        InverterErrorDetail(
            id: "GT_UDLA_FLT", name: "U/DLA FAULT", lcdAliases: ["DLA ERR"],
            descriptionVI: "Xảy ra lỗi tín hiệu cảm biến bằng tầng (XDLA, XDZ, XULA).",
            descriptionEN: "Level sensor signal fault (XDLA, XDZ, XULA) was happened.",
            checkVI: """
            ✓ Kiểm tra cảm biến cờ bằng tầng (vane sensor) và đấu nối cáp.
            ✓ Kiểm tra bo mạch chính có bình thường không.
            """,
            checkEN: """
            ✓ Check the vane sensor and cable connection.
            ✓ Check the main board is normal.
            """),
        InverterErrorDetail(
            id: "GT_INV_OVER_LOAD", name: "INV OVER LOAD", lcdAliases: ["INV OV LOAD"],
            descriptionVI: "Phát hiện quá tải trong biến tần. Ngưỡng dòng quá tải như sau:\n• Trên 200% dòng định mức: 10 giây\n• 150%~200% dòng định mức: 20 giây\n• 120%~150% dòng định mức: 30 giây\nThời gian quá tải định mức được cài đặt tại FACTORY → OLP TIME.",
            descriptionEN: "Over load was detected in inverter. Over load current rating is below.\n• More than 200% of rated current: 10sec\n• 150%~200% of rated current: 20sec\n• 120%~150% of rated current: 30sec\nThe rated overload is set in FACTORY OLP TIME.",
            checkVI: """
            ✓ Kiểm tra cài đặt công suất biến tần và cài đặt động cơ.
            ✓ Trong khi vận hành, dòng động cơ phải nhỏ hơn dòng định mức. Nếu lớn hơn dòng định mức, kiểm tra cân bằng tải thang máy (đối trọng).
            ✓ Với động cơ đồng bộ (Synchronous motor), nếu cài đặt góc từ ban đầu sai, quá dòng có thể gây lỗi quá tải. Với động cơ không đồng bộ (Induction motor), kiểm tra đấu dây encoder có bình thường không.
            ✓ Kiểm tra hoạt động của phanh có bình thường không.
            """,
            checkEN: """
            ✓ Check inverter capacity setting and motor setting
            ✓ During the activation, the motor current should be smaller than the rated current. If it is greater than the rated current, check elevator balance.
            ✓ For Synchronous motor, if the initial angle setting is incorrect, over-current may cause overload error. For Induction motor, check if the encoder wiring is normal.
            ✓ Check if brake operation is normal.
            """),
        InverterErrorDetail(
            id: "GT_VERSION_ERR", name: "VERSION ERR", lcdAliases: [],
            descriptionVI: "Xảy ra do chưa khởi tạo lại biến tần khi cập nhật phần mềm bo mạch chính biến tần hoặc thay bo mạch chính mới. Khởi tạo trong FACTORY \\ INIT SET DATA. Sao lưu dữ liệu biến tần trước khi khởi tạo.",
            descriptionEN: "It is caused by not initializing the inverter when the inverter main board is updated or it is replaced with a new main board. Initialize in FACTORY \\ INIT SET DATA. Backup the inverter data to something before the initialization.",
            checkVI: """
            ✓ Kiểm tra FACTORY → CURRENT Ver có khớp với giá trị FACTORY → EEPROM Ver hay không; nếu không khớp, thực hiện khởi tạo tại FACTORY \\ INIT SET DATA.
            """,
            checkEN: """
            ✓ Check if FACTORY →CURRENT Ver matches FACTORY →EEPROM Ver value, and if they do not match, initialize the FACTORY \\ INIT SET DATA.
            """),
        InverterErrorDetail(
            id: "GT_OVDC_FLT", name: "OVDC FAULT S/W", lcdAliases: ["OVDC FAULT", "OV FAULT"],
            descriptionVI: "Xảy ra quá áp DC Link (750V) và gây lỗi. Kiểm tra nguồn điện vào 3 pha. Nếu điện áp đầu vào từ 560V trở lên sẽ xảy ra lỗi quá áp.",
            descriptionEN: "DC Link over-voltage (750V) occurred and caused the error.Check 3-phsae input power. If input voltage is 560V or higher, over-voltage error occurs.",
            checkVI: """
            ✓ Đo điện áp DC tại hai cực P và N của biến tần, kiểm tra có khớp với điện áp của BASIC → DC LINK VOLT không, và chỉnh giá trị FACTORY → DC LINK SCALE để giá trị đo thực tế khớp với DC LINK VOLT.
            ✓ Trong quá trình hãm tái sinh, nếu xảy ra lỗi quá áp, dùng đồng hồ đo kiểm tra điện trở hãm có bình thường không. Nếu điện trở hãm bình thường thì do lỗi mạch kích IGBT (IGBT Gating), cần thay bo mạch chính hoặc thay biến tần.
            ✓ Nếu là biến tần loại tái sinh năng lượng, việc ngắt nguồn khi thang máy đang vận hành có thể gây lỗi quá áp.
            """,
            checkEN: """
            ✓ Measure inverter P and N end part DC voltages, check if they match the voltage of BASIC DC LINK VOLT, and adjust FACTORY DC LINK SCALE value to match the measured value and DC LINK VOLT value.
            ✓ During the regeneration operation, if over-voltage error occurs, measure with tester to see if brake resistance is normal. If brake resistance is normal, it is the defect of IGBT Gating, so replace main board or replace inverter.
            ✓ If it is a regenerative type inverter, if power is blocked during activation of the elevator, over- voltage error may occur.
            """),
        InverterErrorDetail(
            id: "GT_GRID_SEQ_FLT", name: "GRID SEQ FAULT", lcdAliases: [],
            descriptionVI: "Xảy ra khi thứ tự pha điện áp 3 pha đầu vào của bộ converter (bộ tái sinh năng lượng) bị sai.",
            descriptionEN: "It happens if the 3 phase voltage sequence of the converter is wrong.",
            checkVI: """
            ✓ Kiểm tra mức điện áp 3 pha tại NFB trong tủ điều khiển có đúng giá trị không.
            ✓ Kiểm tra thứ tự pha của cầu đấu RST trên biến tần và cầu đấu cảm biến áp RST có giống nhau không.
            ✓ Kiểm tra tình trạng kết nối của bo công suất biến tần hoặc bo mạch chính.
            ✓ Kiểm tra bo công suất biến tần và bo mạch chính có bình thường không.
            """,
            checkEN: """
            ✓ Check the 3 phase voltage level of the NFB in control panel is correct value.
            ✓ Check the voltage sequence of the inverter RST terminal and the RST voltage sensing terminal is same.
            ✓ Check the connecting status of the inverter power board or main board.
            ✓ Check the inverter power board and main board is normal.
            """),
        InverterErrorDetail(
            id: "GT_UVDC_FLT", name: "UVDC FAULT S/W", lcdAliases: ["UVDC FAULT", "UV FAULT"],
            descriptionVI: "Điện áp DC Link (400V) thấp và xảy ra lỗi phần mềm.",
            descriptionEN: "DC Link voltage (400V) is low and software error occurred.",
            checkVI: """
            ✓ Kiểm tra nguồn điện vào 3 pha. Nếu điện áp vào từ 280V trở xuống sẽ xảy ra lỗi thấp áp. Có thể do sụt áp khi thang đang chạy.
            ✓ Đo điện áp DC tại hai cực P và N của biến tần, kiểm tra có khớp với điện áp BASIC → DC LINK VOLT không, và chỉnh FACTORY → DC LINK SCALE để giá trị đo khớp với DC LINK VOLT.
            ✓ Nếu lỗi thấp áp xảy ra khi thang máy khởi động, kiểm tra nguồn kích SCR (5V) của mạch chỉnh lưu có bình thường không, hoặc rơ le MC biến tần có tác động không.
            ✓ Kiểm tra cầu chì (FUSE) có bị đứt không.
            """,
            checkEN: """
            ✓ Check 3-phase input power. If input voltage is 280V or lower, low voltage error occurs. It may be caused by dropped voltage during the driving
            ✓ Measure inverter P and N end part DC voltages, check if they match the voltage of BASIC→DC LINK VOLT, and adjust FACTORY→ DC LINK SCALE value to match the measured value and DC LINK VOLT value.
            ✓ If low voltage error occurs during the activation of the elevator, check if SCR activation power (5V) of the rectifier circuit is normal, or if inverter MC relay is activated.
            ✓ Check FUSE broken.
            """),
        InverterErrorDetail(
            id: "GT_ENC_UVW_SEQ", name: "ENC UVW SEQ", lcdAliases: ["ENCODER UVW SEQ"],
            descriptionVI: "Đối với encoder dạng xung (pulse type), lỗi này xảy ra nếu thứ tự tín hiệu U-V-W của encoder bị sai.",
            descriptionEN: "Case the encoder is the pulse type, this error happens if the encoder U-V-W sequence is incorrect.",
            checkVI: """
            ✓ Kiểm tra giắc nối encoder và encoder có bình thường không.
            ✓ Kiểm tra bo mạch chính có bình thường không.
            """,
            checkEN: """
            ✓ Check the encoder connector and encoder is normal.
            ✓ Check the main board is normal.
            """),
        InverterErrorDetail(
            id: "GT_SPD_DISAGR", name: "SPD DISAGR FLT", lcdAliases: ["SPD DISAGR"],
            descriptionVI: "Là lỗi do sai lệch giữa tốc độ đặt và tốc độ thực tế của động cơ, có thể thay đổi ngưỡng tại INTERFACE → SPD AGREE WID.",
            descriptionEN: "It is an error caused by the deviation between the reference speed and the actual speed of the motor, and it can be changed in INTERFACE SPD AGREE WID.",
            checkVI: """
            ✓ Kiểm tra công suất biến tần và cài đặt động cơ.
            ✓ Kiểm tra kết nối giữa biến tần và động cơ.
            ✓ Khi khởi động, dòng động cơ phải nhỏ hơn dòng định mức. Nếu lớn hơn dòng định mức, kiểm tra cân bằng tải thang máy (đối trọng).
            ✓ Với động cơ đồng bộ (Synchronous motor), lỗi xảy ra khi cài đặt góc từ ban đầu sai.
            ✓ Lỗi xảy ra khi tín hiệu encoder có vấn đề.
            ✓ Kiểm tra hoạt động của phanh.
            """,
            checkEN: """
            ✓ Check the inverter capacity and motor setting.
            ✓ Check the inverter and motor connection.
            ✓ During the activation, the motor current must be smaller than the rated current. If it is greater than the rated current, check the elevator balance.
            ✓ For Synchronous motor, it is caused when the initial angle setting is incorrect.
            ✓ It is caused when there is a problem in the encoder signal.
            ✓ Check the brake operation.
            """),
        InverterErrorDetail(
            id: "GT_OVER_ANGLE", name: "OVER ANGLE FLT", lcdAliases: ["ANGLE OVER", "ANGLE ERR"],
            descriptionVI: "Sai số góc từ ban đầu của động cơ không lớn nên thang vẫn có thể khởi động, nhưng tốc độ càng cao thì khả năng xảy ra lỗi càng tăng.",
            descriptionEN: "The motor initial angle error is not big, so it may be activated, but as the speed gets higher, the possibility of error increases.",
            checkVI: """
            ✓ Kiểm tra nguồn cấp và tín hiệu encoder.
            ✓ Cài đặt góc từ ban đầu sao cho giá trị BASIC → ROTOR POSITION đạt ±1V trở xuống khi chạy tay (manual operation).
            """,
            checkEN: """
            ✓ Check the encoder power and signal..
            ✓ Set the initial angle so that BASIC ROTOR POSITION value to be ±1V or less during the manual operation.
            """),
        InverterErrorDetail(
            id: "GT_INV_OUTPUT", name: "INV. OUTPUT FLT", lcdAliases: ["INV OUTPUT FLT", "OUTPUT ERR"],
            descriptionVI: "Có tín hiệu lệnh chạy đầu vào nhưng đầu ra biến tần gặp sự cố.",
            descriptionEN: "There is an operation signal input, but there is a problem in the inverter output.",
            checkVI: """
            ✓ Kiểm tra đầu ra biến tần và đấu nối động cơ, đồng thời kiểm tra công tắc tơ đầu ra biến tần (MC2) có hoạt động đúng không.
            ✓ Lỗi cũng xảy ra nếu bo kích cổng IGBT (gate board), cáp cảm biến dòng, cảm biến dòng hoặc điểm 0 (offset) dòng của bo mạch chính bị hỏng.
            """,
            checkEN: """
            ✓ Check the inverter output and the motor connection, and check if the inverter output contactor (MC2) is working properly.
            ✓ It also occurs if the inverter gate board, current sensing cable, current sensor is defective or the main board current offset is defective.
            """),
        InverterErrorDetail(
            id: "GT_FWD_REV", name: "FWD REV FAULT", lcdAliases: ["FWD_REV FAULT", "FR ERROR", "FR ERR"],
            descriptionVI: "Tín hiệu chạy lên (UP) và chạy xuống (DOWN) được đưa vào cùng một lúc, gây ra lỗi.",
            descriptionEN: "UP and DOWN signals are input at the same time, causing the error.",
            checkVI: """
            ✓ Kiểm tra mạch và tín hiệu lệnh UP và DOWN đưa vào biến tần cùng lúc.
            """,
            checkEN: """
            ✓ Check UP and DOWN driving command input signals.
            """),
        InverterErrorDetail(
            id: "GT_I_EARTH_ERR", name: "I EARTH ERR", lcdAliases: ["EARTH FLT"],
            descriptionVI: "Xảy ra khi dòng điện 3 pha biến tần bị mất cân bằng do sự cố chạm đất/rò điện phía biến tần.",
            descriptionEN: "This occurs when the inverter 3-phase current is unbalance due to the collapse of the inverter side.",
            checkVI: """
            ✓ Kiểm tra đầu ra biến tần và đấu nối động cơ, đồng thời kiểm tra công tắc tơ đầu ra biến tần (MC2) có hoạt động đúng không.
            ✓ Lỗi cũng xảy ra nếu bo kích cổng IGBT (gate board), cáp cảm biến dòng, cảm biến dòng hoặc offset dòng của bo mạch chính bị hỏng.
            """,
            checkEN: """
            ✓ Check the inverter output and motor connection, and check if inverter output contactor (MC2) is properly working.
            ✓ It also occurs if the inverter gate board, current sensing cable, current sensor is defective or the main board current offset is defective
            """),
        InverterErrorDetail(
            id: "GT_C_EARTH_ERR", name: "C EARTH ERR", lcdAliases: [],
            descriptionVI: "Xảy ra khi dòng điện 3 pha biến tần bị mất cân bằng do sự cố chạm đất/rò điện phía bộ converter (bộ tái sinh năng lượng).",
            descriptionEN: "This occurs when the inverter 3-phase current is unbalance due to the collapse of the converter side.",
            checkVI: """
            ✓ Kiểm tra đầu vào bộ converter, đấu nối NFB và rơ le trên bo cầu chì có bình thường không.
            ✓ Lỗi cũng xảy ra nếu bo kích cổng IGBT (gate board), cáp cảm biến dòng, cảm biến dòng hoặc offset dòng của bo mạch chính bị hỏng.
            """,
            checkEN: """
            ✓ Check the converter input and NFB connection, the relay in fuse board is normal.
            ✓ It also occurs if the inverter gate board, current sensing cable, current sensor is defective or the main board current offset is defective.
            """),
        InverterErrorDetail(
            id: "GT_CMD_OFF_ERR", name: "CMD OFF ERR", lcdAliases: [],
            descriptionVI: "Xảy ra khi tín hiệu chạy UP hoặc DOWN từ bộ điều khiển hệ thống bị mất trong lúc đang điều khiển động cơ.",
            descriptionEN: "This occurs when the UP or DOWN signal from system controller is not input during controlling the motor.",
            checkVI: """
            ✓ Kiểm tra lỗi xảy ra ngay trước lỗi biến tần trong bộ điều khiển hệ thống.
            """,
            checkEN: """
            ✓ Check for an error that occurred just before the inverter error in the system controller.
            """),
        InverterErrorDetail(
            id: "GT_ENC_SINCOS_FLT", name: "ENC SINCOS FLT", lcdAliases: ["SINCOS ENC ERR"],
            descriptionVI: "Với encoder loại tín hiệu SIN_COS, lỗi này xảy ra khi không có tín hiệu SIN_COS đầu vào.",
            descriptionEN: "Case the encoder is SIN_COS signal type, this occurs when the SIN_COS signal is not input.",
            checkVI: """
            ✓ Kiểm tra động cơ có quay khi tốc độ đặt của biến tần lớn hơn tốc độ bò (creep speed) không.
            ✓ Kiểm tra phanh động cơ đã mở và có tín hiệu xác nhận mở phanh đầu vào không.
            ✓ Kiểm tra bo mạch chính có bình thường không.
            """,
            checkEN: """
            ✓ Check the motor rotates if the inverter speed reference is more than the creep speed.
            ✓ Check the motor brake is open and the brake open confirm signal is input.
            ✓ Check the main board is normal.
            """),
        InverterErrorDetail(
            id: "GT_ADC_OFFSET_ERR", name: "ADC OFFSET ERR", lcdAliases: [],
            descriptionVI: "Do hoạt động bất thường của cảm biến dòng biến tần hoặc bo mạch chính, xảy ra sai lệch điểm 0 (current offset).",
            descriptionEN: "Due to the abnormal operation of the inverter current sensor or main board, current offset occurs.",
            checkVI: """
            ✓ Có lỗi ở bo mạch chính, cáp cảm biến dòng hoặc cảm biến dòng.
            """,
            checkEN: """
            ✓ There is a defect in main board or current sensing cable or current sensor.
            """),
        InverterErrorDetail(
            id: "GT_GRID_FREQ_FLT", name: "GRID FREQ. FLT", lcdAliases: ["GRID FREQ.FLT"],
            descriptionVI: "Lỗi này xảy ra khi tần số đo được của điện áp đầu vào tại bộ converter (bộ tái sinh năng lượng) bị bất thường.",
            descriptionEN: "This error happens when the measured frequency of input voltage in converter is abnormal.",
            checkVI: gtGridPllCheckVI, checkEN: gtGridPllCheckEN),
        InverterErrorDetail(
            id: "GT_GRID_PLL_OV", name: "GRID PLL OV FLT / GRID OV FAULT", lcdAliases: ["GRID PLL OV FLT", "GRID OV FAULT"],
            descriptionVI: "Lỗi này xảy ra khi điện áp đầu vào tính toán bởi vòng khóa pha (PLL) của bộ converter (bộ tái sinh năng lượng) vượt quá ngưỡng quá áp.",
            descriptionEN: "This error happens when the calculated input voltage of the PLL of the converter is more than the over voltage level.",
            checkVI: gtGridPllCheckVI, checkEN: gtGridPllCheckEN),
        InverterErrorDetail(
            id: "GT_GRID_PLL_UV", name: "GRID PLL UV FLT / GRID UV FAULT", lcdAliases: ["GRID PLL UV FLT", "GRID UV FAULT"],
            descriptionVI: "Lỗi này xảy ra khi điện áp đầu vào tính toán bởi vòng khóa pha (PLL) của bộ converter (bộ tái sinh năng lượng) thấp hơn ngưỡng thấp áp.",
            descriptionEN: "This error happens when the calculated input voltage of the PLL of the converter is less than the under voltage level.",
            checkVI: gtGridPllCheckVI, checkEN: gtGridPllCheckEN),
        InverterErrorDetail(
            id: "GT_FRAM_FLT", name: "F-RAM FAULT", lcdAliases: ["EEPROM ERR"],
            descriptionVI: "Lỗi này xảy ra khi bộ nhớ F-RAM phía biến tần trên bo mạch chính bị hỏng.",
            descriptionEN: "This error occurs when the F-RAM of inverter side in main board is broken.",
            checkVI: """
            ✓ Thay bo mạch chính bằng bo mới.
            """,
            checkEN: """
            ✓ Replace the main board to new one.
            """),
        InverterErrorDetail(
            id: "GT_CC_INV_OCS", name: "CC INV OCS S/W", lcdAliases: ["CC INV OCS"],
            descriptionVI: "Dòng điện vượt quá giá trị chuẩn đi vào cảm biến dòng phía biến tần gây lỗi quá dòng phần mềm.",
            descriptionEN: "Current over the standard value is input to the inverter side current sensor to cause over-current error.",
            checkVI: """
            ✓ Kiểm tra cài đặt công suất biến tần và động cơ.
            ✓ Kiểm tra điện trở cảm biến dòng trên bo mạch chính (R157, R160, R163) có khớp công suất biến tần không. Tham khảo bảng FACTORY → CURRENT SCALE để biết trị số điện trở cảm biến dòng theo từng công suất biến tần.
            ✓ Nếu encoder có vấn đề có thể gây quá dòng, vì vậy hãy kiểm tra nguồn encoder (động cơ đồng bộ: 5V, động cơ không đồng bộ: 15V) và tín hiệu encoder. Với động cơ đồng bộ, cài đặt góc từ ban đầu sai có thể gây quá dòng. Với động cơ không đồng bộ, kiểm tra đấu dây encoder.
            ✓ Kiểm tra hoạt động của phanh có bình thường không.
            """,
            checkEN: """
            ✓ Check inverter capacity and motor setting.
            ✓ Check if main board sensing resistance (R157, R160, R163) matches inverter capacity. Refer to FACTORY→ CURRENT SCALE table for sensing resistance for each inverter capacity.
            ✓ If there is a problem in the encoder, over-current may occur, so check encoder power (Synchronous motor: 5V, Induction motor: 15V) and encoder signal. For Synchronous motor, if initial angle setting is incorrect, over-current may occur. For Induction motor, check encoder wiring.
            ✓ Check if brake operation is normal.
            """),
        InverterErrorDetail(
            id: "GT_CC_CON_OCS", name: "CC CON OCS S/W", lcdAliases: ["CC CON OCS"],
            descriptionVI: "Dòng điện vượt quá giá trị chuẩn đi vào cảm biến dòng phía bộ converter (bộ tái sinh năng lượng) gây lỗi quá dòng phần mềm.",
            descriptionEN: "Current over the standard value is input to the converter side current sensor to cause over-current error.",
            checkVI: """
            ✓ Kiểm tra cài đặt công suất biến tần và động cơ.
            ✓ Kiểm tra điện trở cảm biến dòng trên bo mạch chính (R148, R151, R154) có khớp công suất biến tần không. Tham khảo bảng FACTORY → CURRENT SCALE để biết trị số điện trở cảm biến dòng theo từng công suất biến tần.
            ✓ Kiểm tra dòng phía biến tần (BASIC → INV.CURRENT:) có đang ở trạng thái quá dòng không.
            """,
            checkEN: """
            ✓ Check inverter capacity and motor setting.
            ✓ Check if main board sensing resistance (R148, R151, R154) matches inverter capacity. Refer to FACTORY→ CURRENT SCALE table for sensing resistance for each inverter capacity.
            ✓ Check the current of Inverter side (BASIC→ INV.CURRENT:) is the over current status.
            """),
        InverterErrorDetail(
            id: "GT_CP_COM_FLT", name: "CP COM. FAULT", lcdAliases: ["CP COM FAULT"],
            descriptionVI: "Lỗi này xảy ra khi truyền thông SPI giữa MCU bộ điều khiển hệ thống và biến tần bị bất thường.",
            descriptionEN: "This error occurs when the communication between the system controller MCU and inverter is abnormal.",
            checkVI: """
            ✓ Kiểm tra MCU bộ điều khiển hệ thống có bình thường không.
            ✓ Kiểm tra bo mạch chính có bình thường không.
            ✓ Tắt và bật lại nguồn bo mạch chính, sau đó kiểm tra bo mạch chính có bình thường không.
            """,
            checkEN: """
            ✓ Check system controller MCU is normal.
            ✓ Check the main board is normal.
            ✓ Power off on of the main board and then check main board is normal.
            """),
        InverterErrorDetail(
            id: "GT_GRID_PLL_RUN", name: "GRID PLLRUN FLT", lcdAliases: ["GRID PLL RUN FLT"],
            descriptionVI: "Lỗi này xảy ra khi vòng khóa pha (PLL) trong bộ converter không hoạt động đúng mặc dù bộ converter đang chạy (bộ tái sinh năng lượng).",
            descriptionEN: "This error occurs when the PLL in converter don't work properly despite of running the converter.",
            checkVI: """
            ✓ Kiểm tra nguồn 24V trong tủ điều khiển có bình thường không.
            ✓ Kiểm tra đèn LED trên bo cầu chì để xác nhận rơ le đang đóng (on).
            ✓ Kiểm tra nguồn 5V/±15V trên bo mạch chính có bình thường không.
            ✓ Kiểm tra SMPS trong biến tần và bo mạch chính có bình thường không.
            """,
            checkEN: """
            ✓ Check the 24V power in control panel is normal.
            ✓ Check the LED on fuse board for checking the relay is on.
            ✓ Check the 5V/±15V power in main board is normal.
            ✓ Check the SMPS in the inverter and main board is normal.
            """),
        InverterErrorDetail(
            id: "GT_INV_WD_FLT", name: "INV WD FAULT", lcdAliases: ["CP WATDOG", "CP WATCHDOG"],
            descriptionVI: "Lỗi này xảy ra khi DSP của biến tần bị bất thường.",
            descriptionEN: "This error occurs when the inverter DSP is abnormal.",
            checkVI: """
            ✓ Thay bo mạch chính bằng bo mới.
            """,
            checkEN: """
            ✓ Replace the main board to new one.
            """),
        InverterErrorDetail(
            id: "GT_SINCOS_ENC_ERR", name: "SINCOS ENC ERR", lcdAliases: ["ENC SINCOS FLT"],
            descriptionVI: "Với encoder loại tín hiệu SIN_COS, lỗi này xảy ra khi không có tín hiệu SIN_COS đầu vào hoặc động cơ không thể quay vì lý do nào đó dù đã điều khiển dòng điện cấp cho động cơ.",
            descriptionEN: "Case the encoder is SIN_COS signal type, this occurs when the SIN_COS signal is not input or the motor can't rotate for any reason despite of the current have been controlled for the motor.",
            checkVI: """
            ✓ Kiểm tra kết nối encoder hoặc encoder có bình thường không.
            ✓ Kiểm tra động cơ có quay khi tốc độ đặt của biến tần lớn hơn tốc độ bò (creep speed) không.
            ✓ Kiểm tra phanh động cơ đã mở và có tín hiệu xác nhận mở phanh đầu vào không.
            ✓ Kiểm tra bo mạch chính có bình thường không.
            """,
            checkEN: """
            ✓ Check the encoder connection or encoder is normal.
            ✓ Check the motor rotates if the inverter speed reference is more than the creep speed.
            ✓ Check the motor brake is open and the brake open confirm signal is input.
            ✓ Check the main board is normal.
            """),
        InverterErrorDetail(
            id: "GT_HEATSINK_FAN", name: "HEATSINK FAN FLT", lcdAliases: ["HEASINK FAN FLT"],
            descriptionVI: "Lỗi này xảy ra khi quạt tản nhiệt (heatsink fan) biến tần không hoạt động đúng trong khi biến tần đang chạy hoặc trong một khoảng thời gian sau khi chạy.",
            descriptionEN: "This error occurs when the inverter heatsink fan don't work properly during the inverter is running or for some period of time after running.",
            checkVI: """
            ✓ Kiểm tra kết nối giữa bo mạch chính biến tần và quạt tản nhiệt có bình thường không.
            ✓ Kiểm tra nguồn 24V trong tủ điều khiển có bình thường không.
            ✓ Kiểm tra quạt tản nhiệt sau khi nhấn nút reset trên bo mạch chính có hoạt động đúng không.
            """,
            checkEN: """
            ✓ Check the connection between the inverter main board and heatsink fan is normal.
            ✓ Check the 24V power in control panel is normal.
            ✓ Check the heatsink fan after pushing the reset button in the main board works properly.
            """),
        InverterErrorDetail(
            id: "GT_INNER_FAN", name: "INNER FAN FLT", lcdAliases: [],
            descriptionVI: "Lỗi này xảy ra khi quạt SMPS bên trong biến tần (bộ tái sinh năng lượng) không hoạt động đúng trong khi biến tần đang chạy hoặc trong một khoảng thời gian sau khi chạy.",
            descriptionEN: "This error occurs when the SMPS fan in the inverter don't work properly during the inverter is running or for some period of time after running.",
            checkVI: """
            ✓ Kiểm tra kết nối cáp giữa bo mạch chính và quạt bên trong có bình thường không.
            ✓ Kiểm tra kết nối cáp giữa SMPS và quạt bên trong có bình thường không.
            ✓ Kiểm tra mức nguồn cấp cho quạt bên trong tại SMPS có đạt 24V không.
            ✓ Kiểm tra quạt bên trong sau khi nhấn nút reset trên bo mạch chính có hoạt động đúng không.
            """,
            checkEN: """
            ✓ Check the cable connection between the main board and the inner fan is normal.
            ✓ Check the cable connection between the SMPS and the inner fan is normal.
            ✓ Check the inner fan power level in the SMPS is 24V.
            ✓ Check the inner fan after pushing the reset button in the main board works properly.
            """),
        InverterErrorDetail(
            id: "GT_CONV_OUTPUT", name: "CONV. OUTPUT FLT", lcdAliases: ["CONV OUTPUT FLT"],
            descriptionVI: "Có tín hiệu lệnh chạy đầu vào nhưng đầu ra bộ converter/biến tần gặp sự cố (không điều khiển được dòng cuộn kháng AC).",
            descriptionEN: "There is an operation signal input, but there is a problem in the inverter output.",
            checkVI: """
            ✓ Kiểm tra kết nối cáp giữa cuộn kháng AC đầu vào (input AC reactor) và đầu vào bộ converter có bình thường không.
            ✓ Kiểm tra đèn LED trên bo cầu chì để xác nhận rơ le đang đóng (on).
            ✓ Lỗi cũng xảy ra nếu bo kích cổng IGBT (gate board), cáp cảm biến dòng, cảm biến dòng hoặc offset dòng của bo mạch chính bị hỏng.
            """,
            checkEN: """
            ✓ Check the cable connection between the input ac reactor and converter input is normal.
            ✓ Check the LED on fuse board for checking the relay is on.
            ✓ It also occurs if the inverter gate board, current sensing cable, current sensor is defective or the main board current offset is defective.
            """),
        InverterErrorDetail(
            id: "GT_DATA_SET_ERR", name: "DATA SET ERR", lcdAliases: [],
            descriptionVI: "Lỗi này xảy ra khi cài đặt công suất biến tần (FACTORY → INVERTER CAPACIT) không chính xác.",
            descriptionEN: "This error occurs when the setting of FACTORY INVERTER CAPACIT is incorrect.",
            checkVI: """
            ✓ Kiểm tra cài đặt dữ liệu FACTORY → INVERTER CAPACIT.
            ✓ Kiểm tra loại bo mạch chính có đúng không.
            """,
            checkEN: """
            ✓ Check the data setting of the FACTORY INVERTER CAPACIT
            ✓ Check the main board type is correct.
            """),
        InverterErrorDetail(
            id: "GT_ELDI_SIGNAL_ERR", name: "ELDI SIGNAL ERR", lcdAliases: [],
            descriptionVI: "Lỗi này xảy ra khi tín hiệu ELDI không đưa vào biến tần ở chế độ cứu hộ tự động ARD (Auto Rescue Device) hoặc có tín hiệu ELDI đầu vào dù không ở chế độ ARD.",
            descriptionEN: "This error occurs when the ELDI signal not input to inverter at ARD (Auto Rescue Device) operation mode or the ELDI signal was input despite of not ARD operation mode.",
            checkVI: """
            ✓ Kiểm tra kết nối cáp giữa thiết bị cứu hộ ARD và bo mạch chính.
            ✓ Kiểm tra tín hiệu ELDI trong menu FACTORY I/O theo tài liệu biến tần.
            ✓ Kiểm tra thiết bị ARD có hoạt động đúng không.
            """,
            checkEN: """
            ✓ Check the cable connection between ARD device and the main board.
            ✓ Check the ELDI signal in FACTORY I/O menu with inverter manual.
            ✓ Check the ARD device works properly.
            """),
        InverterErrorDetail(
            id: "GT_ICR_CFM_FLT", name: "ICR CFM FAULT", lcdAliases: [],
            descriptionVI: "Lỗi này xảy ra khi tín hiệu xác nhận đầu vào của rơ le nạp sơ cấp (RE1) trên bo cầu chì không có trong lúc biến tần đang chạy.",
            descriptionEN: "This error occurs when the confirm input signal of relay (RE1) in fuse board is not input during the inverter is running.",
            checkVI: """
            ✓ Kiểm tra kết nối cáp giữa bo cầu chì và bo mạch chính.
            ✓ Kiểm tra nguồn 24V trong tủ điều khiển có bình thường không.
            ✓ Kiểm tra cài đặt dữ liệu FACTORY → INPUT VOLTAGE và FACTORY → ARD INPUT VOLT có đúng không.
            ✓ Kiểm tra dữ liệu BASIC → DCLINK VOLT: có bình thường không.
            ✓ Kiểm tra cầu chì trên bo cầu chì có bị đứt không.
            ✓ Kiểm tra bo mạch chính và bo công suất có bình thường không.
            """,
            checkEN: """
            ✓ Check the cable connection between the fuse board and the main board.
            ✓ Check the 24V power in the control panel is normal.
            ✓ Check the data setting of the FACTORY INPUT VOLTAGE and FACTORY→ ARD INPUT VOLT is correct.
            ✓ Check the BASIC DCLINK VOLT: data is normal.
            ✓ Check the fuse in the fuse board is broken.
            ✓ Check the main board and power board is normal.
            """),
        InverterErrorDetail(
            id: "GT_CP_ESTOP_FLT", name: "CP ESTOP FAULT", lcdAliases: [],
            descriptionVI: "Xảy ra khi tín hiệu dừng khẩn cấp (ESTOP) từ bộ điều khiển hệ thống không có đầu vào trong lúc đang điều khiển động cơ.",
            descriptionEN: "This occurs when the ESTOP signal from system controller is not input during controlling the motor.",
            checkVI: """
            ✓ Kiểm tra lỗi xảy ra ngay trước lỗi biến tần trong bộ điều khiển hệ thống.
            """,
            checkEN: """
            ✓ Check for an error that occurred just before the inverter error in the system controller.
            """)
    ]

    private static func normalize(_ s: String) -> String {
        s.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    // Dòng 3 dạng "1.CMD OFF ERR" hoặc "1. OC FAULT": bỏ số thứ tự rồi so tên
    static let wbList: [InverterErrorDetail] = all
    static func errors(for cabinet: ElevatorCabinetType) -> [InverterErrorDetail] {
        cabinet == .gt ? gtList : wbList
    }

    // Dò nhiều dòng LCD (đã sắp theo thứ tự ưu tiên), trả về dòng đầu tiên khớp.
    static func match(lines: [String], cabinet: ElevatorCabinetType) -> InverterErrorDetail? {
        for line in lines {
            if let m = match(line3: line, cabinet: cabinet) { return m }
        }
        return nil
    }

    static func match(line3: String, cabinet: ElevatorCabinetType) -> InverterErrorDetail? {
        let all = errors(for: cabinet)
        var text = line3.uppercased()
            .replacingOccurrences(of: "→", with: "")
            .replacingOccurrences(of: "▲", with: "")
            .replacingOccurrences(of: "▼", with: "")
            .trimmingCharacters(in: .whitespaces)
        // Bỏ mọi ký tự đầu dòng không phải chữ/số (con trỏ > , mũi tên, ký hiệu cờ, dấu cách...)
        // để lệch cột hay thêm con trỏ không làm hỏng việc dò số thứ tự "1."
        while let first = text.first, !(first.isLetter || first.isNumber) {
            text.removeFirst()
        }
        guard let numRange = text.range(of: #"^[0-9]{1,2}\.\s*"#, options: .regularExpression) else { return nil }
        text.removeSubrange(numRange)
        let key = normalize(text)
        guard key.count >= 4 else { return nil }
        // Khớp đúng tên trước
        if let exact = all.first(where: { e in ([e.name] + e.lcdAliases).contains { normalize($0) == key } }) {
            return exact
        }
        // LCD bị cắt chữ ở cột 20: tên trong bảng bắt đầu bằng phần hiện trên LCD
        if key.count >= 6 {
            return all.first(where: { e in ([e.name] + e.lcdAliases).contains { normalize($0).hasPrefix(key) } })
        }
        return nil
    }

    static func search(_ query: String, cabinet: ElevatorCabinetType) -> InverterErrorDetail? {
        let list = errors(for: cabinet)
        let key = normalize(query)
        guard !key.isEmpty else { return nil }

        // 1. Khớp chính xác tên hoặc alias trong đúng tủ
        if let exact = list.first(where: { e in
            ([e.name] + e.lcdAliases).contains { normalize($0) == key }
        }) {
            return exact
        }

        // 2. Khớp tiền tố trong đúng tủ
        if let prefix = list.first(where: { e in
            ([e.name] + e.lcdAliases).contains { normalize($0).hasPrefix(key) }
        }) {
            return prefix
        }

        // 3. Khớp chứa chuỗi con trong đúng tủ
        return list.first(where: { e in
            ([e.name] + e.lcdAliases).contains { normalize($0).contains(key) }
        })
    }
}
