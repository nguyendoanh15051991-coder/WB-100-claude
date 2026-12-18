import SwiftUI
import Combine
import CoreBluetooth

// MARK: - Minimal SmartHHT Keypad (4x20 LCD + ESC/UP/DN/ENT)

private enum HHTProto {
    static let hm10Service      = CBUUID(string: "FFE0")
    static let hm10Char         = CBUUID(string: "FFE1")
    static let bt24AltService   = CBUUID(string: "FFF0")
    static let bt24AltReadChar  = CBUUID(string: "FFF1")
    static let bt24AltWriteChar = CBUUID(string: "FFF2")
    static let rn4870Service    = CBUUID(string: "49535343-FE7D-4AE5-8FA9-9FAFD205E455")
    static let rn4870Char       = CBUUID(string: "49535343-1E4D-4BD9-BA61-23C647249616")
    static let nrfService       = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
    static let nrfWriteChar     = CBUUID(string: "6E400002-B5A3-F393-E0A9-E50E24DCCA9E")
    static let nrfReadChar      = CBUUID(string: "6E400003-B5A3-F393-E0A9-E50E24DCCA9E")

    static let keyNUL: UInt8 = 0x00
    static let keyESC: UInt8 = 0x01
    static let keyUP:  UInt8 = 0x02
    static let keyDN:  UInt8 = 0x04
    static let keyENT: UInt8 = 0x08

    static let rows = 4
    static let cols = 20

    static let positionTable: [UInt8] = {
        var table: [UInt8] = []
        for i in 0..<20 { table.append(UInt8(0x00 + i)) } // Row 0: 0x80..0x93
        for i in 0..<20 { table.append(UInt8(0x40 + i)) } // Row 1: 0xC0..0xD3
        for i in 0..<20 { table.append(UInt8(0x14 + i)) } // Row 2: 0x94..0xA7
        for i in 0..<20 { table.append(UInt8(0x54 + i)) } // Row 3: 0xD4..0xE7
        return table
    }()

    static func decodeByte(_ byte: UInt8) -> Character {
        switch byte {
        case 1: return "▲"
        case 2: return "▼"
        case 126: return "→"
        case 127: return "←"
        case 32...125: return Character(UnicodeScalar(byte))
        default: return " "
        }
    }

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
        return (UInt8((v3 >> 8) & 0xFF), UInt8(v3 & 0xFF))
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
            if bytes[offset + 2] == s1.0 && bytes[offset + 3] == s1.1
                && bytes[offset + 6] == s2.0 && bytes[offset + 7] == s2.1 {
                return true
            }
        }
        return false
    }

    static func pcbPacket(isGSP: Bool) -> Data {
        let code = isGSP ? "GTHHT000000000000012" : "WBHHTWBSMARTHHT00012"
        var p = Data(code.utf8)
        p.append(contentsOf: [0x01, 0x00])
        return p
    }
}

private struct MiniBLEDevice: Identifiable {
    let id: UUID
    let peripheral: CBPeripheral
    let name: String
    let rssi: Int
}

