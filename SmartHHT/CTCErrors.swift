import SwiftUI

// MARK: - TỦ CỬA CTC (DOOR CONTROLLER) — MÃ LỖI + HƯỚNG DẪN CHỈNH OPEN / CLOSE
// WB: P2 Door Controller Manual (bo CTW3S1), Appendix trang 33–37
// GT: Synchronous Door Controller Manual (bo DOOR INVERTER / GT-DINV), Appendix A trang 36–40

enum CTCErrorDatabase {
    // Tên rút gọn có thể hiện trên LCD của tủ CTC
    private static let aliases: [String: [String]] = [
        "OCFAULT": ["OC FLT"],
        "OLFAULT": ["OL FLT"],
        "UVFAULT": ["UV FLT"],
        "OVFAULT": ["OV FLT"],
        "LIMITFAULT": ["LIMIT FLT"],
        "CANFAULT": ["CAN FLT"],
        "VERSIONERR": ["VERSION ERROR"],
        "ENCHWERROR": ["ENC H/W ERR", "ENC HW ERROR", "ENC FLT", "ENC FAULT"],
        "IGBTERR": ["IGBT ERROR", "IGBT FLT", "IGBT FAULT"],
        "DOUBLEDIR": ["DOUBLE DIR ERR"],
        "STARTJAMFLT": ["START JAM FAULT", "START JAM"]
    ]

    private static func item(_ id: String, _ name: String, dVI: String, dEN: String, cVI: String, cEN: String) -> InverterErrorDetail {
        InverterErrorDetail(id: id, name: name, lcdAliases: aliases[id] ?? [],
                            descriptionVI: dVI, descriptionEN: dEN, checkVI: cVI, checkEN: cEN)
    }

