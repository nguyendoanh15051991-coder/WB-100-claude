import SwiftUI

// MARK: - MÃ LỖI BIẾN TẦN (WBVF INVERTER — 2. MONITOR / 1.3 ERROR)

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
    // Khối kiểm tra encoder dùng chung cho nhiều lỗi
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

    private static func normalize(_ s: String) -> String {
        s.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    // Dòng 3 dạng "1.CMD OFF ERR" hoặc "1. OC FAULT": bỏ số thứ tự rồi so tên
    // Tủ GT chưa có bảng lỗi biến tần riêng: mã lỗi giống WB nên dùng nguyên bảng WB
    static let wbList: [InverterErrorDetail] = all
    static let gtList: [InverterErrorDetail] = all
    static func errors(for cabinet: ElevatorCabinetType) -> [InverterErrorDetail] {
        cabinet == .gt ? gtList : wbList
    }

    static func match(line3: String, cabinet: ElevatorCabinetType) -> InverterErrorDetail? {
        let all = errors(for: cabinet)
        var text = line3.uppercased()
            .replacingOccurrences(of: "→", with: "")
            .replacingOccurrences(of: "▲", with: "")
            .replacingOccurrences(of: "▼", with: "")
            .trimmingCharacters(in: .whitespaces)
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
        let all = errors(for: cabinet)
        let key = normalize(query)
        guard !key.isEmpty else { return nil }
        return all.first(where: { e in ([e.name] + e.lcdAliases).contains { normalize($0).contains(key) } })
    }
}
