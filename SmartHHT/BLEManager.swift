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
    @Published var selectedBoard: SelectedBoardType = .wbvf
    @Published var cabinetType: ElevatorCabinetType = .wb {
        didSet {
            syncScanContext()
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
            syncScanContext()
            scanErrorsFromLCD()
        }
    }
    @Published var detectedCTCErrorID: String? = nil
    @Published var ctcFaultMode: Bool = false {
        didSet {
            if ctcFaultMode && historyLine3Only { historyLine3Only = false }
            if ctcFaultMode && inverterErrorMode { inverterErrorMode = false }
            detectedCTCErrorID = nil
            syncScanContext()
            if !manualErrorSearch.isEmpty {
                searchErrorManual(manualErrorSearch)
            } else {
                scanErrorsFromLCD()
            }
        }
    }
    @Published var detectedInverterError: InverterErrorDetail? = nil
    @Published var inverterErrorMode: Bool = false {
        didSet {
            if inverterErrorMode && historyLine3Only { historyLine3Only = false }
            if inverterErrorMode && ctcFaultMode { ctcFaultMode = false }
            detectedInverterError = nil
            syncScanContext()
            if !manualErrorSearch.isEmpty {
                searchErrorManual(manualErrorSearch)
            } else {
                scanErrorsFromLCD()
            }
        }
    }

    // Tự động dò mã thông số S001-S999 khi kết nối cả 2 board WBVF và GSP
    @Published var detectedGroupParam: GroupParamMatch? = nil
    private var pendingGroupParam: GroupParamMatch?
    private var groupParamWork: DispatchWorkItem?

    // Luồng phím thống nhất cho mọi board (WBVF, GSP, tủ nhóm, Car Top)
    @Published private(set) var carTopMode: Bool = false
    private var keyPressSeq = 0
    private var pendingReleaseWorkItem: DispatchWorkItem?
    private let keySendDelay: TimeInterval = 0.04
    private let keyMinHold: TimeInterval = 0.12
    private let keyRepeatSafetyLimit: TimeInterval = 3.0
    private let heartbeatNULInterval: TimeInterval = 0.1
    private let heartbeatMinGap: TimeInterval = 0.08     // biên chống lỡ nhịp của timer 0.1 s

    func setManualCarTopMode(_ enabled: Bool) {
        updateUI { self.carTopMode = enabled }
    }

    // Keypad Only: chỉ hiện LCD, không quét lỗi / thông số / mô phỏng cửa
    func setLiteMode(_ on: Bool) {
        bleQueue.async { self.liteMode = on }
    }

    private func syncCarTopModeFromLCD(lines: [String]) {
        let combined = lines.joined(separator: " ").uppercased()
        let compact = combined.filter { !$0.isWhitespace }
        let detected = compact.contains("CARTOPCONTROLLER")
            || combined.contains("DOOR OPERATOR")
            || combined.contains("CTW3S")
        if detected != carTopMode {
            updateUI { self.carTopMode = detected }
        }
    }

    // Mô phỏng cửa thang: nil khi thang không ở chế độ auto
    @Published var liftSim: LiftSimState? = nil
    @Published var liftSimPreview = LiftSimState(floor: "--", motion: .closed, direction: nil, isMoveMode: false)
    private var hideLiftSimWork: DispatchWorkItem?
    private var lastDirectionSeen: Date = .distantPast
    private var floorLabelMap = FloorLabelMap()
    private var lastTxTimestamp: Date = .distantPast
    private enum HandshakePhase {
        case idle
        case waitingSessionVerify
        case waitingPcbInfo
        case established
    }
    private var handshakePhase: HandshakePhase = .idle
    private var handshakeBuffer = Data()
    private var handshakeTimeoutWork: DispatchWorkItem?
    private var pcbTryStep = 0
    private var handshakeGen = 0
    private var txQueue: [Data] = []
    private var writeInFlight = false
    private var writeInFlightSince: Date = .distantPast
    private var pumpRetryScheduled = false
    private var connectionTimeoutWork: DispatchWorkItem?   // timeout kết nối / discover, chỉ bleQueue

    let lcd = LCDDisplayModel()
    // line1..line4: chỉ truy cập trên bleQueue sau khi khởi tạo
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
    // Parser theo luật Android: chưa có địa chỉ hợp lệ thì bỏ ký tự
    private var caretValid = false
    private var clearErrorWork: DispatchWorkItem?
    private var flushScheduled = false
    private var isStreaming = false
    private var lastAdvUpdate: [UUID: Date] = [:]
    private var scanStopWork: DispatchWorkItem?   // chỉ bleQueue
    private let lcdFlushInterval: TimeInterval = 0.03
    private let bleQueue = DispatchQueue(label: "com.hyundai.hht.bleQueue", qos: .userInteractive)
    private var centralManager: CBCentralManager!
    private var connectedPeripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var readCharacteristic: CBCharacteristic?
    // ===== Chế độ MCU (nRF52840 giữ UART với tủ, chỉ gửi khung LCD 84 byte lên app) =====
    private var isMcuMode = false
    private var mcuLcdChar: CBCharacteristic?
    private var mcuKeyChar: CBCharacteristic?
    private var mcuCtrlChar: CBCharacteristic?
    private var mcuTxQueue: [UInt8] = []
    private var mcuLcdBuffer = Data()
    private var mcuFirstFrame = true
    private var mcuStatsText = ""
    @Published var bridgeStats: String = ""      // 2 dòng số đếm của cầu nối nRF (rỗng = không dùng cầu nối)
    private var mcuHsState = -1                    // bước bắt tay MCU báo về (-1 = chưa có)
    private var liteMode = false
    private var heartbeatTimer: DispatchSourceTimer?
    private var rssiTimer: DispatchSourceTimer?
    private var currentKey: UInt8 = HyundaiHHTProtocol.keyNUL
    private var isFingerDown: Bool = false
    private var keyRepeatTimer: DispatchSourceTimer?   // lặp phím khi giữ, riêng với heartbeat
    private var isRepeating = false
    private var lastKeyTx: Date = .distantPast
    private var keyDownTimestamp: Date = .distantPast
    private var activeBoard: SelectedBoardType = .wbvf
    private var nulSinceKey = 99
    // Ngưỡng giữ phím 0.45s (tránh nhận nhầm bấm thường thành giữ) & chu kỳ lặp 0.25s thống nhất
    private let tapHoldRepeatDelay: TimeInterval = 0.45
    private let keyRepeatInterval: TimeInterval = 0.25

    // Chống bấm dồn / loạn cảm ứng (nhiễu nước, chạm loạn)
    private var recentTouchTimestamps: [Date] = []
    private var touchBurstCooldownUntil: Date = .distantPast
    private let touchBurstWindow: TimeInterval = 0.40
    private let touchBurstMaxEvents: Int = 6
    private let touchBurstCooldownDuration: TimeInterval = 0.60

    // ===== Màn hình theo dõi byte gửi (TX) / nhận (RX byte < 0x20), bật trong menu cài đặt =====
    @Published private(set) var txMonitorEnabled = false
    @Published private(set) var txMonitorLines: [String] = []
    private var txMonitorFlag = false            // đọc/ghi trên bleQueue
    private var txMonitorBuffer: [String] = []
    private var rxMonitorBuffer: [String] = []
    private var rxMonitorTotal = 0
    // Tạm dừng khung theo dõi (chạm vào khung để dừng/chạy tiếp) để chụp ảnh các gói RX thô.
    @Published private(set) var txMonitorPaused = false
    private var txMonitorPausedFlag = false
    func setTxMonitorPaused(_ p: Bool) {
        DispatchQueue.main.async { self.txMonitorPaused = p }
        bleQueue.async {
            self.txMonitorPausedFlag = p
            self.txMonitorFlushScheduled = false
            self.scheduleTxMonitorFlush()
        }
    }
    private let monitorMaxLines = 10
    private var handshakeNoEcho = false
    private var txMonitorNulCount = 0
    private var txMonitorLowRx: [UInt8: Int] = [:]
    private var txMonitorFlushScheduled = false
    private lazy var txMonitorFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
    }()
    func setTxMonitor(_ on: Bool) {
        DispatchQueue.main.async {
            self.txMonitorEnabled = on
            if !on { self.txMonitorLines = [] }
        }
        bleQueue.async {
            self.txMonitorFlag = on
            self.txMonitorPausedFlag = false
            DispatchQueue.main.async { self.txMonitorPaused = false }
            self.txMonitorBuffer.removeAll()
            self.rxMonitorBuffer.removeAll()
            self.rxMonitorTotal = 0
            self.txMonitorNulCount = 0
            self.txMonitorLowRx.removeAll()
            if on { self.scheduleTxMonitorFlush() }
        }
    }
    private func recordTX(_ packet: Data) {
        guard txMonitorFlag, !txMonitorPausedFlag else { return }
        if packet.allSatisfy({ $0 == 0 }) {
            txMonitorNulCount += packet.count
        } else {
            let hex = packet.map { String(format: "%02X", $0) }.joined(separator: " ")
            txMonitorBuffer.append(txMonitorFormatter.string(from: Date()) + " TX " + hex)
            if txMonitorBuffer.count > monitorMaxLines { txMonitorBuffer.removeFirst() }
        }
        scheduleTxMonitorFlush()
    }
    // Ghi gói RX: trước khi bắt tay xong ghi tất cả; sau đó chỉ ghi gói có byte 0x01...0x1F (khỏi tràn do luồng LCD)
    private func recordRXPacket(_ data: Data, established: Bool) {
        guard txMonitorFlag, !txMonitorPausedFlag else { return }
        rxMonitorTotal += data.count
        let head = data.prefix(20).map { String(format: "%02X", $0) }.joined(separator: " ")
        let tail = data.count > 20 ? "…(" + String(data.count) + ")" : ""
        rxMonitorBuffer.append(txMonitorFormatter.string(from: Date()) + " RX " + head + tail)
        if rxMonitorBuffer.count > monitorMaxLines { rxMonitorBuffer.removeFirst() }
        scheduleTxMonitorFlush()
    }
    private func recordNote(_ text: String) {
        guard txMonitorFlag, !txMonitorPausedFlag else { return }
        txMonitorBuffer.append(txMonitorFormatter.string(from: Date()) + " " + text)
        if txMonitorBuffer.count > monitorMaxLines { txMonitorBuffer.removeFirst() }
        scheduleTxMonitorFlush()
    }
    private func recordRXLow(_ byte: UInt8) {
        guard txMonitorFlag, byte != 0, byte < 0x20 else { return }
        txMonitorLowRx[byte, default: 0] += 1
    }
    private func scheduleTxMonitorFlush() {
        guard txMonitorFlag, !txMonitorFlushScheduled else { return }
        txMonitorFlushScheduled = true
        bleQueue.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }
            self.txMonitorFlushScheduled = false
            guard self.txMonitorFlag else { return }
            var lines: [String] = self.txMonitorPausedFlag ? ["⏸ ĐÃ DỪNG - chạm vào khung để chạy tiếp"] : []
            lines.append(contentsOf: self.txMonitorBuffer)
            lines.append("TX NUL x" + String(self.txMonitorNulCount))
            lines.append(contentsOf: self.rxMonitorBuffer)
            if !self.mcuStatsText.isEmpty { lines.append(contentsOf: self.mcuStatsText.components(separatedBy: "\n")) }
            let low = self.txMonitorLowRx.keys.sorted().map { String(format: "%02X", $0) + "x" + String(self.txMonitorLowRx[$0] ?? 0) }.joined(separator: " ")
            lines.append("RX<0x20: " + (low.isEmpty ? "-" : low) + "  | RX tổng " + String(self.rxMonitorTotal) + "B")
            DispatchQueue.main.async { self.txMonitorLines = lines }
        }
    }
    private let hapticGenerator = UIImpactFeedbackGenerator(style: .rigid)

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: bleQueue)
        hapticGenerator.prepare()
        lcd.rows = [line1, line2, line3, line4].map { LCDRow(text: $0) }
    }

    func resetAllSpecs() {
        clearGroupParam()
        clearLiftSim()
        bleQueue.async {
            self.floorLabelMap.reset()
            self.lastDirectionSeen = .distantPast
        }
        updateUI {
            self.carTopMode = false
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
            self.detectedGroupParam = nil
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
        let shown = lines
        let rows = shown.map { LCDRow(text: $0) }
        line1 = lines[0]
        line2 = lines[1]
        line3 = lines[2]
        line4 = lines[3]
        updateUI {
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
            self.scanStopWork?.cancel()
            self.centralManager.scanForPeripherals(
                withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
            )
            let stopWork = DispatchWorkItem { [weak self] in self?.stopScan() }
            self.scanStopWork = stopWork
            self.bleQueue.asyncAfter(deadline: .now() + 8, execute: stopWork)
        }
    }

    func stopScan() {
        bleQueue.async {
            self.scanStopWork?.cancel()
            self.scanStopWork = nil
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

    func connect(to peripheral: CBPeripheral, board: SelectedBoardType) {
        bleQueue.async {
            self.scanStopWork?.cancel()
            self.scanStopWork = nil
            self.centralManager.stopScan()
            self.stopTimers()

            if let old = self.connectedPeripheral {
                old.delegate = nil
                if old.state == .connected || old.state == .connecting {
                    self.centralManager.cancelPeripheralConnection(old)
                }
            }

            self.handshakePhase = .idle
            self.handshakeBuffer = Data()
            self.writeCharacteristic = nil
            self.readCharacteristic = nil
            self.txQueue.removeAll()
            self.writeInFlight = false
            self.isStreaming = false
            self.activeBoard = board
            self.connectedPeripheral = peripheral
            peripheral.delegate = self

            self.updateUI {
                self.isScanning = false
                self.selectedBoard = board
                self.cabinetType = (board == .gsp) ? .gt : .wb
                self.statusText = "Connecting (" + board.rawValue + ")..."
            }

            self.centralManager.connect(peripheral, options: nil)
            self.armConnectionTimeout(10, reason: "Connect timeout")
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
        self.clearScreenBuffer()
        self.resetAllSpecs()
        self.setLCD(l1: "CONNECTED TO BOARD  ", l2: "AUTHENTICATING...   ", l3: "                    ", l4: "                    ")
        updateUI {
            self.isConnected = true
            self.statusText = (peripheral.name ?? "BLE") + " [" + self.selectedBoard.rawValue + "]"
        }
        peripheral.readRSSI()
        self.startRSSITimer()
        peripheral.discoverServices([
            HyundaiHHTProtocol.mcuService,
            HyundaiHHTProtocol.hm10Service,
            HyundaiHHTProtocol.bt24AltService,
            HyundaiHHTProtocol.brgService
        ])
        armConnectionTimeout(5, reason: "No BLE service")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral.identifier == self.connectedPeripheral?.identifier else { return }
        self.releaseAllKeys()
        self.stopTimers()
        self.handshakePhase = .idle
        self.handshakeBuffer = Data()
        self.writeCharacteristic = nil
        self.readCharacteristic = nil
        self.connectedPeripheral?.delegate = nil
        self.connectedPeripheral = nil
        self.isStreaming = false
        self.setLCD(l1: "DISCONNECTED!       ", l2: "CHECK BLE MODULE    ", l3: "                    ", l4: "                    ")
        updateUI {
            self.isConnected = false
            self.carTopMode = false
            self.currentRSSI = 0
            self.statusText = "Offline"
        }
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral.identifier == connectedPeripheral?.identifier else { return }
        failConnection("Connect failed")
    }

    private func armConnectionTimeout(_ seconds: TimeInterval, reason: String) {
        connectionTimeoutWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.connectedPeripheral != nil,
                  self.handshakePhase == .idle else { return }
            self.failConnection(reason)
        }
        connectionTimeoutWork = work
        bleQueue.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func failConnection(_ reason: String) {
        stopTimers()
        handshakePhase = .idle
        handshakeBuffer = Data()
        writeCharacteristic = nil
        readCharacteristic = nil
        isStreaming = false
        if let p = connectedPeripheral {
            p.delegate = nil
            if p.state == .connected || p.state == .connecting {
                centralManager.cancelPeripheralConnection(p)
            }
        }
        connectedPeripheral = nil
        func pad(_ t: String) -> String {
            t.padding(toLength: HyundaiHHTProtocol.lcdCols, withPad: " ", startingAt: 0)
        }
        setLCD(l1: pad("CONNECT FAILED!"), l2: pad(reason.uppercased()), l3: pad(""), l4: pad(""))
        updateUI {
            self.isConnected = false
            self.carTopMode = false
            self.currentRSSI = 0
            self.statusText = reason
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
        if error != nil {
            failConnection("Service error")
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            failConnection("No BLE service")
            return
        }
        for service in services {
            if service.uuid == HyundaiHHTProtocol.hm10Service {
                peripheral.discoverCharacteristics([HyundaiHHTProtocol.hm10Char], for: service)
            } else if service.uuid == HyundaiHHTProtocol.bt24AltService {
                peripheral.discoverCharacteristics([HyundaiHHTProtocol.bt24AltReadChar, HyundaiHHTProtocol.bt24AltWriteChar], for: service)
            } else if service.uuid == HyundaiHHTProtocol.brgService {
                peripheral.discoverCharacteristics([HyundaiHHTProtocol.brgRxChar,
                                                    HyundaiHHTProtocol.brgTxChar,
                                                    HyundaiHHTProtocol.brgStatChar], for: service)
            } else if service.uuid == HyundaiHHTProtocol.mcuService {
                peripheral.discoverCharacteristics([HyundaiHHTProtocol.mcuLcdChar,
                                                    HyundaiHHTProtocol.mcuKeyChar,
                                                    HyundaiHHTProtocol.mcuCtrlChar], for: service)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if error != nil {
            failConnection("Characteristic error")
            return
        }
        guard let characteristics = service.characteristics else { return }
        for char in characteristics {
            if char.uuid == HyundaiHHTProtocol.mcuLcdChar {
                self.isMcuMode = true
                self.mcuLcdChar = char
                self.readCharacteristic = char
                peripheral.setNotifyValue(true, for: char)
            } else if char.uuid == HyundaiHHTProtocol.mcuKeyChar {
                self.isMcuMode = true
                self.mcuKeyChar = char
                self.writeCharacteristic = char
            } else if char.uuid == HyundaiHHTProtocol.mcuCtrlChar {
                self.mcuCtrlChar = char
                peripheral.setNotifyValue(true, for: char)
            } else if char.uuid == HyundaiHHTProtocol.hm10Char {
                self.writeCharacteristic = char
                self.readCharacteristic = char
                peripheral.setNotifyValue(true, for: char)
            } else if char.uuid == HyundaiHHTProtocol.brgTxChar {
                self.writeCharacteristic = char
            } else if char.uuid == HyundaiHHTProtocol.brgRxChar {
                self.readCharacteristic = char
                peripheral.setNotifyValue(true, for: char)
            } else if char.uuid == HyundaiHHTProtocol.brgStatChar {
                peripheral.setNotifyValue(true, for: char)
            } else if char.uuid == HyundaiHHTProtocol.bt24AltWriteChar {
                self.writeCharacteristic = char
            } else if char.uuid == HyundaiHHTProtocol.bt24AltReadChar {
                self.readCharacteristic = char
                peripheral.setNotifyValue(true, for: char)
            }
        }
        tryStartBridgeOrSerialHandshake()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if isMcuMode {
            guard characteristic.uuid == HyundaiHHTProtocol.mcuLcdChar
                    || characteristic.uuid == HyundaiHHTProtocol.mcuCtrlChar else { return }
            if error != nil {
                failConnection("Notify error")
                return
            }
            // Chờ cả LCD lẫn CTRL bật notify rồi mới gửi loại mạch, để không lỡ trạng thái bắt tay
            if mcuLcdChar?.isNotifying == true, mcuCtrlChar?.isNotifying == true,
               mcuKeyChar != nil, handshakePhase == .idle {
                startMcuSession()
            }
            return
        }
        guard characteristic.uuid == self.readCharacteristic?.uuid else { return }
        if characteristic.isNotifying || error != nil {
            self.tryStartBridgeOrSerialHandshake()
        }
    }

    private func tryStartBridgeOrSerialHandshake() {
        guard !isMcuMode,
              writeCharacteristic != nil,
              readCharacteristic?.isNotifying == true,
              handshakePhase == .idle else { return }
        startHyundaiHandshake()
    }



    // MARK: - Chế độ MCU (nRF52840)
    // MCU lo toàn bộ: nhịp NUL 100 ms, phím, lặp phím, tự nhả. App gửi loại mạch (để MCU bắt tay), sự kiện
    // nhấn (mã phím) / nhả (0x00), và nhận khung LCD hoàn chỉnh 84 byte = 4 x [địa chỉ + 20 ký tự].
    private func startMcuSession() {
        guard isStreaming, mcuKeyChar != nil, handshakePhase == .idle else { return }
        connectionTimeoutWork?.cancel()
        connectionTimeoutWork = nil
        handshakeGen += 1
        handshakeNoEcho = false
        if txMonitorFlag {
            txMonitorBuffer.removeAll(); rxMonitorBuffer.removeAll()
            txMonitorNulCount = 0; rxMonitorTotal = 0; txMonitorLowRx.removeAll()
        }
        handshakePhase = .established
        mcuLcdBuffer.removeAll()
        mcuFirstFrame = true
        nulSinceKey = 99
        let blank = String(repeating: " ", count: HyundaiHHTProtocol.lcdCols)
        setLCD(l1: "CONNECTED TO MCU    ", l2: "HANDSHAKE...        ", l3: blank, l4: blank)
        mcuHsState = -1
        let board: UInt8 = activeBoard == .gsp ? 1 : 0
        recordNote("MCU MODE: gửi mạch " + activeBoard.rawValue + ", MCU bắt tay")
        if let ctrl = mcuCtrlChar {
            connectedPeripheral?.writeValue(Data([0x10, board]), for: ctrl, type: .withResponse)
        }
    }

    private func handleMcuFrame(_ data: Data) {
        let cols = HyundaiHHTProtocol.lcdCols
        let rowLen = cols + 1
        let frameLen = rowLen * HyundaiHHTProtocol.lcdRows // 84 bytes

        mcuLcdBuffer.append(data)
        // Tránh kẹt buffer nếu lệch byte kéo dài
        if mcuLcdBuffer.count > frameLen * 4 {
            mcuLcdBuffer = Data(mcuLcdBuffer.suffix(frameLen * 2))
        }

        // Đồng bộ về byte địa chỉ đầu dòng hợp lệ nếu đầu buffer bị lệch
        while let first = mcuLcdBuffer.first,
              HyundaiHHTProtocol.lcdCellIndex(forAddressByte: first).map({ $0 % cols != 0 }) ?? true {
            mcuLcdBuffer.removeFirst()
        }

        while mcuLcdBuffer.count >= rowLen {
            let chunkCount = (mcuLcdBuffer.count / rowLen) * rowLen
            let usable = Data(mcuLcdBuffer.prefix(chunkCount))
            mcuLcdBuffer.removeFirst(chunkCount)

            let bytes = [UInt8](usable)
            var changed = mcuFirstFrame
            mcuFirstFrame = false
            var offset = 0
            while offset + rowLen <= bytes.count {
                if let cell = HyundaiHHTProtocol.lcdCellIndex(forAddressByte: bytes[offset]), cell % cols == 0 {
                    let row = cell / cols
                    for col in 0..<cols {
                        let b = bytes[offset + 1 + col]
                        if row == 0 {
                            rawByteRow0.setItem(at: col, value: b)
                        }
                        let ch = HyundaiHHTProtocol.decodeHHTByte(b)
                        if var line = screenBuffer.item(at: row), line.item(at: col) != ch {
                            line.setItem(at: col, value: ch)
                            screenBuffer.setItem(at: row, value: line)
                            changed = true
                        }
                    }
                }
                offset += rowLen
            }
            if changed {
                scheduleLCDFlush()
            }
        }
    }

    private func handleMcuCtrl(_ data: Data) {
        let b = [UInt8](data)
        if b.count == 11, b[0] == 0xB0 {               // mã dự án MCU đọc được lúc bắt tay
            let chars = b[1...].filter { $0 >= 0x21 && $0 <= 0x7E }
            if let proj = String(bytes: chars, encoding: .ascii), !proj.isEmpty {
                updateUI {
                    if self.projectNo != proj { self.projectNo = proj }
                }
            }
            return
        }
        guard b.count >= 20 else { return }
        let blank = String(repeating: " ", count: HyundaiHHTProtocol.lcdCols)
        if b[0] < 3 {                                  // mạch còn chạy bản .ino cũ
            if mcuFirstFrame {
                setLCD(l1: "OLD MCU FIRMWARE    ", l2: "FLASH NEW .INO      ", l3: blank, l4: blank)
            }
            return
        }
        let state = Int((b[1] >> 4) & 0x03)
        let echo = (b[1] & 0x04) != 0
        let pcb = (b[1] & 0x08) != 0
        if state != mcuHsState {
            mcuHsState = state
            let names = ["CHỜ APP", "CHỜ TỦ TRẢ PHIÊN", "CHỜ WBMAIN", "ĐANG CHẠY"]
            recordNote("MCU HS: " + names[state] + " | phiên=" + (echo ? "OK" : "--") + " WBMAIN=" + (pcb ? "OK" : "--"))
            if state == 3, mcuFirstFrame {
                setLCD(l1: echo ? "CONNECTED TO BOARD  " : "NO REPLY FROM BOARD ", l2: "WAITING LCD DATA... ", l3: blank, l4: blank)
            }
        }
        func u16(_ i: Int) -> Int { return Int(b[i]) | (Int(b[i + 1]) << 8) }
        func u32(_ i: Int) -> Int { return u16(i) | (u16(i + 2) << 16) }
        let cabinetLive = (b[1] & 0x02) != 0
        var t = "MCU rx=" + String(u32(2))
        t += " frm=" + String(u32(6))
        t += " drop=" + String(u16(10))
        t += " bad=" + String(u16(12))
        t += " mtu=" + String(u16(14))
        t += " key=" + String(u16(16)) + "/" + String(u16(18))
        t += cabinetLive ? " cab=ON" : " cab=OFF"
        mcuStatsText = t
        scheduleTxMonitorFlush()
    }

    private func handleBridgeStats(_ data: Data) {
        let b = [UInt8](data)
        guard b.count >= 20, b[0] == 0xB1 else { return }
        func u16(_ i: Int) -> Int { return Int(b[i]) | (Int(b[i + 1]) << 8) }
        func u32(_ i: Int) -> Int { return u16(i) | (u16(i + 2) << 16) }
        var t = "nRF tủ->" + String(u32(1)) + "B  app->" + String(u32(5)) + "B"
        t += "  phím=" + String(u16(9)) + " cuối=" + String(format: "%02X", b[17])
        t += "\nnRF lỗi khung=" + String(u16(11)) + " tràn=" + String(u16(13))
        t += " rớt=" + String(u16(15)) + " mtu=" + String(u16(18))
        mcuStatsText = t
        updateUI {
            if self.bridgeStats != t { self.bridgeStats = t }
        }
        scheduleTxMonitorFlush()
    }

    private func mcuTouchDown(_ key: UInt8) {
        isFingerDown = true
        currentKey = key
        keyDownTimestamp = Date()
        mcuQueueKey(key)
    }

    private func mcuTouchUp(_ key: UInt8) {
        guard isFingerDown, currentKey == key else { return }
        isFingerDown = false
        currentKey = HyundaiHHTProtocol.keyNUL
        mcuQueueKey(HyundaiHHTProtocol.keyNUL)
    }

    private func mcuQueueKey(_ value: UInt8) {
        if mcuTxQueue.count >= 16 { mcuTxQueue.removeFirst() }
        mcuTxQueue.append(value)
        mcuPump()
    }

    private func mcuPump() {
        guard isMcuMode, let peripheral = connectedPeripheral, let char = mcuKeyChar else { return }
        let noResponse = char.properties.contains(.writeWithoutResponse)
        while !mcuTxQueue.isEmpty {
            if noResponse && !peripheral.canSendWriteWithoutResponse {
                if !pumpRetryScheduled {
                    pumpRetryScheduled = true
                    bleQueue.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                        guard let self = self else { return }
                        self.pumpRetryScheduled = false
                        self.mcuPump()
                    }
                }
                return
            }
            let value = mcuTxQueue.removeFirst()
            let packet = Data([value])
            recordTX(packet)
            peripheral.writeValue(packet, for: char, type: noResponse ? .withoutResponse : .withResponse)
        }
    }

    private func resetMcuLink() {
        isMcuMode = false
        mcuLcdChar = nil
        mcuKeyChar = nil
        mcuCtrlChar = nil
        mcuTxQueue.removeAll()
        mcuLcdBuffer.removeAll()
        mcuFirstFrame = true
        mcuStatsText = ""
        updateUI { self.bridgeStats = "" }
        mcuHsState = -1
    }

    private func startHyundaiHandshake() {
        guard isStreaming, writeCharacteristic != nil, handshakePhase == .idle else { return }
        connectionTimeoutWork?.cancel()
        connectionTimeoutWork = nil
        handshakeGen += 1
        handshakeNoEcho = false
        if txMonitorFlag {
            txMonitorBuffer.removeAll(); rxMonitorBuffer.removeAll()
            txMonitorNulCount = 0; rxMonitorTotal = 0; txMonitorLowRx.removeAll()
        }
        if activeBoard == .hrgc {
            handshakeNoEcho = false
            finishHandshakeAndStartLoop() // Nhảy thẳng vào phát NUL 100ms và đọc LCD ngay lập tức
            return
        }
        sendHandshakeChallenge()
    }

    private func sendHandshakeChallenge() {
        let gen = handshakeGen
        handshakePhase = .waitingSessionVerify
        handshakeBuffer = Data()
        recordNote("HANDSHAKE chuẩn (1 lần)")

        enqueuePacket(HyundaiHHTProtocol.makeSession())

        handshakeTimeoutWork?.cancel()
        let timeoutWork = DispatchWorkItem { [weak self] in
            guard let self = self, self.handshakeGen == gen,
                  self.handshakePhase == .waitingSessionVerify else { return }
            self.handshakeNoEcho = true
            self.finishHandshakeAndStartLoop()
        }
        handshakeTimeoutWork = timeoutWork
        bleQueue.asyncAfter(deadline: .now() + 0.85, execute: timeoutWork)
    }

    private static func sessionMatchEndIndex(in data: Data) -> Int? {
        let bytes = [UInt8](data)
        guard bytes.count >= 8 else { return nil }
        for offset in 0...(bytes.count - 8) {
            let sub = Data(bytes[offset..<(offset + 8)])
            if HyundaiHHTProtocol.verifySession(sub) {
                return offset + 8
            }
        }
        return nil
    }

    private func handleHandshakeRX(_ data: Data) {
        handshakeBuffer.append(data)
        if handshakePhase == .waitingSessionVerify {
            if let matchEnd = Self.sessionMatchEndIndex(in: handshakeBuffer) {
                handshakeTimeoutWork?.cancel()
                let leftover = handshakeBuffer.count > matchEnd
                    ? Data(handshakeBuffer.dropFirst(matchEnd))
                    : Data()
                handshakeBuffer = Data()
                enqueuePacket(Data([0x4F, 0x4B]))
                if activeBoard.pcbCodeIndices.isEmpty {
                    finishHandshakeAndStartLoop()
                    if !leftover.isEmpty {
                        parseHyundaiStream(leftover)
                    }
                    return
                }

                let gen = self.handshakeGen
                handshakePhase = .waitingPcbInfo
                if !leftover.isEmpty {
                    handshakeBuffer.append(leftover)
                }
                bleQueue.asyncAfter(deadline: .now() + 0.11) { [weak self] in
                    guard let self = self,
                          self.handshakeGen == gen,
                          self.handshakePhase == .waitingPcbInfo else { return }
                    let pending = self.handshakeBuffer
                    self.handshakeBuffer = Data()
                    self.sendSelectedPcbInfo()
                    if !pending.isEmpty {
                        self.handleHandshakeRX(pending)
                    }
                }
            }
        } else if handshakePhase == .waitingPcbInfo {
            if let wbMainRange = handshakeBuffer.range(of: Data("WBMAIN".utf8)) {
                let startIdx = wbMainRange.lowerBound
                if handshakeBuffer.count >= startIdx + 28 {
                    let infoPacket = handshakeBuffer.subdata(in: startIdx..<(startIdx + 28))
                    let projBytes = infoPacket.subdata(in: 6..<16).filter { $0 >= 0x21 && $0 <= 0x7E }
                    if let projStr = String(data: Data(projBytes), encoding: .ascii),
                       !projStr.isEmpty {
                        updateUI {
                            if self.projectNo == "--" {
                                self.projectNo = projStr
                            }
                        }
                    }
                    let remainingStart = startIdx + 28
                    let leftoverData = handshakeBuffer.count > remainingStart
                        ? handshakeBuffer.subdata(in: remainingStart..<handshakeBuffer.count)
                        : Data()
                    handshakeTimeoutWork?.cancel()
                    finishHandshakeAndStartLoop()
                    if !leftoverData.isEmpty {
                        parseHyundaiStream(leftoverData)
                    }
                }
            }
        }
    }

    private func sendSelectedPcbInfo() {
        pcbTryStep = 0
        sendNextPcbAttempt()
    }

    private func sendNextPcbAttempt() {
        guard handshakePhase == .waitingPcbInfo else { return }
        let indices = activeBoard.pcbCodeIndices
        guard pcbTryStep < indices.count else {
            finishHandshakeAndStartLoop()
            return
        }
        let gen = self.handshakeGen
        handshakeBuffer = Data()
        let codeIndex = indices[pcbTryStep]
        enqueuePacket(HyundaiHHTProtocol.pcbHandshakePacket(index: codeIndex))
        handshakeTimeoutWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self,
                  self.handshakeGen == gen,
                  self.handshakePhase == .waitingPcbInfo else { return }
            self.pcbTryStep += 1
            self.sendNextPcbAttempt()
        }
        handshakeTimeoutWork = work
        let waitTime: TimeInterval = (pcbTryStep + 1 < indices.count) ? 0.85 : 1.0
        bleQueue.asyncAfter(deadline: .now() + waitTime, execute: work)
    }

    private func finishHandshakeAndStartLoop() {
        handshakeTimeoutWork?.cancel()
        handshakeTimeoutWork = nil
        handshakeBuffer = Data()
        handshakePhase = .established
        nulSinceKey = 99
        setLCD(l1: handshakeNoEcho ? "NO REPLY FROM BOARD " : "CONNECTED TO BOARD  ", l2: "WAITING LCD DATA... ", l3: "                    ", l4: "                    ")
        enqueueWrite(HyundaiHHTProtocol.keyNUL)
        startHeartbeat()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        // Bộ đếm của cầu nối nRF: không phải dữ liệu tủ, không được đưa vào bắt tay / parser LCD
        if characteristic.uuid == HyundaiHHTProtocol.brgStatChar {
            handleBridgeStats(data)
            return
        }
        if isMcuMode {
            if characteristic.uuid == HyundaiHHTProtocol.mcuLcdChar {
                recordRXPacket(data, established: true)
                handleMcuFrame(data)
            } else if characteristic.uuid == HyundaiHHTProtocol.mcuCtrlChar {
                handleMcuCtrl(data)
            }
            return
        }
        self.recordRXPacket(data, established: self.handshakePhase == .established)
        if self.handshakePhase != .established {
            self.handleHandshakeRX(data)
            return
        }
        self.parseHyundaiStream(data)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        self.writeInFlight = false
        self.pumpWrites()
    }

    // Parser theo luật app Android (hàm Y(int)): byte >= 0x80 là địa chỉ; NUL bỏ qua (không vẽ, không dịch);
    // chưa có địa chỉ hợp lệ thì bỏ ký tự; vượt cột 20 thì bỏ (không xuống dòng).
    private func parseHyundaiStream(_ data: Data) {
        var isUpdated = false
        let cols = HyundaiHHTProtocol.lcdCols
        for byte in data {
            recordRXLow(byte)
            if (byte & 0x80) == 0x80 {
                if let cell = HyundaiHHTProtocol.lcdCellIndex(forAddressByte: byte) {
                    caretY = cell / cols
                    caretX = cell % cols
                    caretValid = true
                } else {
                    caretValid = false
                }
                continue
            }
            if byte == 0 || !caretValid { continue }
            if caretX < cols && caretY < HyundaiHHTProtocol.lcdRows {
                if caretY == 0 {
                    rawByteRow0.setItem(at: caretX, value: byte)
                }
                let char = HyundaiHHTProtocol.decodeHHTByte(byte)
                if var row = screenBuffer.item(at: caretY), row.item(at: caretX) != char {
                    row.setItem(at: caretX, value: char)
                    screenBuffer.setItem(at: caretY, value: row)
                    isUpdated = true
                }
            }
            caretX += 1
        }
        if isUpdated {
            scheduleLCDFlush()
        }
    }

    private func scheduleLCDFlush() {
        guard !flushScheduled else { return }
        flushScheduled = true
        bleQueue.asyncAfter(deadline: .now() + lcdFlushInterval) { [weak self] in
            guard let self = self else { return }
            self.flushScheduled = false
            guard self.isStreaming, self.handshakePhase == .established else { return }
            self.flushLCD()
        }
    }

    // MARK: - Ngữ cảnh dò lỗi (an toàn luồng)
    private struct ErrorScanContext {
        var ctcFault = false
        var inverter = false
        var history = false
        var cabinet: ElevatorCabinetType = .wb
        var gen = 0
    }
    private var scanContext = ErrorScanContext()
    private var uiScanGen = 0

    private func syncScanContext() {
        uiScanGen += 1
        let ctx = ErrorScanContext(ctcFault: ctcFaultMode, inverter: inverterErrorMode,
                                   history: historyLine3Only, cabinet: cabinetType, gen: uiScanGen)
        bleQueue.async { self.scanContext = ctx }
    }

    func scanErrorsFromLCD() {
        bleQueue.async { self.runErrorScan(l2: nil, l3: nil, l4: nil) }
    }

    private func flushLCD() {
        let l1 = String(screenBuffer.item(at: 0) ?? [])
        let l2 = String(screenBuffer.item(at: 1) ?? [])
        let l3 = String(screenBuffer.item(at: 2) ?? [])
        let l4 = String(screenBuffer.item(at: 3) ?? [])

        if liteMode {
            publishLCD([l1, l2, l3, l4])
            return
        }
        syncCarTopModeFromLCD(lines: [l1, l2, l3, l4])
        syncDoorZoneFromLCD(row0Bytes: rawByteRow0, line1: l1)
        extractElevatorSpecs(line3: l3, line4: l4)
        updateLiftSim(lines: [l1, l2, l3, l4])
        runErrorScan(l2: l2, l3: l3, l4: l4)
        autoClearFixedError(line1: l1, rows: [l2, l3, l4])
        scanGroupParam(l2: l2, l3: l3, l4: l4)
        publishLCD([l1, l2, l3, l4])
    }

    private func runErrorScan(l2: String?, l3: String?, l4: String?) {
        let ctx = scanContext
        let scanToken = ctx.gen
        let cabinet = ctx.cabinet
        let row2 = l2 ?? line2
        let row3 = l3 ?? line3
        let row4 = l4 ?? line4
        // Danh sách lỗi cuộn trên LCD 4 dòng nên mục đang chọn không luôn nằm ở dòng 3:
        // ưu tiên dòng có con trỏ (> hoặc →), rồi tới dòng 3, 4, 2.
        let scanRows = ErrorRowOrder.cursorFirst([row3, row4, row2])
        if ctx.ctcFault {
            if let ctc = CTCErrorDatabase.match(lines: scanRows, cabinet: cabinet) {
                updateUI {
                    guard self.ctcFaultMode, self.manualErrorSearch.isEmpty else { return }
                    if self.detectedCTCErrorID != ctc.id { self.detectedCTCErrorID = ctc.id }
                }
            }
            return
        }
        if GroupParamDatabase.isSubItemRow(row3) { return }
        if ctx.inverter {
            if let inv = InverterErrorDatabase.match(lines: scanRows, cabinet: cabinet) {
                updateUI {
                    guard self.inverterErrorMode, self.manualErrorSearch.isEmpty else { return }
                    if self.detectedInverterError != inv { self.detectedInverterError = inv }
                }
            }
            return
        }
        let db = ElevatorErrorDatabase.shared.errors(for: cabinet)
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
            return u3.range(of: #"^\([0-9]+\)"#, options: .regularExpression) != nil
                || u4.range(of: #"CODE:\s*[0-9]{1,3}"#, options: .regularExpression) != nil
        }()
        let useHistoryBranch = ctx.history && isHistoryScreen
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
                .replacingOccurrences(of: #"^\([0-9]+\)"#, with: "", options: .regularExpression)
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
                add(ElevatorErrorDetail(id: cabinet.rawValue + "-LCD-" + lcdName + "-" + String(num),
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
            for row in ErrorRowOrder.cursorFirst([row2, row3, row4]) {
                let upper = row.uppercased().trimmingCharacters(in: .whitespaces)
                if upper.range(of: #"^\([0-9]+\)"#, options: .regularExpression) != nil { continue }
                if let bRange = upper.range(of: #"\[\s*[0-9]{1,3}\s*\]"#, options: .regularExpression) {
                    let digits = upper[bRange].filter { $0.isNumber }
                    guard let num = Int(digits) else { continue }
                    let namePart = String(upper[..<bRange.lowerBound])
                        .replacingOccurrences(of: "→", with: "")
                        .replacingOccurrences(of: "▲", with: "")
                        .replacingOccurrences(of: "▼", with: "")
                        .trimmingCharacters(in: .whitespaces)
                    if !namePart.isEmpty {
                        let fullLcdSignature = namePart + " [" + String(format: "%03d", num) + "]"
                        let cleanLcdSig = fullLcdSignature.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "_", with: "")
                        if let match = db.first(where: {
                            let dbSig = $0.errorName.uppercased() + " [" + String(format: "%03d", $0.code) + "]"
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
                    guard self.uiScanGen == scanToken,
                          self.historyLine3Only,
                          self.manualErrorSearch.isEmpty else { return }
                    if self.detectedError != nil { self.detectedError = nil }
                }
            }
            return
        }
        let candidates = found
        let isHistoryMode = useHistoryBranch
        updateUI {
            guard self.uiScanGen == scanToken,
                  self.manualErrorSearch.isEmpty else { return }
            if !isHistoryMode, let current = self.detectedError, candidates.contains(where: { $0.id == current.id }) { return }
            self.detectedError = candidates[0]
        }
    }

    private func autoClearFixedError(line1: String, rows: [String]) {
        let isStatusScreen = line1.range(of: #"[0-9]{2}:[0-9]{2}:[0-9]{2}"#, options: .regularExpression) != nil
        let errorPattern = #"(^|[^A-Z])ER_|\[\s*[0-9]{1,3}\s*\]"#
        let specialGT = ["HOIST SAFETY", "DISABLE_AUTO", "GOV_TRIP_CTRL", "INSPECTION_SWITCH_ON", "BKS_OFF_DETECT"]
        let hasErrorText = rows.contains { row in
            let upper = row.uppercased()
            return upper.range(of: errorPattern, options: .regularExpression) != nil
                || specialGT.contains(where: { upper.contains($0) })
        }

        if !isStatusScreen || hasErrorText {
            clearErrorWork?.cancel()
            clearErrorWork = nil
            return
        }
        guard clearErrorWork == nil else { return }

        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.clearErrorWork = nil
            self.updateUI {
                if self.detectedError != nil && self.manualErrorSearch.isEmpty {
                    self.detectedError = nil
                }
            }
        }
        clearErrorWork = work
        bleQueue.asyncAfter(deadline: .now() + 3, execute: work)
    }

    func clearLiftSim() {
        bleQueue.async {
            self.hideLiftSimWork?.cancel()
            self.hideLiftSimWork = nil
            self.updateUI {
                self.liftSim = nil
            }
        }
    }

    private func updateLiftSim(lines: [String]) {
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
            let isFloorOnRight = reading.floorIndex != nil && reading.floor == nil
            if reading.direction != nil { lastDirectionSeen = Date() }
            let directionSeenRecently = Date().timeIntervalSince(lastDirectionSeen) < 1.5

            updateUI {
                var heldDirection: LiftDirection? = nil
                if !isFloorOnRight {
                    if let seen = reading.direction {
                        heldDirection = seen
                    } else if reading.motion == nil && directionSeenRecently {
                        heldDirection = self.liftSim?.direction
                    }
                }
                let defaultMotion: LiftMotion = heldDirection != nil
                    ? .closed
                    : (reading.isMoveMode
                        ? .opened
                        : ((self.liftSim?.isMoveMode == true) ? .closed : (self.liftSim?.motion ?? .closed)))
                let next = LiftSimState(floor: shownFloor ?? self.liftSim?.floor ?? "--",
                                        motion: reading.motion ?? defaultMotion,
                                        direction: heldDirection,
                                        isMoveMode: reading.isMoveMode)
                if self.liftSim != next {
                    self.liftSim = next
                }
                if self.liftSimPreview != next {
                    self.liftSimPreview = next
                }
            }
        } else {
            let isFloorOnRightPreview = reading.floorIndex != nil && reading.floor == nil
            updateUI {
                let preview = LiftSimState(floor: shownFloor ?? self.liftSimPreview.floor,
                                           motion: reading.motion ?? self.liftSimPreview.motion,
                                           direction: isFloorOnRightPreview ? nil : reading.direction,
                                           isMoveMode: false)
                if self.liftSimPreview != preview {
                    self.liftSimPreview = preview
                }
            }
            if hideLiftSimWork == nil {
                let work = DispatchWorkItem { [weak self] in
                    guard let self = self else { return }
                    self.hideLiftSimWork = nil
                    self.updateUI {
                        if self.liftSim != nil {
                            self.liftSim = nil
                        }
                    }
                }
                hideLiftSimWork = work
                bleQueue.asyncAfter(deadline: .now() + 0.6, execute: work)
            }
        }
    }

    func clearGroupParam() {
        bleQueue.async {
            self.groupParamWork?.cancel()
            self.groupParamWork = nil
            self.pendingGroupParam = nil
            self.updateUI {
                self.detectedGroupParam = nil
            }
        }
    }

    private func scanGroupParam(l2: String, l3: String, l4: String) {
        guard isStreaming, handshakePhase == .established,
              activeBoard == .wbvf || activeBoard == .gsp else { return }
        let found = GroupParamDatabase.match(line2: l2, line3: l3, line4: l4)
        guard found != pendingGroupParam else { return }
        pendingGroupParam = found
        groupParamWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.groupParamWork = nil
            guard self.isStreaming, self.handshakePhase == .established else { return }
            self.updateUI {
                if self.detectedGroupParam != found {
                    self.detectedGroupParam = found
                }
            }
        }
        groupParamWork = work
        bleQueue.asyncAfter(deadline: .now() + 0.15, execute: work)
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
                detectedCTCErrorID = nil
                scanErrorsFromLCD()
            } else {
                detectedCTCErrorID = CTCErrorDatabase.search(q, cabinet: cabinetType)?.id
            }
            return
        }
        if inverterErrorMode {
            if q.isEmpty {
                detectedInverterError = nil
                scanErrorsFromLCD()
            } else {
                detectedInverterError = InverterErrorDatabase.search(q, cabinet: cabinetType)
            }
            return
        }
        let db = ElevatorErrorDatabase.shared.errors(for: cabinetType)
        guard !q.isEmpty else {
            detectedError = nil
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
        } else {
            detectedError = nil
        }
    }

    private func syncDoorZoneFromLCD(row0Bytes: [UInt8], line1: String) {
        let prefixBytes = row0Bytes.prefix(3)
        var flagByte = prefixBytes.first(where: { $0 >= 3 && $0 <= 7 })
        let hasStatusText = line1.contains(":") || line1.contains("_Drive")
        if flagByte == nil && hasStatusText {
            flagByte = prefixBytes.first(where: { $0 == 45 || $0 == 95 })
        }
        let isStatusHeader = hasStatusText || flagByte != nil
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
                ul = "1"; dz = "0"; dl = "1"
            case 4:
                ul = "1"; dz = "0"; dl = "0"
            case 3:
                ul = "0"; dz = "1"; dl = "1"
            case 45:
                ul = "0"; dz = "1"; dl = "0"
            case 95:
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
        }
    }

    private func clearScreenBuffer() {
        screenBuffer = Array(
            repeating: Array(repeating: Character(" "), count: HyundaiHHTProtocol.lcdCols),
            count: HyundaiHHTProtocol.lcdRows
        )
        rawByteRow0 = Array(repeating: 0x20, count: HyundaiHHTProtocol.lcdCols)
        caretX = 0
        caretY = 0
        caretValid = false
    }

    // MARK: - Điều khiển phím (Ngưỡng 0.45s + Ép gửi NUL dứt khoát khi nhả phím)
    private func registerTouchAndCheckBurst() -> Bool {
        let now = Date()
        if now < touchBurstCooldownUntil {
            return true
        }
        recentTouchTimestamps.append(now)
        recentTouchTimestamps.removeAll { now.timeIntervalSince($0) > touchBurstWindow }

        if recentTouchTimestamps.count >= touchBurstMaxEvents {
            recentTouchTimestamps.removeAll()
            touchBurstCooldownUntil = now.addingTimeInterval(touchBurstCooldownDuration)
            stopKey()
            if isMcuMode {
                mcuTxQueue.removeAll()
                mcuQueueKey(HyundaiHHTProtocol.keyNUL)
            } else {
                txQueue.removeAll()
                if handshakePhase == .established {
                    queueDefiniteNUL()
                }
            }
            recordNote("TOUCH BURST GUARD: PAUSE 0.6s")
            return true
        }
        return false
    }

    func touchDownHHTKey(_ keyCode: UInt8) {
        hapticGenerator.impactOccurred()
        hapticGenerator.prepare()
        bleQueue.async {
            guard self.writeCharacteristic != nil, self.handshakePhase == .established else { return }
            guard !self.registerTouchAndCheckBurst() else { return }
            if self.isMcuMode {
                self.mcuTouchDown(keyCode)
                return
            }

            self.pendingReleaseWorkItem?.cancel()
            self.pendingReleaseWorkItem = nil

            if self.isFingerDown || self.currentKey != HyundaiHHTProtocol.keyNUL {
                self.keyRepeatTimer?.cancel()
                self.keyRepeatTimer = nil
                self.isRepeating = false
                self.queueDefiniteNUL()
            }

            self.keyPressSeq += 1
            let seq = self.keyPressSeq
            self.isFingerDown = true
            self.currentKey = keyCode
            self.keyDownTimestamp = Date()

            self.bleQueue.asyncAfter(deadline: .now() + self.keySendDelay) { [weak self] in
                guard let self = self, self.keyPressSeq == seq, self.currentKey == keyCode,
                      self.handshakePhase == .established else { return }
                self.sendKeyNow(keyCode)
            }
            self.startKeyRepeat(keyCode, seq: seq)
        }
    }

    func touchUpHHTKey(_ keyCode: UInt8) {
        bleQueue.async {
            if self.isMcuMode {
                self.mcuTouchUp(keyCode)
                return
            }
            guard self.isFingerDown, self.currentKey == keyCode else { return }
            self.isFingerDown = false
            self.keyRepeatTimer?.cancel()
            self.keyRepeatTimer = nil
            self.isRepeating = false

            let seq = self.keyPressSeq
            let remaining = max(0, self.keyMinHold - Date().timeIntervalSince(self.keyDownTimestamp))
            let work = DispatchWorkItem { [weak self] in
                guard let self = self, self.keyPressSeq == seq, !self.isFingerDown,
                      self.currentKey == keyCode else { return }
                self.pendingReleaseWorkItem = nil   // trước đây quên xóa -> nhịp NUL chết sau lần nhả phím đầu tiên
                self.currentKey = HyundaiHHTProtocol.keyNUL
                if self.handshakePhase == .established {
                    self.txQueue.removeAll { $0 != Data([HyundaiHHTProtocol.keyNUL]) }
                    self.queueDefiniteNUL()
                }
            }
            self.pendingReleaseWorkItem = work
            self.bleQueue.asyncAfter(deadline: .now() + remaining, execute: work)
        }
    }

    private func sendKeyNow(_ key: UInt8) {
        lastKeyTx = Date()
        enqueueWrite(key)
    }

    private func startKeyRepeat(_ key: UInt8, seq: Int) {
        keyRepeatTimer?.cancel()
        let start = Date()
        let timer = DispatchSource.makeTimerSource(queue: bleQueue)
        timer.schedule(deadline: .now() + tapHoldRepeatDelay, repeating: keyRepeatInterval)
        timer.setEventHandler { [weak self] in
            guard let self = self, self.keyPressSeq == seq, self.isFingerDown,
                  self.currentKey == key, self.handshakePhase == .established else { return }
            if Date().timeIntervalSince(start) > self.keyRepeatSafetyLimit {
                self.releaseAllKeys()
                return
            }
            self.isRepeating = true
            self.sendKeyNow(key)
        }
        timer.resume()
        keyRepeatTimer = timer
    }

    private func stopKey() {
        keyPressSeq += 1
        pendingReleaseWorkItem?.cancel()
        pendingReleaseWorkItem = nil
        keyRepeatTimer?.cancel()
        keyRepeatTimer = nil
        isRepeating = false
        isFingerDown = false
        currentKey = HyundaiHHTProtocol.keyNUL
    }

    func releaseAllKeys() {
        bleQueue.async {
            self.stopKey()
            if self.isMcuMode {
                self.mcuTxQueue.removeAll()
                if self.handshakePhase == .established {
                    self.mcuQueueKey(HyundaiHHTProtocol.keyNUL)
                }
                return
            }
            self.txQueue.removeAll()
            if self.handshakePhase == .established {
                self.queueDefiniteNUL()
            }
        }
    }

    private func queueDefiniteNUL() {
        let nul = Data([HyundaiHHTProtocol.keyNUL])
        txQueue.removeAll { $0 == nul }
        txQueue.append(nul)
        pumpWrites()
    }

    private func startHeartbeat() {
        heartbeatTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: bleQueue)
        timer.schedule(deadline: .now() + heartbeatNULInterval, repeating: heartbeatNULInterval)
        timer.setEventHandler { [weak self] in
            self?.protocolTick()
        }
        timer.resume()
        heartbeatTimer = timer
    }

    private func protocolTick() {
        guard handshakePhase == .established else { return }
        guard !isFingerDown, !isRepeating,
              currentKey == HyundaiHHTProtocol.keyNUL else { return }
        guard Date().timeIntervalSince(lastTxTimestamp) >= heartbeatMinGap,
              Date().timeIntervalSince(lastKeyTx) >= heartbeatMinGap else { return }
        enqueueWrite(HyundaiHHTProtocol.keyNUL)
    }

    private func enqueueWrite(_ byte: UInt8) {
        enqueuePacket(Data([byte]))
    }

    private func enqueuePacket(_ packet: Data) {
        if handshakePhase == .established {
            let isNul = (packet == Data([HyundaiHHTProtocol.keyNUL]))
            if !isNul {
                var keptOneNul = false
                txQueue.removeAll { item in
                    if item == Data([HyundaiHHTProtocol.keyNUL]) {
                        if !keptOneNul {
                            keptOneNul = true
                            return false
                        }
                        return true
                    }
                    return false
                }
            } else {
                if !txQueue.isEmpty { return }
            }
            if txQueue.count >= 4 {
                txQueue.removeFirst()
            }
        }
        txQueue.append(packet)
        pumpWrites()
    }

    private func isHandshakePacket(_ packet: Data) -> Bool {
        if handshakePhase == .waitingSessionVerify || handshakePhase == .waitingPcbInfo {
            return true
        }
        return (packet.count >= 20 && packet.starts(with: Data("WBHHT".utf8)))
            || packet.starts(with: Data("GTHHT".utf8))
    }

    private func pumpWrites() {
        if writeInFlight && Date().timeIntervalSince(writeInFlightSince) > 1.0 {
            writeInFlight = false
        }
        guard !writeInFlight, !txQueue.isEmpty,
              let peripheral = connectedPeripheral,
              let char = writeCharacteristic else { return }

        let canNoResp = char.properties.contains(.writeWithoutResponse)
        let canWithResp = char.properties.contains(.write)
        var packet = txQueue.removeFirst()

        // Gói bắt tay (22-byte PCB / session): ưu tiên .withResponse nếu có để tránh chẻ 20B + 2B gây timeout RS232/LAN
        let forceWithResponse = isHandshakePacket(packet) && canWithResp
        let useNoResponse = !forceWithResponse && canNoResp

        if useNoResponse && !peripheral.canSendWriteWithoutResponse {
            txQueue.insert(packet, at: 0)
            schedulePumpRetry(after: 0.05)
            return
        }

        if useNoResponse {
            let maxLen = max(1, peripheral.maximumWriteValueLength(for: .withoutResponse))
            if packet.count > maxLen {
                txQueue.insert(Data(packet.dropFirst(maxLen)), at: 0)
                packet = Data(packet.prefix(maxLen))
            }
        }
        lastTxTimestamp = Date()
        recordTX(packet)

        if packet == Data([HyundaiHHTProtocol.keyNUL]) {
            nulSinceKey = min(nulSinceKey + 1, 99)
        } else {
            nulSinceKey = 0
        }

        if useNoResponse {
            peripheral.writeValue(packet, for: char, type: .withoutResponse)
            if !txQueue.isEmpty {
                schedulePumpRetry(after: 0.01)
            }
        } else {
            writeInFlight = true
            writeInFlightSince = Date()
            peripheral.writeValue(packet, for: char, type: .withResponse)
        }
    }

    private func schedulePumpRetry(after delay: TimeInterval) {
        guard !pumpRetryScheduled else { return }
        pumpRetryScheduled = true
        bleQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self else { return }
            self.pumpRetryScheduled = false
            self.pumpWrites()
        }
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        if isMcuMode {
            mcuPump()
        } else {
            pumpWrites()
        }
    }

    private func startRSSITimer() {
        rssiTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: bleQueue)
        timer.schedule(deadline: .now() + 1.5, repeating: 1.5)
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.connectedPeripheral?.readRSSI()
        }
        timer.resume()
        rssiTimer = timer
    }

    private func stopTimers() {
        connectionTimeoutWork?.cancel()
        connectionTimeoutWork = nil
        handshakeGen += 1
        heartbeatTimer?.cancel()
        heartbeatTimer = nil
        rssiTimer?.cancel()
        rssiTimer = nil
        handshakeTimeoutWork?.cancel()
        handshakeTimeoutWork = nil
        stopKey()
        recentTouchTimestamps.removeAll()
        touchBurstCooldownUntil = .distantPast
        resetMcuLink()
        nulSinceKey = 99
        txQueue.removeAll()
        writeInFlight = false
    }
}

// Sắp thứ tự các dòng LCD khi dò lỗi: dòng có con trỏ chọn (> hoặc →) lên trước, giữ nguyên thứ tự còn lại.
enum ErrorRowOrder {
    static func hasCursor(_ row: String) -> Bool {
        guard let first = row.first(where: { $0 != " " }) else { return false }
        return first == ">" || first == "→"
    }
    static func cursorFirst(_ rows: [String]) -> [String] {
        rows.filter { hasCursor($0) } + rows.filter { !hasCursor($0) }
    }
}