    // ===================== WB (bo CTW3S1) =====================
    static let wb: [InverterErrorDetail] = [
        item("OCFAULT", "OC FAULT",
             dVI: "Quá dòng (Over Current) ở biến tần cửa.\nGiá trị OC LEVEL của bo CTW3S1 là 2.0[A].",
             dEN: "The CTW3S1 board's OC LEVEL is 2.0[A].",
             cVI: """
             1. Cài đặt động cơ có đúng không?
              Không → Sửa thông số động cơ (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT).
             2. Điều kiện lắp đặt cửa có đạt không?
              Không → Căn chỉnh lại cửa.
             3. Dây encoder có đấu đúng không?
              Không → Kiểm tra lại dây encoder.
             4. Cài đặt OC LEVEL có đúng không?
              Không → Sửa OC LEVEL (02 PROGRAM/04 FACTORY/14 OC LEVEL).
             5. Tất cả đều đúng → Thay bo CTW3S1.
             """,
             cEN: """
             1. Are the motor settings proper?
              NO → Modify the motor parameters (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT).
             2. Are the door installation conditions OK?
              NO → Readjust the door.
             3. Is the encoder wiring OK?
              NO → Check the encoder wirings.
             4. Is the OC LEVEL setting proper?
              NO → Modify the OC LEVEL. (02 PROGRAM/04 FACTORY/14 OC LEVEL)
             5. YES → Replace CTW3S1 BOARD
             """),
        item("OLFAULT", "OL FAULT",
             dVI: "Quá tải (Over Load) động cơ cửa.\nVới chiều lắp động cơ thông thường (bên trái), giá trị FWD DIRECT đặt là CLOSE.",
             dEN: "In the general motor installation direction (left), the FWD DIRECT value is set to CLOSE.",
             cVI: """
             1. Cài đặt động cơ có đúng không?
              Không → Sửa thông số động cơ (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT).
             2. Điều kiện lắp đặt cửa có đạt không?
              Không → Căn chỉnh lại cửa.
             3. FWD DIRECTION có đúng với chiều quay động cơ không?
              Không → Xem mục 4.2.1 ② phần kiểm tra trạng thái trước khi hiệu chỉnh (Calibration).
             4. Cài đặt OL TIME có đúng không?
              Không → Sửa OC LEVEL (02 PROGRAM/04 FACTORY/16 OC LEVEL).
             5. Tất cả đều đúng → Thay bo CTW3S1.
             """,
             cEN: """
             1. Are the motor settings proper?
              NO → Modify the motor parameters (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT).
             2. Are the door installation conditions OK?
              NO → Readjust the door.
             3. Is the FWD DIRECTION proper according to the motor operation direction?
              NO → 4.2.1 Refer to ② in the status Check Before Calibration section.
             4. Is the OL TIME setting proper?
              NO → Modify the OC LEVEL. (02 PROGRAM/04 FACTORY/16 OC LEVEL)
             5. YES → Replace CTW3S1 BOARD
             """),
        item("UVFAULT", "UV FAULT",
             dVI: "Thấp áp (Under Voltage): điện áp DC LINK dưới DC210V thì báo UV FLT.\nĐiện áp DC đo giữa 2 điện trở R69 và R72 bằng điện áp DC link (đo điện áp P–N).",
             dEN: "LINK voltage is below DC210V, a UV FLT occurs.\nDC voltage between R69 and R72 resistors is the same as the voltage of the DC link.\n(Measure the DC voltage (P N voltage).)",
             cVI: """
             1. Cầu chì F6 trên bo CTW3S1 có bình thường không?
              Không → Thay cầu chì F6 (250V, 10A).
             2. Điện áp chân #1 và #4 của giắc CN_T2 có đúng không?
              Không → Nếu điện áp vào không phải AC 220V, kiểm tra nguyên nhân.
             3. Giá trị 01 MONITOR/01 BASIC/DCLINK VOLT có đúng không (khoảng 290V~310V)?
              Không → Chỉnh DC LINK SCALE (02 PROGRAM/04 FACTORY/03 DC_LINK_SCALE).
             4. Tất cả đều đúng → Thay bo CTW3S1.
             """,
             cEN: """
             1. If the DC Is the CTW3S1 board's F6 FUSE proper?
              NO → Replace the F6 FUSE (250V,10A)
             2. Are the voltages of CN T2 Pin #1 and #4 proper?
              NO → If the input voltage is not AC 220V, check the cause.
             3. Is the 01 MONITOR/01 BASIC / DCLINK VOLT value Proper? (about 290V~310V)?
              NO → Adjust the DC LINK SCALE. (02 PROGRAM/04 FACTORY/03 DC_LINK_SCALE)
             4. YES → Replace CTW3S1 BOARD
             """),
        item("OVFAULT", "OV FAULT",
             dVI: "Quá áp (Over Voltage): điện áp DC LINK vượt DC380V thì báo OV FLT.",
             dEN: "If the DC LINK voltage is above DC380V, OV FLT occurs.",
             cVI: """
             1. Điện áp chân #1 và #4 của giắc CN_T2 có đúng không?
              Không → Nếu điện áp vào không phải AC 220V, kiểm tra nguyên nhân.
             2. Giá trị 01 MONITOR/01 BASIC/DCLINK VOLT có đúng không (khoảng 290V~310V)?
              Không → Chỉnh DC LINK SCALE (02 PROGRAM/04 FACTORY/03 DC_LINK_SCALE).
             3. Tất cả đều đúng → Thay bo CTW3S1.
             """,
             cEN: """
             1. Are the voltages of CN T2 Pin #1 and #4 proper?
              NO → If the input voltage is not AC 220V, check the cause.
             2. Is the 01 MONITOR/01 BASIC / DCLINK VOLT value Proper? (about 290V~310V)?
              NO → Adjust the DC LINK SCALE. (02 PROGRAM/04 FACTORY/03 DC_LINK_SCALE)
             3. YES → Replace CTW3S1 BOARD
             """),
        item("LIMITFAULT", "LIMIT FAULT",
             dVI: "Lỗi công tắc giới hạn cửa (CLL: giới hạn đóng, OPL: giới hạn mở).",
             dEN: "",
             cVI: """
             1. Dây giắc CN7 và CN8 có cắm đúng không?
              Không → Kiểm tra lại dây.
             2. Tín hiệu công tắc CLL và OPL có ra đúng không?
              Không → Thay công tắc giới hạn bị hỏng.
             3. Tất cả đều đúng → Thay bo CTW3S1.
             """,
             cEN: """
             1. Are the CN7 and CN8 connector wirings OK?
              NO → Check the wirings
             2. Are the CLL and OPL switch signals outputted properly?
              NO → Replace the faulty limit switch.
             3. YES → Replace CTW3S1 BOARD
             """),
        item("CANFAULT", "CAN FAULT",
             dVI: "Lỗi truyền thông CAN giữa bo cửa và tủ điều khiển.\nTrước khi thay bo, lắp lõi ferrite vào dây giắc CN_T9 và đi dây này tách xa dây động lực U, V, W của động cơ.",
             dEN: "Before replacing the board, first apply the ferrite core to the CN_T9 connector line and separate it from the motor UVW line.",
             cVI: """
             1. Dây giắc CN_T9 trên bo CTW3S1 có đúng không?
              Không → Kiểm tra lại dây.
             2. Giắc truyền thông CAN ở tủ điều khiển có đấu đúng không?
              Không → Kiểm tra lại dây.
             3. Nhấn reset công tắc S1 trên bo CTW3S1, CAN FLT có còn không?
              Không còn → Đã xử lý xong (tiếp tục theo dõi).
             4. Vẫn còn lỗi → Thay bo CTW3S1.
             """,
             cEN: """
             1. Is the CTW3S1 board's CN_T9 wiring proper?
              NO → Check the wirings.
             2. Is the CAN communication connector of the control panel wired properly?
              NO → Check the wirings.
             3. Does a CAN FLT occur after resetting the S1 switch of the CTW3S1 board?
              NO → Troubleshooting
             4. YES → Replace CTW3S1 BOARD
             """),
        item("VERSIONERR", "VERSION ERR",
             dVI: "Lỗi phiên bản phần mềm / dữ liệu bo cửa.",
             dEN: "",
             cVI: """
             1. Bo CTW3S1 đã được cập nhật phần mềm chưa?
              Chưa → Kiểm tra đấu dây.
             2. Đã cập nhật → Khởi tạo lại thông số (02 PROGRAM/04 FACTORY/30 INT_EEPROM) rồi cài lại thông số động cơ.
             """,
             cEN: """
             1. Is the CTW3S1 board updated?
              NO → Check the wiring
             2. YES → Modify the motor parameters (02 PROGRAM/04 FACTORY / 30 INT_EEPROM)
             """),
        item("ENCHWERROR", "ENC H/W ERROR",
             dVI: "Lỗi phần cứng encoder (ENC FLT).\nVới chiều lắp động cơ bên trái, FWD Direct là CLOSE. Nếu đã thay bo CTW3S1 mà vẫn lỗi thì thay động cơ.",
             dEN: "In the motor installation direction (left), the FWD Direct value is CLOSE. If the problem persists after replacing the CTW3S1 board, replace the motor.",
             cVI: """
             1. Dây giắc CN4 trên bo CTW3S1 có đúng không?
              Không → Kiểm tra lại dây.
             2. Cửa có bị kẹt cơ khí hoặc bị giữ lại không?
              Có → Loại bỏ nguyên nhân làm cửa bị kẹt / bị giữ.
             3. 02 PROGRAM/04 FACTORY/21 ENC DIRECTION có đang là AB ORDER không?
              Không → Đổi 21 ENC DIRECTION sang AB ORDER.
             4. Đang là AB ORDER → Đổi 21 ENC DIRECTION sang BA ORDER.
              Hết ENC_FLT → Đã xử lý xong.
              Vẫn còn lỗi → Thay bo CTW3S1.
             """,
             cEN: """
             1. Is the CTW3S1 board's CN4 wiring proper?
              NO → Check the wirings.
             2. Is the door mechanically stuck or fixed?
              NO → Remove the cause of the stuck or fixed door.
             3. Is the 02 PROGRAM/04 FACTORY/21 ENC DIRECTION value AB ORDER?
              NO → Change the 02 PROGRAM/04 FACTORY/21 ENC DIRECTION value to AB ORDER.
             4. YES → Change the 02 PROGRAM/04 FACTORY/21 ENC DIRECTION value to BA ORDER.
              Is the ENC_FLT solved?
              YES → Troubleshooting
              NO → Replace CTW3S1 BOARD
             """),
        item("IGBTERR", "IGBT ERR",
             dVI: "Lỗi IGBT của biến tần cửa.",
             dEN: "",
             cVI: "Cần xác định module IPM bị hỏng hay các mạch liên quan (mạch tín hiệu kích GATE, mạch nguồn SMPS) bị hỏng. Việc này cần kỹ thuật viên đã được công ty đào tạo bảo trì hỗ trợ. Nếu không có hỗ trợ thì thay bo CTW3S1.",
             cEN: "Determine whether the IPM malfunctions or the relevant circuits (gate signal related, SMPS related) malfunctions. This requires technical support from an engineer who received the maintenance training provided by the company. If no support is available, then replace the CTW3S1 board."),
        item("DOUBLEDIR", "DOUBLE DIR",
             dVI: "Nhận cùng lúc cả lệnh mở và lệnh đóng cửa qua truyền thông CAN.",
             dEN: "",
             cVI: "Cả tín hiệu mở và đóng cửa đến cùng lúc qua truyền thông CAN. Nhấn nút reset (S1) trên bo CTW3S1 để reset bo, hoặc nếu nghi tiếp xúc kém thì cắm lại giắc CN_T9. Đã xử lý mà vẫn báo DOUBLE DIR thì kiểm tra các tín hiệu liên quan ở tủ điều khiển. Nếu tủ điều khiển không có vấn đề thì thay bo CTW3S1.",
             cEN: "Both opening and closing signals arrived at the same time via CAN communication. Press the reset button (S1) on the CTW3S1 board to reset the board or, if you suspect a contact failure, reconnect the CN_T9 connector. If the double dir error persists after troubleshooting, then check the related signals at the control panel. If there is no problem, then replace the CTW3S1 board."),
        item("STARTJAMFLT", "START JAM FLT",
             dVI: "Kẹt cửa khi bắt đầu mở (thường do móc khoá cửa: Hook base / Hook plate).\nVới chiều lắp động cơ bên trái, FWD Direct là CLOSE. Nếu đã thay bo CTW3S1 mà vẫn lỗi thì thay động cơ.",
             dEN: "In the motor installation direction (left), the FWD Direct value is CLOSE. If the problem persists after replacing the CTW3S1 board, replace the motor.",
             cVI: """
             1. Khi mở cửa, Hook base có bị kẹt cơ khí với Hook plate không?
              Có → Căn chỉnh để Hook base và Hook plate không kẹt vào nhau.
             2. Cài đặt động cơ có đúng không?
              Không → Sửa thông số động cơ (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT).
             3. Giá trị MIN/MAX của encoder có nằm trong dải bình thường không?
              Không → Xem mục 4.2.2 cài đặt dữ liệu MIN/MAX của encoder.
             4. FWD DIRECTION có đúng với chiều quay động cơ không?
              Không → Xem mục 4.2.1 ② phần kiểm tra trạng thái trước khi hiệu chỉnh.
             5. Điều kiện lắp đặt cửa có đạt không?
              Không → Căn chỉnh lại cửa.
             6. Tất cả đều đúng → Thay bo CTW3S1.
             """,
             cEN: """
             1. During the opening operation, is the hook base mechanically stuck with the Hook plate?
              YES → Adjust it so that the hook base and the hook plate are not stuck with each other mechanically.
             2. Are the motor settings proper?
              NO → Modify the motor parameters (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT).
             3. Are the encoder's MIN/MAX values in the normal range?
              NO → 4.2.2 Refer to the Configuring Encoder MIN/MAX Data section.
             4. Is the FWD DIRECTION proper according to the motor operation direction?
              NO → 4.2.1 Refer to ② in the Status Check Before Calibration section.
             5. Are the door installation conditions OK?
              NO → Readjust the door.
             6. YES → Replace the CTW3S1 board.
             """)
    ]