private final class MiniKeypadBLE: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var isConnected = false
    @Published var isScanning = false
    @Published var statusText = "Offline"
    @Published var devices: [MiniBLEDevice] = []
    @Published var rows: [String] = [
        "  HYUNDAI ELEVATOR  ",
        "    KEYPAD ONLY     ",
        "   4x20 LCD + KEYS  ",
        "  TAP SCAN TO PAIR  "
    ]

    private let bleQueue = DispatchQueue(label: "com.hyundai.minikeypad.ble", qos: .userInteractive)
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var readChar: CBCharacteristic?
    private var useGSP = false

    private enum Handshake { case idle, session, pcb, ready }
    private var handshake: Handshake = .idle
    private var hsBuffer = Data()
    private var txQueue: [Data] = []
    private var writeInFlight = false
    private var writeInFlightSince: Date = .distantPast
    private var heartbeat: DispatchSourceTimer?
    private var keyRepeat: DispatchSourceTimer?
    private var lastTx: Date = .distantPast

    private var screen: [[Character]] = Array(
        repeating: Array(repeating: " ", count: HHTProto.cols),
        count: HHTProto.rows
    )
    private var caretX = 0
    private var caretY = 0
    private var flushScheduled = false

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: bleQueue)
    }

    func scan() {
        bleQueue.async {
            guard self.central.state == .poweredOn else { return }
            DispatchQueue.main.async {
                self.devices.removeAll()
                self.isScanning = true
                self.statusText = "Scanning..."
            }
            self.central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
            self.bleQueue.asyncAfter(deadline: .now() + 8) { [weak self] in
                self?.stopScan()
            }
        }
    }

    func stopScan() {
        bleQueue.async {
            self.central.stopScan()
            DispatchQueue.main.async {
                self.isScanning = false
                if !self.isConnected { self.statusText = "Ready" }
            }
        }
    }

    func connect(to device: MiniBLEDevice, gsp: Bool) {
        bleQueue.async {
            self.central.stopScan()
            self.stopLoops()
            self.useGSP = gsp
            self.handshake = .idle
            self.hsBuffer = Data()
            self.txQueue.removeAll()
            self.writeInFlight = false
            self.writeChar = nil
            self.readChar = nil
            self.peripheral = device.peripheral
            device.peripheral.delegate = self
            DispatchQueue.main.async {
                self.isScanning = false
                self.statusText = "Connecting..."
            }
            self.central.connect(device.peripheral, options: nil)
        }
    }

    func disconnect() {
        bleQueue.async {
            self.stopLoops()
            if let p = self.peripheral {
                self.central.cancelPeripheralConnection(p)
            }
        }
    }

    private var activeKeyCode: UInt8? = nil
    private var pressSeq: Int = 0

    func pressDown(_ key: UInt8) {
        bleQueue.async {
            guard self.handshake == .ready, self.writeChar != nil else { return }
            if let current = self.activeKeyCode, current != key {
                self.keyRepeat?.cancel()
                self.keyRepeat = nil
                self.enqueue(Data([HHTProto.keyNUL]))
            }
            self.pressSeq += 1
            let seq = self.pressSeq
            self.activeKeyCode = key
            self.enqueue(Data([key]))
            self.keyRepeat?.cancel()
            let t = DispatchSource.makeTimerSource(queue: self.bleQueue)
            t.schedule(deadline: .now() + 0.45, repeating: 0.25)
            t.setEventHandler { [weak self] in
                guard let self = self, self.handshake == .ready,
                      self.pressSeq == seq, self.activeKeyCode == key else { return }
                self.enqueue(Data([key]))
            }
            t.resume()
            self.keyRepeat = t
        }
    }

    func pressUp(_ key: UInt8? = nil) {
        bleQueue.async {
            if let k = key, let current = self.activeKeyCode, current != k { return }
            self.pressSeq += 1
            self.activeKeyCode = nil
            self.keyRepeat?.cancel()
            self.keyRepeat = nil
            if self.handshake == .ready {
                self.enqueue(Data([HHTProto.keyNUL]))
            }
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        DispatchQueue.main.async {
            self.statusText = central.state == .poweredOn ? "Ready" : "No BT"
            if central.state != .poweredOn { self.isConnected = false }
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        let val = RSSI.intValue
        guard val != 127 else { return }
        let name = (peripheral.name?.isEmpty == false ? peripheral.name : (advertisementData[CBAdvertisementDataLocalNameKey] as? String)) ?? ""
        guard !name.isEmpty else { return }
        DispatchQueue.main.async {
            let item = MiniBLEDevice(id: peripheral.identifier, peripheral: peripheral, name: name, rssi: val)
            if let idx = self.devices.firstIndex(where: { $0.id == peripheral.identifier }) {
                self.devices[idx] = item
            } else {
                self.devices.append(item)
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        screen = Array(repeating: Array(repeating: " ", count: HHTProto.cols), count: HHTProto.rows)
        caretX = 0; caretY = 0; lineOverflowed = false
        DispatchQueue.main.async {
            self.isConnected = true
            self.statusText = peripheral.name ?? "BLE"
        }
        peripheral.discoverServices([HHTProto.hm10Service, HHTProto.bt24AltService, HHTProto.rn4870Service, HHTProto.nrfService])
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        stopLoops()
        handshake = .idle
        self.peripheral = nil
        DispatchQueue.main.async {
            self.isConnected = false
            self.statusText = "Offline"
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else { return }
        for s in services {
            if s.uuid == HHTProto.hm10Service { peripheral.discoverCharacteristics([HHTProto.hm10Char], for: s) }
            else if s.uuid == HHTProto.bt24AltService { peripheral.discoverCharacteristics([HHTProto.bt24AltReadChar, HHTProto.bt24AltWriteChar], for: s) }
            else if s.uuid == HHTProto.rn4870Service { peripheral.discoverCharacteristics([HHTProto.rn4870Char], for: s) }
            else if s.uuid == HHTProto.nrfService { peripheral.discoverCharacteristics([HHTProto.nrfWriteChar, HHTProto.nrfReadChar], for: s) }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let chars = service.characteristics else { return }
        for c in chars {
            if c.uuid == HHTProto.hm10Char || c.uuid == HHTProto.rn4870Char {
                writeChar = c; readChar = c; peripheral.setNotifyValue(true, for: c)
            } else if c.uuid == HHTProto.bt24AltWriteChar || c.uuid == HHTProto.nrfWriteChar {
                writeChar = c
            } else if c.uuid == HHTProto.bt24AltReadChar || c.uuid == HHTProto.nrfReadChar {
                readChar = c; peripheral.setNotifyValue(true, for: c)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == readChar?.uuid, writeChar != nil, handshake == .idle else { return }
        handshake = .session
        hsBuffer = Data()
        enqueue(HHTProto.makeSession())
        bleQueue.asyncAfter(deadline: .now() + 0.85) { [weak self] in
            guard let self = self, self.handshake != .ready else { return }
            self.enterReady()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        if handshake != .ready {
            hsBuffer.append(data)
            if handshake == .session && HHTProto.verifySession(hsBuffer) {
                hsBuffer = Data()
                enqueue(Data([0x4F, 0x4B]))
                handshake = .pcb
                bleQueue.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                    guard let self = self, self.handshake == .pcb else { return }
                    self.enqueue(HHTProto.pcbPacket(isGSP: self.useGSP))
                }
            } else if handshake == .pcb && hsBuffer.range(of: Data("WBMAIN".utf8)) != nil {
                enterReady()
            }
            return
        }
        parseLCD(data)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        writeInFlight = false
        pump()
    }

    private func enterReady() {
        handshake = .ready
        enqueue(Data([HHTProto.keyNUL]))
        heartbeat?.cancel()
        let t = DispatchSource.makeTimerSource(queue: bleQueue)
        t.schedule(deadline: .now() + 0.12, repeating: 0.12)
        t.setEventHandler { [weak self] in
            guard let self = self, self.handshake == .ready, self.keyRepeat == nil else { return }
            if Date().timeIntervalSince(self.lastTx) >= 0.12 {
                self.enqueue(Data([HHTProto.keyNUL]))
            }
        }
        t.resume()
        heartbeat = t
    }

    private var lineOverflowed = false

    private func parseLCD(_ data: Data) {
        var changed = false
        for b in data {
            if (b & 0x80) == 0x80 {
                if let idx = HHTProto.positionTable.firstIndex(of: b & 0x7F) {
                    caretY = idx / HHTProto.cols
                    caretX = idx % HHTProto.cols
                    lineOverflowed = false
                }
                // Byte >= 0x80 không khớp bảng DDRAM: bỏ qua để tránh làm lệch hàng
            } else {
                if lineOverflowed || caretX >= HHTProto.cols {
                    // Cấm wrap mù sang hàng kế tiếp khi thiếu byte địa chỉ mới
                    lineOverflowed = true
                    continue
                }
                if caretY < HHTProto.rows && caretX < HHTProto.cols {
                    let ch = HHTProto.decodeByte(b)
                    if screen[caretY][caretX] != ch {
                        screen[caretY][caretX] = ch
                        changed = true
                    }
                    caretX += 1
                }
            }
        }
        if changed && !flushScheduled {
            flushScheduled = true
            bleQueue.asyncAfter(deadline: .now() + 0.035) { [weak self] in
                guard let self = self else { return }
                self.flushScheduled = false
                let snapshot = self.screen.map { String($0) }
                DispatchQueue.main.async { self.rows = snapshot }
            }
        }
    }

    private func enqueue(_ packet: Data) {
        if handshake == .ready && packet == Data([HHTProto.keyNUL]) && !txQueue.isEmpty { return }
        if txQueue.count >= 4 { txQueue.removeFirst() }
        txQueue.append(packet)
        pump()
    }

    private func pump() {
        if writeInFlight && Date().timeIntervalSince(writeInFlightSince) > 1.0 { writeInFlight = false }
        guard !writeInFlight, !txQueue.isEmpty, let p = peripheral, let c = writeChar else { return }
        let noResp = c.properties.contains(.writeWithoutResponse)
        if noResp && !p.canSendWriteWithoutResponse {
            bleQueue.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.pump() }
            return
        }
        var pkt = txQueue.removeFirst()
        if noResp {
            let maxLen = max(1, p.maximumWriteValueLength(for: .withoutResponse))
            if pkt.count > maxLen {
                txQueue.insert(Data(pkt.dropFirst(maxLen)), at: 0)
                pkt = Data(pkt.prefix(maxLen))
            }
        }
        lastTx = Date()
        if noResp {
            p.writeValue(pkt, for: c, type: .withoutResponse)
            if !txQueue.isEmpty { bleQueue.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.pump() } }
        } else {
            writeInFlight = true
            writeInFlightSince = Date()
            p.writeValue(pkt, for: c, type: .withResponse)
        }
    }

    private func stopLoops() {
        heartbeat?.cancel(); heartbeat = nil
        keyRepeat?.cancel(); keyRepeat = nil
        activeKeyCode = nil
        pressSeq += 1
    }
}

struct KeypadOnlyView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var ble = MiniKeypadBLE()
    @State private var showPicker = false
    @State private var unlocked = false
    @State private var activeKey: UInt8? = nil

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Circle().fill(ble.isConnected ? Color.green : Color.red).frame(width: 9, height: 9)
                Text(ble.statusText).font(.headline).foregroundColor(.white)
                Spacer()
                Button(unlocked ? "Lock" : "Unlock") { unlocked.toggle(); if !unlocked { activeKey = nil; ble.pressUp() } }
                    .buttonStyle(.bordered)
                Button("Close") { activeKey = nil; ble.disconnect(); dismiss() }
                    .buttonStyle(.bordered)
                Button(ble.isConnected ? "Disconnect" : "Scan") {
                    if ble.isConnected { ble.disconnect() } else { ble.scan(); showPicker = true }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal)

            VStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { i in
                    Text(ble.rows[i])
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(red: 0.06, green: 0.16, blue: 0.05))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
            .background(Color(red: 0.56, green: 0.78, blue: 0.25))
            .cornerRadius(12)
            .padding(.horizontal)

            Spacer()

            HStack(spacing: 10) {
                keyBtn("ESC", HHTProto.keyESC, .red)
                keyBtn("UP",  HHTProto.keyUP,  .gray)
                keyBtn("DN",  HHTProto.keyDN,  .gray)
                keyBtn("ENT", HHTProto.keyENT, .green)
            }
            .padding(.horizontal)
            .padding(.bottom, 16)
        }
        .background(Color(red: 0.12, green: 0.13, blue: 0.15).ignoresSafeArea())
        .sheet(isPresented: $showPicker) {
            NavigationView {
                List(ble.devices) { d in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(d.name).font(.headline)
                        HStack {
                            Button("Connect WBVF") { showPicker = false; ble.connect(to: d, gsp: false) }
                            Spacer()
                            Button("Connect GSP")  { showPicker = false; ble.connect(to: d, gsp: true) }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .navigationTitle("BLE Devices")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showPicker = false } } }
            }
        }
    }

    private func keyBtn(_ title: String, _ code: UInt8, _ color: Color) -> some View {
        let isActive = (activeKey == code)
        let isBlocked = (activeKey != nil && activeKey != code)
        let enabled = unlocked && !isBlocked
        return Text(title)
            .font(.headline.bold())
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(color.opacity(enabled ? (isActive ? 1.0 : 0.9) : 0.35))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(isActive ? 0.95 : 0), lineWidth: 2)
            )
            .foregroundColor(.white)
            .cornerRadius(12)
            .contentShape(Rectangle())
            .opacity(enabled ? 1.0 : 0.65)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { _ in
                        guard unlocked else { return }
                        if activeKey == nil {
                            activeKey = code
                            ble.pressDown(code)
                        }
                    }
                    .onEnded { _ in
                        if activeKey == code {
                            activeKey = nil
                            ble.pressUp(code)
                        }
                    }
            )
    }
}
