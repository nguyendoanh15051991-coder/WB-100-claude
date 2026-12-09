import SwiftUI
import Combine
import CoreBluetooth
import AVFoundation
import ReplayKit

class HyundaiBLEManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var isConnected = false
    @Published var isScanning = false
    @Published var statusText = "Offline"
    @Published var currentRSSI: Int = 0
    @Published var discoveredDevices: [BLEDeviceItem] = []
    @Published var cabinetType: ElevatorCabinetType = .wb {
        didSet {
            reEvaluateCurrentError()
        }
    }
    @Published var projectNo: String = "--"
    @Published var maxFloor: String = "--"
    @Published var elSpeed: String = "--"
    @Published var inputBits: [String: [String]] = [:]
    @Published var detectedError: ElevatorErrorDetail? = nil
    @Published var manualErrorSearch: String = ""
    @Published var historyLine3Only: Bool = false {
        didSet {
            if historyLine3Only && inverterErrorMode { inverterErrorMode = false }
            if historyLine3Only && ctcFaultMode { ctcFaultMode = false }
            detectedError = nil
            scanErrorsFromLCD()
        }
    }
    // Nút "Fault CTC": dò mã lỗi tủ cửa CTC ở dòng 3 và 4, chú thích theo WB / GT đang chọn
    @Published var detectedCTCErrorID: String? = nil
    @Published var ctcFaultMode: Bool = false {
        didSet {
            if ctcFaultMode && historyLine3Only { historyLine3Only = false }
            if ctcFaultMode && inverterErrorMode { inverterErrorMode = false }
            detectedCTCErrorID = nil
            if !manualErrorSearch.isEmpty {
                searchErrorManual(manualErrorSearch)
            } else {
                scanErrorsFromLCD()
            }
        }
    }
    // Nút "Inverter Error": dò mã lỗi biến tần ở dòng 3 (ví dụ "1.CMD OFF ERR")
    @Published var detectedInverterError: InverterErrorDetail? = nil
    @Published var inverterErrorMode: Bool = false {
        didSet {
            if inverterErrorMode && historyLine3Only { historyLine3Only = false }
            if inverterErrorMode && ctcFaultMode { ctcFaultMode = false }
            detectedInverterError = nil
            if !manualErrorSearch.isEmpty {
                searchErrorManual(manualErrorSearch)
            } else {
                scanErrorsFromLCD()
            }
        }
    }

    // HRGC-IGC5: chỉ tự dò mã S001-S999 khi tab được chọn
    @Published var detectedGroupParam: GroupParamMatch? = nil
    private var isGroupScanEnabled = false
    private var isGroupModeOnBLE = false // chỉ dùng trên bleQueue
    private var useHRGCKeys = false
    private var pendingGroupParam: GroupParamMatch?
    private var groupParamWork: DispatchWorkItem?
    // Mô phỏng cửa thang: nil khi thang không ở chế độ auto
    @Published var liftSim: LiftSimState? = nil
    // Trạng thái cửa đọc được gần nhất, dùng khi bật "Luôn hiện" mô phỏng cửa ngoài chế độ auto
    @Published var liftSimPreview = LiftSimState(floor: "--", motion: .closed, direction: nil, isMoveMode: false)
    private var hideLiftSimWork: DispatchWorkItem?
    private var lastDirectionSeen: Date = .distantPast
    // Quy đổi số thứ tự tầng → nhãn tầng (B2, B1, 1...) học từ màn hình trạng thái
    private var floorLabelMap = FloorLabelMap()
    private let enableHeartbeat = true
    @Published var isSlowBoard: Bool = false
    private var lastTxTimestamp: Date = .distantPast

    // Trạng thái bắt tay bảo mật 7 bước chuẩn Hyundai (Bd_Legacy_BT2 + libLegacy_Session)
    private enum HandshakePhase {
        case idle
        case waitingSessionVerify // Bước 2-3: Đã gửi 8 byte Challenge, chờ dongle xác thực (timeout 450ms)
        case waitingPcbInfo       // Bước 4-6: Đã gửi "OK" + 22 byte PCB Info, chờ 28 byte "WBMAIN..." (timeout 800ms)
        case established          // Bước 7: Hoàn tất, chạy giao thức LCD 100ms
    }
    private var handshakePhase: HandshakePhase = .idle
    private var handshakeBuffer = Data()
    private var handshakeTimeoutWork: DispatchWorkItem?

    // Hàng đợi truyền nhận BLE chuẩn Android (mỗi 100ms 1 byte, ghi có phản hồi .withResponse)
    private var rxPending = Data()
    private var txQueue: [Data] = []
    private var writeInFlight = false
    private var writeInFlightSince: Date = .distantPast

    let lcd = LCDDisplayModel()
    private(set) var line1: String = "  HYUNDAI ELEVATOR  "
    private(set) var line2: String = "      VIET NAM      "
    private(set) var line3: String = "   SMART HHT PRO    "
    private(set) var line4: String = "PRESS SCAN TO START "
    private var screenBuffer: [[Character]] = Array(
        repeating: Array(repeating: Character(" "), count: HyundaiHHTProtocol.lcdCols),
        count: HyundaiHHTProtocol.lcdRows
    )
    private var rawByteRow0: [UInt8] = Array(repeating: 0x20, count: HyundaiHHTProtocol.lcdCols)
    private var caretX: Int = 0
    private var caretY: Int = 0
    private var clearErrorWork: DispatchWorkItem?
    private var flushScheduled = false
    private var isStreaming = false
    private var lastAdvUpdate: [UUID: Date] = [:]
    private let lcdFlushInterval: TimeInterval = 0.03
    private let bleQueue = DispatchQueue(label: "com.hyundai.hht.bleQueue", qos: .userInteractive)
    private var centralManager: CBCentralManager!
    private var connectedPeripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var readCharacteristic: CBCharacteristic?
    private var heartbeatTimer: DispatchSourceTimer?
    private var rssiTimer: DispatchSourceTimer?
    private var currentKey: UInt8 = HyundaiHHTProtocol.keyNUL
    private var isFingerDown: Bool = false
    private var keyDownTimestamp: Date = .distantPast
    // Giao thức phím theo loại tủ (chỉ dùng trên bleQueue):
    // - Bo chính gửi mã xác nhận (mã dự án) -> giữ giao thức cũ, rất nhạy, không đổi.
    // - Không có mã dự án (tủ nhóm HRGC...) -> mỗi lần ấn gửi đúng 1 byte phím, sau đó luôn có byte 0x00,
    //   chỉ lặp phím khi giữ lâu.
    private var mainBoardConfirmed = false
    private var useTapKeys = false
    private var tapQueue: [UInt8] = []          // các lần ấn đang chờ gửi (mỗi lần = 1 byte phím)
    private var nulSinceKey = 99                // số byte 0x00 đã gửi/xếp hàng kể từ byte phím gần nhất
    private let tapMinNulGap = 2                // tối thiểu 2 byte 0x00 giữa hai lần ấn
    private let tapHoldRepeatDelay: TimeInterval = 0.5 // giữ quá 0,5 s mới lặp phím mỗi 100ms
    private let hapticGenerator = UIImpactFeedbackGenerator(style: .rigid)

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: bleQueue)
        hapticGenerator.prepare()
        lcd.rows = [line1, line2, line3, line4].map { LCDRow(text: $0) }
    }

    func resetAllSpecs() {
        updateUI {
            self.projectNo = "--"
            self.maxFloor = "--"
            self.elSpeed = "--"
            self.inputBits.removeAll()
            self.detectedError = nil
            self.manualErrorSearch = ""
            self.historyLine3Only = false
            self.inverterErrorMode = false
            self.detectedInverterError = nil
            self.ctcFaultMode = false
            self.detectedCTCErrorID = nil
            self.clearGroupParam()
            self.clearLiftSim()
            self.floorLabelMap.reset()
        }
    }

    private func updateUI(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    private func setLCD(l1: String, l2: String, l3: String, l4: String) {
        publishLCD([l1, l2, l3, l4])
    }

    private func publishLCD(_ lines: [String]) {
        guard lines.count == 4 else { return }
        let rows = lines.map { LCDRow(text: $0) }
        updateUI {
            self.line1 = lines[0]
            self.line2 = lines[1]
            self.line3 = lines[2]
            self.line4 = lines[3]
            if self.lcd.rows != rows {
                self.lcd.rows = rows
            }
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        updateUI {
            if state == .poweredOn {
                self.statusText = "Ready"
            } else {
                self.statusText = "No BT"
                self.isConnected = false
            }
        }
    }

    func startScan() {
        bleQueue.async {
            guard self.centralManager.state == .poweredOn else { return }
            self.lastAdvUpdate.removeAll()
            self.updateUI {
                self.discoveredDevices.removeAll()
                self.isScanning = true
                self.statusText = "Scanning..."
            }
            self.centralManager.scanForPeripherals(
                withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
            )
            self.bleQueue.asyncAfter(deadline: .now() + 8) {
                if self.isScanning { self.stopScan() }
            }
        }
    }

    func stopScan() {
        bleQueue.async {
            self.centralManager.stopScan()
            self.updateUI {
                self.isScanning = false
                if !self.isConnected { self.statusText = "Ready" }
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let rssiValue = RSSI.intValue
        guard rssiValue != 127 else { return }
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let deviceName = (peripheral.name?.isEmpty == false ? peripheral.name : advName) ?? ""
        guard !deviceName.isEmpty else { return }
        let now = Date()
        if let last = lastAdvUpdate[peripheral.identifier], now.timeIntervalSince(last) < 0.7 { return }
        lastAdvUpdate[peripheral.identifier] = now
        updateUI {
            let item = BLEDeviceItem(id: peripheral.identifier, peripheral: peripheral, name: deviceName, rssi: rssiValue)
            if let index = self.discoveredDevices.firstIndex(where: { $0.id == peripheral.identifier }) {
                self.discoveredDevices.setItem(at: index, value: item)
            } else {
                self.discoveredDevices.append(item)
            }
        }
    }

    func connect(to peripheral: CBPeripheral) {
        stopScan()
        updateUI {
            self.statusText = "Connecting..."
        }
        bleQueue.async {
            self.connectedPeripheral = peripheral
            self.connectedPeripheral?.delegate = self
            self.centralManager.connect(peripheral, options: nil)
        }
    }

    func disconnect() {
        bleQueue.async {
            self.stopTimers()
            self.handshakePhase = .idle
            if let peripheral = self.connectedPeripheral {
                self.centralManager.cancelPeripheralConnection(peripheral)
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        self.isStreaming = true
        self.handshakePhase = .idle
        self.handshakeBuffer = Data()
        self.mainBoardConfirmed = false
        self.useTapKeys = false
        self.clearScreenBuffer()
        self.resetAllSpecs()
        self.setLCD(l1: "CONNECTED TO BOARD  ", l2: "AUTHENTICATING...   ", l3: "                    ", l4: "                    ")
        updateUI {
            self.isConnected = true
            self.statusText = peripheral.name ?? "BLE"
        }
        peripheral.readRSSI()
        self.startRSSITimer()
        peripheral.discoverServices([
            HyundaiHHTProtocol.hm10Service,
            HyundaiHHTProtocol.bt24AltService,
            HyundaiHHTProtocol.rn4870Service,
            HyundaiHHTProtocol.nrfService
        ])
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        self.stopTimers()
        self.handshakePhase = .idle
        self.handshakeBuffer = Data()
        self.writeCharacteristic = nil
        self.readCharacteristic = nil
        self.isStreaming = false
        self.setLCD(l1: "DISCONNECTED!       ", l2: "CHECK BLE MODULE    ", l3: "                    ", l4: "                    ")
        updateUI {
            self.isConnected = false
            self.currentRSSI = 0
            self.statusText = "Offline"
            self.isSlowBoard = false
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        let val = RSSI.intValue
        if error == nil && val != 127 {
            updateUI {
                self.currentRSSI = val
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            if service.uuid == HyundaiHHTProtocol.hm10Service {
                peripheral.discoverCharacteristics([HyundaiHHTProtocol.hm10Char], for: service)
            } else if service.uuid == HyundaiHHTProtocol.bt24AltService {
                peripheral.discoverCharacteristics([HyundaiHHTProtocol.bt24AltReadChar, HyundaiHHTProtocol.bt24AltWriteChar], for: service)
            } else if service.uuid == HyundaiHHTProtocol.rn4870Service {
                peripheral.discoverCharacteristics([HyundaiHHTProtocol.rn4870Char], for: service)
            } else if service.uuid == HyundaiHHTProtocol.nrfService {
                peripheral.discoverCharacteristics([HyundaiHHTProtocol.nrfWriteChar, HyundaiHHTProtocol.nrfReadChar], for: service)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristics = service.characteristics else { return }
        for char in characteristics {
            if char.uuid == HyundaiHHTProtocol.hm10Char || char.uuid == HyundaiHHTProtocol.rn4870Char {
                self.writeCharacteristic = char
                self.readCharacteristic = char
                peripheral.setNotifyValue(true, for: char)
            } else if char.uuid == HyundaiHHTProtocol.bt24AltWriteChar || char.uuid == HyundaiHHTProtocol.nrfWriteChar {
                self.writeCharacteristic = char
            } else if char.uuid == HyundaiHHTProtocol.bt24AltReadChar || char.uuid == HyundaiHHTProtocol.nrfReadChar {
                self.readCharacteristic = char
                peripheral.setNotifyValue(true, for: char)
            }
        }
        if self.writeCharacteristic != nil && self.readCharacteristic != nil && self.handshakePhase == .idle {
            // Bước 1: Đã kết nối & bật Notify -> nghỉ 100ms rồi chạy quy trình bắt tay 7 bước
            self.bleQueue.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.startHyundaiHandshake()
            }
        }
    }

    // MARK: - Quy trình bắt tay 7 bước Hyundai (Bd_Legacy_BT2 + libLegacy_Session)
    private func startHyundaiHandshake() {
        guard isStreaming, writeCharacteristic != nil else { return }
        // Bước 2 & 3: Tạo Challenge 8 byte và gửi xuống module, chờ phản hồi tối đa 450ms
        handshakePhase = .waitingSessionVerify
        handshakeBuffer = Data()
        let challenge = HyundaiHHTProtocol.makeSession()
        enqueuePacket(challenge)
        handshakeTimeoutWork?.cancel()
        let timeoutWork = DispatchWorkItem { [weak self] in
            guard let self = self, self.handshakePhase == .waitingSessionVerify else { return }
            // Hết 450ms không có phản hồi xác thực (ví dụ dùng HM-10 đổi tên):
            // Giống hệt Android (initialPcbFail -> mở thẳng vòng lặp LCD bình thường)
            self.finishHandshakeAndStartLoop()
        }
        handshakeTimeoutWork = timeoutWork
        bleQueue.asyncAfter(deadline: .now() + 0.45, execute: timeoutWork)
    }

    private func handleHandshakeRX(_ data: Data) {
        handshakeBuffer.append(data)
        if handshakePhase == .waitingSessionVerify {
            // Bước 6a: Chạy verifySession kiểm tra phản hồi từ dongle Hyundai
            if HyundaiHHTProtocol.verifySession(handshakeBuffer) {
                handshakeTimeoutWork?.cancel()
                handshakeBuffer = Data()
                handshakePhase = .waitingPcbInfo
                // Bước 4: Gửi "OK" (2 byte ASCII)
                enqueuePacket(Data([0x4F, 0x4B]))
                // Nghỉ 110ms (timewait_message + 10) rồi gửi Bước 5: PCB Handshake 22 byte
                bleQueue.asyncAfter(deadline: .now() + 0.11) { [weak self] in
                    guard let self = self, self.handshakePhase == .waitingPcbInfo else { return }
                    // Android gửi chuỗi WBVF (mặc định); tủ khác thì thử lần lượt GT rồi WBVF2 nếu board không trả gói WBMAIN
                    self.pcbTryIndex = 0
                    self.sendPcbInfoAttempt()
                }
            }
        } else if handshakePhase == .waitingPcbInfo {
            // Phân tích gói 28 byte "WBMAIN..." để lấy sẵn mã công trình (projNum)
            if let wbMainRange = handshakeBuffer.range(of: Data("WBMAIN".utf8)) {
                let startIdx = wbMainRange.lowerBound
                if handshakeBuffer.count >= startIdx + 28 {
                    let infoPacket = handshakeBuffer.subdata(in: startIdx..<(startIdx + 28))
                    // Android lấy 9 ký tự (byte 6-14); mã thật có 10 ký tự nên đọc đến byte 15, chỉ giữ ký tự in được
                    let projBytes = infoPacket.subdata(in: 6..<16).filter { $0 >= 0x21 && $0 <= 0x7E }
                    if let projStr = String(data: Data(projBytes), encoding: .ascii),
                       !projStr.isEmpty {
                        // Bo chính đã gửi mã xác nhận (mã dự án): dùng giao thức phím cũ
                        mainBoardConfirmed = true
                        updateUI {
                            if self.projectNo == "--" {
                                self.projectNo = projStr
                            }
                        }
                    }
                    handshakeTimeoutWork?.cancel()
                    finishHandshakeAndStartLoop()
                }
            }
        }
    }

    private var pcbTryIndex = 0
    // Gửi chuỗi khai báo loại tủ thứ pcbTryIndex, chờ 800ms; không có phản hồi thì thử chuỗi kế tiếp
    private func sendPcbInfoAttempt() {
        guard handshakePhase == .waitingPcbInfo else { return }
        if pcbTryIndex >= HyundaiHHTProtocol.pcbHandshakeCodes.count {
            finishHandshakeAndStartLoop()
            return
        }
        enqueuePacket(HyundaiHHTProtocol.pcbHandshakePacket(index: pcbTryIndex))
        handshakeTimeoutWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.handshakePhase == .waitingPcbInfo else { return }
            self.pcbTryIndex += 1
            self.sendPcbInfoAttempt()
        }
        handshakeTimeoutWork = work
        bleQueue.asyncAfter(deadline: .now() + 0.80, execute: work)
    }

    private func finishHandshakeAndStartLoop() {
        handshakeTimeoutWork?.cancel()
        handshakeTimeoutWork = nil
        handshakeBuffer = Data()
        handshakePhase = .established
        // Không nhận được mã dự án từ bo -> dùng giao thức phím mới (tủ nhóm HRGC...)
        useTapKeys = !mainBoardConfirmed
        tapQueue.removeAll()
        nulSinceKey = 99
        setLCD(l1: "CONNECTED TO BOARD  ", l2: "WAITING LCD DATA... ", l3: "                    ", l4: "                    ")
        // Bước 7: Bắt đầu giao tiếp HHT 100ms chuẩn
        enqueueWrite(HyundaiHHTProtocol.keyNUL)
        if enableHeartbeat {
            startHeartbeat()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        if self.handshakePhase != .established {
            self.handleHandshakeRX(data)
            return
        }
        if self.isGroupModeOnBLE {
            self.rxPending.append(data)
        } else {
            self.parseHyundaiStream(data)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        self.writeInFlight = false
        self.pumpWrites()
    }

    private func parseHyundaiStream(_ data: Data) {
        var isUpdated = false
        for byte in data {
            if (byte & 0x80) == 0x80 {
                let posValue = byte & 0x7F
                if let tableIndex = HyundaiHHTProtocol.positionTable.firstIndex(of: posValue) {
                    caretY = tableIndex / HyundaiHHTProtocol.lcdCols
                    caretX = tableIndex % HyundaiHHTProtocol.lcdCols
                }
            } else {
                if caretY < HyundaiHHTProtocol.lcdRows && caretX < HyundaiHHTProtocol.lcdCols {
                    if caretY == 0 {
                        rawByteRow0.setItem(at: caretX, value: byte)
                    }
                    let char = HyundaiHHTProtocol.decodeHHTByte(byte)
                    if var row = screenBuffer.item(at: caretY), row.item(at: caretX) != char {
                        row.setItem(at: caretX, value: char)
                        screenBuffer.setItem(at: caretY, value: row)
                        isUpdated = true
                    }
                    caretX += 1
                }
            }
        }
        if isUpdated {
            if isGroupModeOnBLE {
                flushLCD()
            } else {
                scheduleLCDFlush()
            }
        }
    }

    private func scheduleLCDFlush() {
        guard !flushScheduled else { return }
        flushScheduled = true
        bleQueue.asyncAfter(deadline: .now() + lcdFlushInterval) { [weak self] in
            guard let self = self else { return }
            self.flushScheduled = false
            guard self.isStreaming else { return }
            self.flushLCD()
        }
    }

    private func flushLCD() {
        let l1 = String(screenBuffer.item(at: 0) ?? [])
        let l2 = String(screenBuffer.item(at: 1) ?? [])
        let l3 = String(screenBuffer.item(at: 2) ?? [])
        let l4 = String(screenBuffer.item(at: 3) ?? [])
        let headerText = l1 + " " + l2
        let slowDetected = headerText.contains("DOOR OPERATOR")
            || headerText.contains("CTW3S2")
            || headerText.range(of: "Car Top Controller", options: .caseInsensitive) != nil
        if isSlowBoard != slowDetected {
            updateUI { self.isSlowBoard = slowDetected }
        }
        if !isGroupModeOnBLE {
            syncDoorZoneFromLCD(row0Bytes: rawByteRow0, line1: l1)
            extractElevatorSpecs(line3: l3, line4: l4)
            scanErrorsFromLCD(l2: l2, l3: l3, l4: l4)
            autoClearFixedError(line1: l1, rows: [l2, l3, l4])
            updateUI { self.updateLiftSim(lines: [l1, l2, l3, l4]) }
        }
        updateUI { self.scanGroupParam(l2: l2, l3: l3, l4: l4) }
        publishLCD([l1, l2, l3, l4])
    }

    func scanErrorsFromLCD(l2: String? = nil, l3: String? = nil, l4: String? = nil) {
        let row2 = l2 ?? line2
        let row3 = l3 ?? line3
        let row4 = l4 ?? line4
        if GroupParamDatabase.isSubItemRow(row3) { return }
        if ctcFaultMode {
            if let ctc = CTCErrorDatabase.match(lines: [row3, row4], cabinet: cabinetType) {
                updateUI {
                    guard self.ctcFaultMode, self.manualErrorSearch.isEmpty else { return }
                    if self.detectedCTCErrorID != ctc.id { self.detectedCTCErrorID = ctc.id }
                }
            }
            return
        }
        if inverterErrorMode {
            if let inv = InverterErrorDatabase.match(line3: row3, cabinet: cabinetType) {
                updateUI {
                    guard self.inverterErrorMode, self.manualErrorSearch.isEmpty else { return }
                    if self.detectedInverterError != inv { self.detectedInverterError = inv }
                }
            }
            return
        }
        let db = ElevatorErrorDatabase.shared.errors(for: cabinetType)
        var found: [ElevatorErrorDetail] = []
        func add(_ e: ElevatorErrorDetail) {
            if !found.contains(where: { $0.id == e.id }) { found.append(e) }
        }
        let isHistoryScreen: Bool = {
            let u3 = row3.uppercased()
                .replacingOccurrences(of: "→", with: "")
                .replacingOccurrences(of: "▲", with: "")
                .replacingOccurrences(of: "▼", with: "")
                .trimmingCharacters(in: .whitespaces)
            let u4 = row4.uppercased()
            return u3.range(of: #"^\[[0-9]+\]"#, options: .regularExpression) != nil
                || u4.range(of: #"CODE:\s*[0-9]{1,3}"#, options: .regularExpression) != nil
        }()
        let useHistoryBranch = historyLine3Only && isHistoryScreen
        var historyScreenComplete = false
        if useHistoryBranch {
            let u4 = row4.uppercased().trimmingCharacters(in: .whitespaces)
            var historyCode: Int? = nil
            if let codeRange = u4.range(of: #"CODE:\s*[0-9]{1,3}"#, options: .regularExpression) {
                let digits = u4[codeRange].filter { $0.isNumber }
                historyCode = Int(digits)
            }
            let cleanRow3Name = row3.uppercased()
                .replacingOccurrences(of: "→", with: "")
                .replacingOccurrences(of: "▲", with: "")
                .replacingOccurrences(of: "▼", with: "")
                .trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #"^\[[0-9]+\]"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            func norm(_ t: String) -> String {
                t.uppercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "_", with: "")
            }
            let lcdName = norm(cleanRow3Name)
            historyScreenComplete = lcdName.hasPrefix("ER") && historyCode != nil
            func findByName(in list: [ElevatorErrorDetail]) -> ElevatorErrorDetail? {
                guard !lcdName.isEmpty else { return nil }
                let named = list.filter { !$0.isUpdating && norm($0.errorName) == lcdName }
                if let num = historyCode, let exact = named.first(where: { $0.code == num }) { return exact }
                if let first = named.first { return first }
                guard lcdName.count >= 6 else { return nil }
                let prefixed = list.filter { !$0.isUpdating && norm($0.errorName).hasPrefix(lcdName) }
                if let num = historyCode, let exact = prefixed.first(where: { $0.code == num }) { return exact }
                return prefixed.count == 1 ? prefixed[0] : nil
            }
            if let match = findByName(in: db) {
                add(match)
            } else if lcdName.hasPrefix("ER"), let num = historyCode {
                add(ElevatorErrorDetail(id: cabinetType.rawValue + "-LCD-" + lcdName + "-" + String(num),
                                        code: num,
                                        errorName: cleanRow3Name,
                                        condition: "Đang cập nhật",
                                        action: "Đang cập nhật",
                                        checkPoints: "Đang cập nhật",
                                        isUpdating: true))
            } else if lcdName.isEmpty || !lcdName.hasPrefix("ER"), let num = historyCode,
                      let match = db.first(where: { $0.code == num }) {
                add(match)
            }
        } else {
            for row in [row2, row3, row4] {
                let upper = row.uppercased().trimmingCharacters(in: .whitespaces)
                if upper.range(of: #"^\[[0-9]+\]"#, options: .regularExpression) != nil { continue }
                if let bRange = upper.range(of: #"\[[0-9]{1,3}\]"#, options: .regularExpression) {
                    let digits = upper[bRange].filter { $0.isNumber }
                    guard let num = Int(digits) else { continue }
                    let namePart = String(upper[..<bRange.lowerBound])
                        .replacingOccurrences(of: "→", with: "")
                        .replacingOccurrences(of: "▲", with: "")
                        .replacingOccurrences(of: "▼", with: "")
                        .trimmingCharacters(in: .whitespaces)
                    if !namePart.isEmpty {
                        let fullLcdSignature = "\(namePart) [\(String(format: "%03d", num))]"
                        let cleanLcdSig = fullLcdSignature.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "_", with: "")
                        if let match = db.first(where: {
                            let dbSig = "\($0.errorName.uppercased()) [\(String(format: "%03d", $0.code))]"
                            let cleanDbSig = dbSig.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "_", with: "")
                            return cleanDbSig == cleanLcdSig
                        }) {
                            add(match)
                            continue
                        }
                    }
                    if let match = db.first(where: { $0.code == num }) {
                        add(match)
                    }
                }
            }
        }
        guard !found.isEmpty else {
            if useHistoryBranch && historyScreenComplete {
                updateUI {
                    guard self.historyLine3Only, self.manualErrorSearch.isEmpty else { return }
                    if self.detectedError != nil { self.detectedError = nil }
                }
            }
            return
        }
        let candidates = found
        let isHistoryMode = useHistoryBranch
        updateUI {
            if !isHistoryMode, let current = self.detectedError, candidates.contains(where: { $0.id == current.id }) { return }
            self.detectedError = candidates[0]
        }
    }

    private func autoClearFixedError(line1: String, rows: [String]) {
        let isStatusScreen = line1.range(of: #"[0-9]{2}:[0-9]{2}:[0-9]{2}"#, options: .regularExpression) != nil
        let errorPattern = #"(^|[^A-Z])ER_|\[ *[0-9]{1,3} *\]"#
        let specialGT = ["HOIST SAFETY", "DISABLE_AUTO", "GOV_TRIP_CTRL", "INSPECTION_SWITCH_ON", "BKS_OFF_DETECT"]
        let hasErrorText = rows.contains { row in
            let upper = row.uppercased()
            return upper.range(of: errorPattern, options: .regularExpression) != nil
                || specialGT.contains(where: { upper.contains($0) })
        }
        updateUI {
            if !isStatusScreen || hasErrorText {
                self.clearErrorWork?.cancel()
                self.clearErrorWork = nil
                return
            }
            guard self.clearErrorWork == nil,
                  self.detectedError != nil,
                  self.manualErrorSearch.isEmpty else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.clearErrorWork = nil
                if self.manualErrorSearch.isEmpty {
                    self.detectedError = nil
                }
            }
            self.clearErrorWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
        }
    }

    func setGroupScan(enabled: Bool, hrgcKeys: Bool = false) {
        isGroupScanEnabled = enabled
        bleQueue.async {
            let wasGroup = self.isGroupModeOnBLE
            self.isGroupModeOnBLE = enabled
            self.useHRGCKeys = enabled && hrgcKeys
            if wasGroup != enabled && !self.rxPending.isEmpty {
                let pending = self.rxPending
                self.rxPending = Data()
                self.parseHyundaiStream(pending)
            }
        }
        clearGroupParam()
        if enabled {
            clearLiftSim()
            scanGroupParam(l2: line2, l3: line3, l4: line4)
        }
    }

    func clearLiftSim() {
        hideLiftSimWork?.cancel()
        hideLiftSimWork = nil
        liftSim = nil
    }

    private func updateLiftSim(lines: [String]) {
        guard !isGroupScanEnabled else { return }
        let reading = LiftStatusReader.read(lines: lines)
        var shownFloor: String? = reading.floor
        if let idx = reading.floorIndex {
            if let label = reading.floor {
                floorLabelMap.learn(index: idx, label: label)
            } else {
                shownFloor = floorLabelMap.label(for: idx)
            }
        }
        if reading.isAuto {
            hideLiftSimWork?.cancel()
            hideLiftSimWork = nil
            // Màn hình số tầng nhảy sang bên phải (menu, không có ngoặc): chỉ hiện tầng, bỏ mũi tên chạy lên/xuống
            let isFloorOnRight = reading.floorIndex != nil && reading.floor == nil
            if reading.direction != nil { lastDirectionSeen = Date() }
            // Giữ chiều chạy khi LCD nháy mất chữ RUN_UP, nhưng quá 1,5 s không còn thấy thì bỏ (thang đã dừng)
            var heldDirection: LiftDirection? = nil
            if !isFloorOnRight {
                if let seen = reading.direction {
                    heldDirection = seen
                } else if reading.motion == nil && Date().timeIntervalSince(lastDirectionSeen) < 1.5 {
                    heldDirection = liftSim?.direction
                }
            }
            let defaultMotion: LiftMotion = heldDirection != nil
                ? .closed
                : (reading.isMoveMode
                    ? .opened
                    : ((liftSim?.isMoveMode == true) ? .closed : (liftSim?.motion ?? .closed)))
            let next = LiftSimState(floor: shownFloor ?? liftSim?.floor ?? "--",
                                    motion: reading.motion ?? defaultMotion,
                                    direction: heldDirection,
                                    isMoveMode: reading.isMoveMode)
            if liftSim != next {
                liftSim = next
            }
            if liftSimPreview != next {
                liftSimPreview = next
            }
        } else {
            let isFloorOnRightPreview = reading.floorIndex != nil && reading.floor == nil
            let preview = LiftSimState(floor: shownFloor ?? liftSimPreview.floor,
                                       motion: reading.motion ?? liftSimPreview.motion,
                                       direction: isFloorOnRightPreview ? nil : reading.direction,
                                       isMoveMode: false)
            if liftSimPreview != preview {
                liftSimPreview = preview
            }
        }
        if !reading.isAuto && liftSim != nil && hideLiftSimWork == nil {
            let work = DispatchWorkItem { [weak self] in
                self?.hideLiftSimWork = nil
                self?.liftSim = nil
            }
            hideLiftSimWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
        }
    }

    func clearGroupParam() {
        groupParamWork?.cancel()
        groupParamWork = nil
        pendingGroupParam = nil
        detectedGroupParam = nil
    }

    private func scanGroupParam(l2: String, l3: String, l4: String) {
        guard isGroupScanEnabled else { return }
        let found = GroupParamDatabase.match(line2: l2, line3: l3, line4: l4)
        guard found != pendingGroupParam else { return }
        pendingGroupParam = found
        groupParamWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.isGroupScanEnabled else { return }
            if self.detectedGroupParam != found {
                self.detectedGroupParam = found
            }
        }
        groupParamWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    func reEvaluateCurrentError() {
        if !manualErrorSearch.isEmpty {
            detectedError = nil
            searchErrorManual(manualErrorSearch)
        } else if historyLine3Only {
            detectedError = nil
            scanErrorsFromLCD()
        } else if let code = detectedError?.code {
            let db = ElevatorErrorDatabase.shared.errors(for: cabinetType)
            detectedError = db.first(where: { $0.code == code })
        } else {
            scanErrorsFromLCD()
        }
    }

    func searchErrorManual(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if ctcFaultMode {
            if q.isEmpty {
                scanErrorsFromLCD()
            } else if let ctc = CTCErrorDatabase.search(q, cabinet: cabinetType) {
                detectedCTCErrorID = ctc.id
            }
            return
        }
        if inverterErrorMode {
            if q.isEmpty {
                scanErrorsFromLCD()
            } else if let inv = InverterErrorDatabase.search(q, cabinet: cabinetType) {
                detectedInverterError = inv
            }
            return
        }
        let db = ElevatorErrorDatabase.shared.errors(for: cabinetType)
        guard !q.isEmpty else {
            scanErrorsFromLCD()
            return
        }
        if let num = Int(q), let match = db.first(where: { $0.code == num }) {
            detectedError = match
            return
        }
        let cleanQ = q.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "_", with: "")
        if let match = db.first(where: {
            !$0.isUpdating &&
            $0.errorName.uppercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "_", with: "").contains(cleanQ)
        }) {
            detectedError = match
        }
    }

    private func syncDoorZoneFromLCD(row0Bytes: [UInt8], line1: String) {
        let prefixBytes = row0Bytes.prefix(3)
        let flagByte = prefixBytes.first(where: { $0 >= 3 && $0 <= 7 })
        let isStatusHeader = line1.contains(":") || line1.contains("_Drive") || flagByte != nil
        guard isStatusHeader else { return }
        var ul = "0"
        var dz = "0"
        var dl = "0"
        if let b = flagByte {
            switch b {
            case 7:
                ul = "1"; dz = "1"; dl = "1"
            case 6:
                ul = "1"; dz = "1"; dl = "0"
            case 5:
                ul = "0"; dz = "1"; dl = "1"
            case 4:
                ul = "1"; dz = "0"; dl = "0"
            case 3:
                ul = "0"; dz = "0"; dl = "1"
            default:
                break
            }
        }
        updateUI {
            if self.cabinetType == .wb {
                var row3 = self.inputBits["INPUT_3"] ?? Array(repeating: "-", count: 8)
                row3.setItem(at: 0, value: dz)
                row3.setItem(at: 1, value: dl)
                row3.setItem(at: 2, value: ul)
                if self.inputBits["INPUT_3"] != row3 {
                    self.inputBits["INPUT_3"] = row3
                }
            } else {
                var row4 = self.inputBits["INPUT_4"] ?? Array(repeating: "-", count: 8)
                row4.setItem(at: 3, value: dl)
                row4.setItem(at: 4, value: ul)
                row4.setItem(at: 5, value: dz)
                row4.setItem(at: 6, value: dz)
                if self.inputBits["INPUT_4"] != row4 {
                    self.inputBits["INPUT_4"] = row4
                }
            }
        }
    }

    private func extractElevatorSpecs(line3: String, line4: String) {
        let title = line3.uppercased()
        let row4Trimmed = line4.trimmingCharacters(in: .whitespacesAndNewlines)
        let row4Upper = row4Trimmed.uppercased()
        let row4Lower = row4Trimmed.lowercased()
        if row4Upper.hasPrefix("INPUT_") {
            for i in 1...8 {
                let targetKey = "INPUT_" + String(i)
                if row4Upper.hasPrefix(targetKey) {
                    let remainder = row4Upper.dropFirst(targetKey.count)
                    let bits = remainder.filter { $0 == "0" || $0 == "1" }.map { String($0) }
                    if bits.count == 8 {
                        updateUI {
                            if self.inputBits[targetKey] != bits {
                                self.inputBits[targetKey] = bits
                            }
                        }
                        return
                    }
                }
            }
        }
        let cleanValue = row4Trimmed
            .replacingOccurrences(of: "*", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanValue.isEmpty else { return }
        if title.contains("MAX") && title.contains("FLOOR") && row4Lower.contains("flr") {
            updateUI {
                if self.maxFloor == "--" {
                    self.maxFloor = cleanValue
                }
            }
            return
        }
        if title.contains("E/L SPEED") && row4Lower.contains("m/m") {
            updateUI {
                if self.elSpeed == "--" {
                    self.elSpeed = cleanValue
                }
            }
            return
        }
        if title.contains("PROJECT NO") && !isMenuIndexLine(cleanValue) {
            updateUI {
                // Giữ nguyên mã đã có từ bắt tay; LCD chỉ điền khi ô còn trống
                if self.projectNo == "--" {
                    self.projectNo = cleanValue
                }
            }
        }
    }

    private func isMenuIndexLine(_ text: String) -> Bool {
        var idx = text.startIndex
        var hasDigit = false
        while idx < text.endIndex && text[idx].isNumber {
            hasDigit = true
            idx = text.index(after: idx)
        }
        return hasDigit && idx < text.endIndex && text[idx] == "."
    }

    private func clearScreenBuffer() {
        screenBuffer = Array(
            repeating: Array(repeating: Character(" "), count: HyundaiHHTProtocol.lcdCols),
            count: HyundaiHHTProtocol.lcdRows
        )
        rawByteRow0 = Array(repeating: 0x20, count: HyundaiHHTProtocol.lcdCols)
        caretX = 0
        caretY = 0
    }

    // MARK: - Điều khiển phím chuẩn Android (nhịp 100ms, hàng đợi .withResponse cho mọi loại tủ)
    func touchDownHHTKey(_ keyCode: UInt8) {
        hapticGenerator.impactOccurred()
        hapticGenerator.prepare()
        bleQueue.async {
            guard self.writeCharacteristic != nil else { return }
            if self.isFingerDown && self.currentKey != keyCode { return }
            self.isFingerDown = true
            self.currentKey = keyCode
            self.keyDownTimestamp = Date()
            if self.useTapKeys && self.handshakePhase == .established {
                // Giao thức mới: mỗi lần ấn = 1 byte phím, gửi ngay nếu đã đủ byte 0x00 phía trước
                if self.tapQueue.count < 4 { self.tapQueue.append(keyCode) }
                self.sendTapIfAllowed()
            }
        }
    }

    func touchUpHHTKey(_ keyCode: UInt8) {
        bleQueue.async {
            guard self.isFingerDown else { return }
            if self.currentKey == keyCode {
                self.isFingerDown = false
            }
        }
    }

    func releaseAllKeys() {
        bleQueue.async {
            self.isFingerDown = false
            self.currentKey = HyundaiHHTProtocol.keyNUL
            self.tapQueue.removeAll()
            if self.handshakePhase == .established {
                if self.useTapKeys {
                    self.sendNulByte()
                } else {
                    self.enqueueWrite(HyundaiHHTProtocol.keyNUL)
                }
            }
        }
    }

    // Giao thức phím mới: gửi 1 byte phím nếu đã có đủ byte 0x00 sau byte phím trước
    private func sendTapIfAllowed() {
        guard useTapKeys, handshakePhase == .established,
              !tapQueue.isEmpty, nulSinceKey >= tapMinNulGap else { return }
        sendKeyByte(tapQueue.removeFirst())
    }

    private func sendKeyByte(_ key: UInt8) {
        nulSinceKey = 0
        enqueueWrite(key)
    }

    private func sendNulByte() {
        nulSinceKey = min(nulSinceKey + 1, 99)
        // Hàng đợi đã có sẵn 2 byte 0x00 ở cuối thì không cần xếp thêm (byte phím sau đó vẫn đứng sau chúng)
        if txQueue.count >= 2,
           txQueue[txQueue.count - 1] == Data([HyundaiHHTProtocol.keyNUL]),
           txQueue[txQueue.count - 2] == Data([HyundaiHHTProtocol.keyNUL]) {
            return
        }
        enqueueWrite(HyundaiHHTProtocol.keyNUL)
    }

    private func tapProtocolTick() {
        if isFingerDown && Date().timeIntervalSince(keyDownTimestamp) > 10.0 {
            isFingerDown = false
        }
        if !tapQueue.isEmpty {
            if nulSinceKey >= tapMinNulGap {
                sendKeyByte(tapQueue.removeFirst())
            } else {
                sendNulByte()
            }
            return
        }
        // Giữ phím quá ngưỡng thì lặp phím mỗi nhịp 100ms; ngoài ra chỉ gửi 0x00
        if isFingerDown && currentKey != HyundaiHHTProtocol.keyNUL &&
           Date().timeIntervalSince(keyDownTimestamp) > tapHoldRepeatDelay {
            sendKeyByte(currentKey)
            return
        }
        if !isFingerDown { currentKey = HyundaiHHTProtocol.keyNUL }
        sendNulByte()
    }

    private func startHeartbeat() {
        heartbeatTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: bleQueue)
        timer.schedule(deadline: .now() + 0.1, repeating: 0.1)
        timer.setEventHandler { [weak self] in
            self?.protocolTick()
        }
        timer.resume()
        heartbeatTimer = timer
    }

    private func protocolTick() {
        guard handshakePhase == .established else { return }
        if isGroupModeOnBLE && !rxPending.isEmpty {
            let pending = rxPending
            rxPending = Data()
            parseHyundaiStream(pending)
        }
        if useTapKeys {
            tapProtocolTick()
            return
        }
        if currentKey != HyundaiHHTProtocol.keyNUL {
            if isFingerDown && Date().timeIntervalSince(keyDownTimestamp) > 10.0 {
                isFingerDown = false
            }
            enqueueWrite(currentKey)
            if !isFingerDown {
                currentKey = HyundaiHHTProtocol.keyNUL
            }
        } else {
            enqueueWrite(HyundaiHHTProtocol.keyNUL)
        }
    }

    private func enqueueWrite(_ byte: UInt8) {
        enqueuePacket(Data([byte]))
    }

    private func enqueuePacket(_ packet: Data) {
        if handshakePhase == .established && useTapKeys {
            // Giao thức mới: chỉ khi hàng đợi quá dài mới gộp bớt 0x00 thừa (hai 0x00 liền nhau),
            // tuyệt đối không xóa 0x00 nằm giữa hai byte phím
            if txQueue.count >= 8 {
                let nul = Data([HyundaiHHTProtocol.keyNUL])
                var removed = false
                if txQueue.count >= 2 {
                    for i in 0..<(txQueue.count - 1) where txQueue[i] == nul && txQueue[i + 1] == nul {
                        txQueue.remove(at: i)
                        removed = true
                        break
                    }
                }
                if !removed { txQueue.removeFirst() }
            }
        } else if handshakePhase == .established && txQueue.count >= 3 {
            if let i = txQueue.firstIndex(of: Data([HyundaiHHTProtocol.keyNUL])) {
                txQueue.remove(at: i)
            } else {
                txQueue.removeFirst()
            }
        }
        txQueue.append(packet)
        pumpWrites()
    }

    private func pumpWrites() {
        if writeInFlight && Date().timeIntervalSince(writeInFlightSince) > 1.0 {
            writeInFlight = false
        }
        guard !writeInFlight, !txQueue.isEmpty,
              let peripheral = connectedPeripheral,
              let char = writeCharacteristic else { return }
        let packet = txQueue.removeFirst()
        lastTxTimestamp = Date()
        if char.properties.contains(.write) {
            writeInFlight = true
            writeInFlightSince = Date()
            peripheral.writeValue(packet, for: char, type: .withResponse)
        } else {
            peripheral.writeValue(packet, for: char, type: .withoutResponse)
            if !txQueue.isEmpty {
                bleQueue.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                    self?.pumpWrites()
                }
            }
        }
    }

    private func startRSSITimer() {
        rssiTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: bleQueue)
        timer.schedule(deadline: .now() + 1.5, repeating: 1.5)
        timer.setEventHandler { [weak self] in
            guard let self = self, !self.isGroupModeOnBLE else { return }
            self.connectedPeripheral?.readRSSI()
        }
        timer.resume()
        rssiTimer = timer
    }

    private func stopTimers() {
        heartbeatTimer?.cancel()
        heartbeatTimer = nil
        rssiTimer?.cancel()
        rssiTimer = nil
        handshakeTimeoutWork?.cancel()
        handshakeTimeoutWork = nil
        isFingerDown = false
        currentKey = HyundaiHHTProtocol.keyNUL
        tapQueue.removeAll()
        nulSinceKey = 99
        useTapKeys = false
        txQueue.removeAll()
        writeInFlight = false
        rxPending = Data()
    }
}