    // ===================== GT (bo DOOR INVERTER / GT-DINV) =====================
    static let gt: [InverterErrorDetail] = [
        item("OCFAULT", "OC FAULT",
             dVI: "Quá dòng (Over Current) ở biến tần cửa.\nGiá trị mặc định OC LEVEL của bo DOOR INVERTER là 2.0 [A].",
             dEN: "The default value of the OC level of the DOOR INVERTER BOARD is 2.0 [A].",
             cVI: """
             1. Cài đặt động cơ có đúng không?
              Không → Sửa thông số động cơ (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT).
             2. Lắp đặt cửa có vấn đề gì không?
              Có → Căn chỉnh lại cửa.
             3. Dây encoder có đấu đúng không?
              Không → Kiểm tra lại dây encoder.
             4. Giá trị OC LEVEL có đúng không?
              Không → Sửa OC LEVEL.
             5. Tất cả đều đúng → Thay bo biến tần cửa (DOOR INVERTER BOARD).
             """,
             cEN: """
             1. Is the motor setting correct?
              No → Modify the motor parameters. (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT)
             2. Is there no problem in the door installation?
              No → Readjust the door.
             3. Is the encoder wiring correct?
              No → Check the encoder wiring.
             4. Is the OC LEVEL value correct?
              No → Modify the OC LEVEL.
             5. Yes → Replace the DOOR NVERTER BOARD.
             """),
        item("OLFAULT", "OL FAULT",
             dVI: "Quá tải (Over Load) động cơ cửa.\nVới chiều lắp động cơ thông thường (bên trái), giá trị FWD DIRECT là CLOSE.",
             dEN: "In the normal motor installation direction (left), the FWD DIRECT value is CLOSE.",
             cVI: """
             1. Cài đặt động cơ có đúng không?
              Không → Sửa thông số động cơ (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT).
             2. Lắp đặt cửa có vấn đề gì không?
              Có → Căn chỉnh lại cửa.
             3. FWD DIRECTION có đúng với chiều quay động cơ không?
              Không → Xem mục 4.2.1 ② trạng thái trước khi hiệu chỉnh (Calibration).
             4. Giá trị OL TIME có đúng không?
              Không → Sửa OC LEVEL.
             5. Tất cả đều đúng → Thay bo biến tần cửa (DOOR INVERTER BOARD).
             """,
             cEN: """
             1. Is the motor setting correct?
              No → Modify the motor parameters. (02 PROGRAM/03 MOTOR/11 MOTOR_SELECT)
             2. Is there no problem in the door installation?
              No → Readjust the door.
             3. Is the FWD DIRECTION value normal according to the motor driving direction?
              No → 4.2.1. See ② in the pre calibration status.
             4. Is the OL TIME value correct?
              No → Modify the OC LEVEL.
             5. Yes → Replace the DOOR NVERTER BOARD.
             """),
        item("UVFAULT", "UV FAULT",
             dVI: "Thấp áp (Under Voltage): báo UV FLT khi điện áp DC link dưới DC210V.\nĐiện áp DC đo được trên R69 và R72 bằng điện áp DC link.",
             dEN: "UV FLT occurs when the DC link voltage is below DC210V.\nThe measured DC voltage values of R69 and R72 and the voltage value of DC link are the same.",
             cVI: """
             1. Cầu chì F6 trên bo CTC-3 có bình thường không?
              Không → Thay cầu chì (250V, 10A).
             2. Điện áp chân 1 và 4 của giắc CN_T2 có bình thường không?
              Không → Nếu điện áp vào không phải AC 220V, kiểm tra nguyên nhân.
             3. Giá trị 01 MONITOR/01 BASIC/DCLINK_VOLT có nằm trong 290V~310V không?
              Không → Chỉnh DC LINK SCALE.
             4. Tất cả đều đúng → Thay bo biến tần cửa (DOOR INVERTER BOARD).
             """,
             cEN: """
             1. Is F6 FUSE of CTC-3 Board normal?
              No → Replace the fuse. (250V, 10A)
             2. Are the voltages in pins 1 and 4 of CN_T2 normal?
              No → If the input voltage is not AC 220V, check the cause.
             3. Are 01 MONITOR/01 BASIC/DCLINK_VOLT values normal within 290V~310V?
              No → Adjust Dc LINK SCALE.
             4. Yes → Replace the DOOR NVERTER BOARD.
             """),
        item("OVFAULT", "OV FAULT",
             dVI: "Quá áp (Over Voltage): báo OV FLT khi điện áp DC link vượt DC380V.",
             dEN: "OV FLT occurs when the DC link voltage is above DC380V.",
             cVI: """
             1. Điện áp chân 1 và 4 của giắc CN_T2 có bình thường không?
              Không → Nếu điện áp vào không phải AC 220V, kiểm tra nguyên nhân.
             2. Giá trị 01 MONITOR/01 BASIC/DCLINK_VOLT có bình thường (trong khoảng 310V) không?
              Không → Chỉnh DC LINK SCALE.
             3. Tất cả đều đúng → Thay bo biến tần cửa (DOOR INVERTER BOARD).
             """,
             cEN: """
             1. Are the voltages in pins 1 and 4 of CN_T2 normal?
              No → If the input voltage is not AC 220V, check the cause.
             2. Are 01 MONITOR/01 BASIC/DCLINK_VOLT values normal within 310V?
              No → Adjust Dc LINK SCALE.
             3. Yes → Replace the DOOR NVERTER BOARD.
             """),
        item("LIMITFAULT", "LIMIT FAULT",
             dVI: "Lỗi công tắc giới hạn cửa (CLL: giới hạn đóng, OPL: giới hạn mở).",
             dEN: "",
             cVI: """
             1. Dây giắc CN7, CN8 có bình thường không?
              Không → Kiểm tra lại dây.
             2. Tín hiệu công tắc CLL và OPL có ra bình thường không?
              Không → Thay công tắc giới hạn bị hỏng.
             3. Tất cả đều đúng → Thay bo biến tần cửa (DOOR INVERTER BOARD).
             """,
             cEN: """
             1. Are CN7, CN9 connector wirings normal?
              No → Check the wiring.
             2. Are CLL and OPL switch signals normally output?
              No → Replace an abnormal limit switch.
             3. Yes → Replace the DOOR INVERTER BOARD.
             """),
        item("CANFAULT", "CAN FAULT",
             dVI: "Lỗi truyền thông CAN giữa bo cửa và tủ điều khiển.\nTrước khi thay bo, lắp lõi ferrite vào dây nối giắc CN_T9 rồi đi dây tách xa dây U, V, W của động cơ.",
             dEN: "Before replacing the board, apply the ferrite core to CN_9 connector connection line and then separate it from the motor UVW line.",
             cVI: """
             1. Dây giắc CN_T9 trên bo DOOR INVERTER / GT-DINV có đúng không?
              Không → Kiểm tra lại dây.
             2. Giắc truyền thông CAN ở tủ điều khiển có cắm bình thường không?
              Không → Kiểm tra lại dây.
             3. Reset công tắc S1 trên bo DOOR INVERTER / GT-DINV, CAN FLT có còn không?
              Không còn → Đã xử lý xong.
             4. Vẫn còn lỗi → Thay bo biến tần cửa (DOOR INVERTER BOARD).
             """,
             cEN: """
             1. Is CN_T9 wiring of DOOR INVERTER / GT-DINV Board correct?
              No → Check the wiring.
             2. Is the CAN communication connector for the control panel normally connected?
              No → Check the wiring.
             3. Does CAN FLT occur after resetting S1 switch of DOOR INVERTER / GT-DINV Board?
              No → Resolve the problem.
             4. Yes → Replace the DOOR NVERTER BOARD.
             """),
        item("VERSIONERR", "VERSION ERR",
             dVI: "Lỗi phiên bản phần mềm / dữ liệu bo cửa.",
             dEN: "",
             cVI: """
             1. Bo DOOR INVERTER / GT-DINV đã được cập nhật phần mềm chưa?
              Chưa → Kiểm tra đấu dây.
             2. Đã cập nhật → Cài lại thông số động cơ.
             """,
             cEN: """
             1. Is the DOOR INVERTER / GT-DINV BOARD updated?
              No → Check the wiring.
             2. Yes → Modify the motor parameters.
             """),
        item("ENCHWERROR", "ENC H/W ERROR",
             dVI: "Lỗi phần cứng encoder (ENC FLT).\nVới chiều lắp động cơ bên trái, FWD DIRECT đặt là CLOSE. Nếu đã thay bo mà vẫn lỗi thì thay động cơ.",
             dEN: "In the motor installation direction(left), FWD DIRECT is set to CLOSE.\nIf the problem continues after replacing the board, replace the motor.",
             cVI: """
             1. Dây giắc CN4 trên bo DOOR INVERTER / GT-DINV có đúng không?
              Không → Kiểm tra lại dây.
             2. Cửa có bị kẹt cơ khí hoặc bị giữ lại không?
              Có → Loại bỏ nguyên nhân gây kẹt / giữ cửa.
             3. 02 PROGRAM/04 FACTORY/21 ENC DIRECTION có đang là AB ORDER không?
              Không → Đổi 21 ENC DIRECTION sang AB ORDER.
             4. Đang là AB ORDER → Đổi 21 ENC DIRECTION sang BA ORDER.
              Hết ENC FLT → Đã xử lý xong.
              Vẫn còn lỗi → Thay bo biến tần cửa (DOOR INVERTER BOARD).
             """,
             cEN: """
             1. Is CN4 wiring of DOOR INVERTER / GT-DINV BOARD correct?
              No → Check the wiring.
             2. Is there mechanical jamming or door restraint?
              No → Remove the causes of jamming and restraint.
             3. Are 02 PROGRAM/04 FACTORY/21 ENC DIRECTION items AB ORDER?
              No → (Modify it to AB ORDER in 02 PROGRAM/04 FACTORY/21 ENC DIRECTION.
             4. Yes → Modify it to BA ORDER in 02 PROGRAM/04 FACTORY/21 ENC DIRECTION.
              Is the ENC FLT released?
              No → Replace the DOOR INVERTER BOARD.
              Yes → Resolve the problem.
             """),
        item("IGBTERR", "IGBT ERR",
             dVI: "Lỗi IGBT của biến tần cửa.",
             dEN: "",
             cVI: "Cần xác định module IPM bị hỏng hay các mạch liên quan (mạch tín hiệu kích GATE, mạch nguồn SMPS) bị hỏng. Việc này cần nhân viên đã được trụ sở chính đào tạo hỗ trợ kỹ thuật. Nếu không có hỗ trợ thì thay bo GT-DINV.",
             cEN: "It is necessary to determine whether IPM has failed or the related circuits (GATE SIGNAL-related, SMPS-related) have failed. This requires technical support from personnel trained at the head office. If no support is available, then replace GT-DINV Board."),
        item("DOUBLEDIR", "DOUBLE DIR",
             dVI: "Nhận cùng lúc cả lệnh mở và lệnh đóng cửa qua truyền thông CAN.",
             dEN: "",
             cVI: "Nhận cả tín hiệu mở và đóng cửa qua truyền thông CAN. Nhấn nút Reset (S1) trên bo GT-DINV để reset, hoặc nếu nghi tiếp xúc kém thì cắm lại giắc CN_T9. Đã xử lý mà vẫn báo DOUBLE DIR thì kiểm tra tín hiệu ở tủ điều khiển; nếu tủ điều khiển không lỗi thì thay bo GT-DINV.",
             cEN: "Both opening and closing signals are received through CAN communication. Press the Reset(S1) button on the GT-DINV BOARD to reset or if suspected of contact failure, connect the CN_T9 connector again. After taking necessary actions, if the DOUBLE DIR error continues, check the signal in the control panel, and if there is no error, replace the GT-DINV Board."),
        item("STARTJAMFLT", "START JAM FLT",
             dVI: "Kẹt cửa khi bắt đầu mở (thường do móc khoá cửa: Hook base / Hook plate).\nVới chiều lắp động cơ bên trái, FWD DIRECT đặt là CLOSE. Nếu đã thay bo mà vẫn lỗi thì thay động cơ.",
             dEN: "In the motor installation direction(left), FWD DIRECT is set to CLOSE.\nIf the problem continues after replacing the board, replace the motor.",
             cVI: """
             1. Khi mở cửa, Hook base hoặc Hook plate có bị kẹt cơ khí không?
              Có → Căn chỉnh để Hook base / Hook plate không bị kẹt cơ khí.
             2. Cài đặt động cơ có đúng không?
              Không → Sửa thông số động cơ.
             3. Giá trị MIN/MAX của encoder có nằm trong dải bình thường không?
              Không → Xem mục 4.2.2 cài đặt dữ liệu MIN, MAX của encoder.
             4. FWD DIRECTION có đúng với chiều quay động cơ không?
              Không → Xem mục 4.2.1 ② kiểm tra trạng thái trước khi hiệu chỉnh.
             5. Lắp đặt cửa có vấn đề gì không?
              Có → Căn chỉnh lại cửa.
             6. Tất cả đều đúng → Thay bo biến tần cửa (DOOR INVERTER BOARD).
             """,
             cEN: """
             1. Were the hook base or hook plate jammed mechanically during open operation?
              Yes → Make adjustments so that mechanical jamming of hook base or the hook plate does not occur.
             2. Is the motor setting correct?
              No → Modify the motor parameters.
             3. Is the encoder MIN/MAX in the normal range?
              No → Refer to 4.2.2 Encoder MIN, MAX Data Setting.
             4. Is the FWD DIRECTION value normal according to the motor driving direction?
              No → Refer to ② in 4.2.1. Checking Status Before Calibration.
             5. Is there no problem in the door installation?
              No → Readjust the door.
             6. Yes → Replace the DOOR INVERTER BOARD.
             """)
    ]

