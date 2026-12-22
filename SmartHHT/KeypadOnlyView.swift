import SwiftUI
import Combine
import CoreBluetooth

// MARK: - Keypad Only: màn hình LCD 4x20 + 4 phím ESC / UP / DN / ENT
// Dùng CHUNG HyundaiBLEManager với màn hình chính (cùng giao thức MCU / HM-10 / BT24, cùng luồng phím, cùng parser),
// chỉ bật "lite mode" để không quét lỗi / thông số / mô phỏng cửa. Không còn bản BLE riêng để lệch logic.
struct KeypadOnlyView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var ble: HyundaiBLEManager
    @State private var showPicker = false
    @State private var unlocked = false

    var body: some View {
        VStack(spacing: 14) {
            headerBar
            // LCD căn giữa, 20 ô trải đều bề ngang (cùng view với màn hình chính)
            LCDScreenView(lcd: ble.lcd, flash: false)
            if !ble.bridgeStats.isEmpty {
                Text(ble.bridgeStats)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.yellow)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
            Spacer()
            keypadRow
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.12, green: 0.13, blue: 0.15).ignoresSafeArea())
        .onAppear { ble.setLiteMode(true) }
        .onDisappear {
            ble.releaseAllKeys()
            ble.setLiteMode(false)
        }
        .sheet(isPresented: $showPicker) { pickerSheet }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(ble.isConnected ? Color.green : Color.red)
                .frame(width: 9, height: 9)
            Text(ble.statusText)
                .font(.headline)
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            Button(unlocked ? "Lock" : "Unlock") {
                unlocked.toggle()
                if !unlocked { ble.releaseAllKeys() }
            }
            .buttonStyle(.bordered)
            Button("Close") {
                ble.releaseAllKeys()
                dismiss()
            }
            .buttonStyle(.bordered)
            Button(ble.isConnected ? "Disconnect" : "Scan") {
                if ble.isConnected {
                    ble.disconnect()
                } else {
                    ble.startScan()
                    showPicker = true
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private var keypadRow: some View {
        HStack(alignment: .center, spacing: 10) {
            HHTButton(
                title: "ESC", icon: "escape", color: Color.red.opacity(0.85), isEnabled: unlocked,
                onPressDown: { ble.touchDownHHTKey(HyundaiHHTProtocol.keyESC) },
                onPressUp: { ble.touchUpHHTKey(HyundaiHHTProtocol.keyESC) }
            )
            HHTButton(
                title: "UP", icon: "chevron.up", color: Color(white: 0.25), isEnabled: unlocked,
                onPressDown: { ble.touchDownHHTKey(HyundaiHHTProtocol.keyUP) },
                onPressUp: { ble.touchUpHHTKey(HyundaiHHTProtocol.keyUP) }
            )
            HHTButton(
                title: "DN", icon: "chevron.down", color: Color(white: 0.25), isEnabled: unlocked,
                onPressDown: { ble.touchDownHHTKey(HyundaiHHTProtocol.keyDN) },
                onPressUp: { ble.touchUpHHTKey(HyundaiHHTProtocol.keyDN) }
            )
            HHTButton(
                title: "ENT", icon: "return", color: Color.green.opacity(0.8), isEnabled: unlocked,
                onPressDown: { ble.touchDownHHTKey(HyundaiHHTProtocol.keyENT) },
                onPressUp: { ble.touchUpHHTKey(HyundaiHHTProtocol.keyENT) }
            )
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 16)
    }

    private var pickerSheet: some View {
        NavigationView {
            List(ble.discoveredDevices) { item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(item.name).font(.headline)
                        Spacer()
                        SignalBarsView(rssi: item.rssi)
                    }
                    HStack {
                        Button("Connect WBVF") {
                            showPicker = false
                            ble.connect(to: item.peripheral, board: .wbvf)
                        }
                        Spacer()
                        Button("Connect GSP") {
                            showPicker = false
                            ble.connect(to: item.peripheral, board: .gsp)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.vertical, 4)
            }
            .navigationTitle("BLE Devices")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showPicker = false }
                }
            }
        }
    }
}