    static func errors(for cabinet: ElevatorCabinetType) -> [InverterErrorDetail] {
        cabinet == .gt ? gt : wb
    }

    static func detail(id: String, cabinet: ElevatorCabinetType) -> InverterErrorDetail? {
        errors(for: cabinet).first { $0.id == id }
    }

    private static func normalize(_ s: String) -> String {
        s.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    // Dò dòng 3 và dòng 4. Số thứ tự đầu dòng ("1.") có hay không đều được.
    static func match(lines: [String], cabinet: ElevatorCabinetType) -> InverterErrorDetail? {
        let list = errors(for: cabinet)
        for line in lines {
            var text = line.uppercased()
                .replacingOccurrences(of: "→", with: "")
                .replacingOccurrences(of: "▲", with: "")
                .replacingOccurrences(of: "▼", with: "")
                .trimmingCharacters(in: .whitespaces)
            if let numRange = text.range(of: #"^[0-9]{1,2}\.\s*"#, options: .regularExpression) {
                text.removeSubrange(numRange)
            }
            let key = normalize(text)
            guard key.count >= 4 else { continue }
            func names(_ e: InverterErrorDetail) -> [String] { ([e.name] + e.lcdAliases).map(normalize) }
            if let e = list.first(where: { names($0).contains(key) }) { return e }
            // Tên lỗi đứng đầu dòng, phía sau còn chữ / số khác
            if let e = list.first(where: { names($0).contains { $0.count >= 5 && key.hasPrefix($0) } }) { return e }
            // LCD bị cắt chữ ở cột 20
            if key.count >= 6, let e = list.first(where: { names($0).contains { $0.hasPrefix(key) } }) { return e }
        }
        return nil
    }

    static func search(_ query: String, cabinet: ElevatorCabinetType) -> InverterErrorDetail? {
        let key = normalize(query)
        guard !key.isEmpty else { return nil }
        return errors(for: cabinet).first { e in ([e.name] + e.lcdAliases).contains { normalize($0).contains(key) } }
    }
}
