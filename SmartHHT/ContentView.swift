import SwiftUI
import Combine
import CoreBluetooth
import AVFoundation
import ReplayKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var ble = HyundaiBLEManager()
    @StateObject private var recorder = ScreenRecorder()
    @AppStorage("appLanguage") private var languageRaw: String = "vi"
    @State private var showRecorderError = false
    @State private var recorderErrorText = ""
    @State private var showDeviceSheet = false
    @State private var pendingDevice: BLEDeviceItem? = nil
    @State private var isKeypadUnlocked = false
    @State private var showKeypadOnly = false
    @State private var sharedItem: SharedMediaItem?
    @State private var flashLCD = false
    @State private var selectedSignal: SelectedIOSignal?
    @State private var showErrorGuide = false
    // Mặc định ban đầu không tích chọn tab nào
    @State private var showGPIO = false
    @State private var showError = false
    // Tab CTC (tủ cửa): chọn thì GPIO tự ẩn, TROUBLE vẫn dùng được.
    // showCTC (hiện thẻ CTC) và ble.ctcFaultMode (tra lỗi CTC) là HAI biến riêng:
    //  - Bấm tab CTC  -> hiện thẻ CTC và bật luôn tra lỗi CTC (tủ cửa nên lỗi cũng là lỗi CTC).
    //  - Tích "Fault CTC" trong khung TROUBLE -> chỉ đổi chế độ tra lỗi, KHÔNG đụng tới tab CTC.
    @State private var showCTC = false
    private var showCTCBinding: Binding<Bool> {
        Binding(get: { showCTC }, set: { newValue in
            showCTC = newValue
            ble.ctcFaultMode = newValue
        })
    }
    @State private var ctcOperation: CTCOperation? = nil
    // Mô phỏng cửa: "auto" = chỉ hiện khi thang chạy auto, "always" = luôn hiện, "off" = ẩn
    @AppStorage("doorSimMode") private var doorSimMode: String = "auto"

    // Tự động bật thẻ giải thích tủ nhóm khi bắt được mã S001-S999 ở chế độ ETC
    private var showGroupPanel: Bool { ble.detectedGroupParam != nil }
    private var panelCount: Int {
        [showGPIO, showError, showGroupPanel, showCTC].filter { $0 }.count
    }
    private var textScale: CGFloat {
        (panelCount <= 1 && !showGPIO) ? 1.35 : 1.0
    }
    private var gpioLarge: Bool { false }
    private var lang: AppLanguage { AppLanguage(rawValue: languageRaw) ?? .vi }
    private func tr(_ vi: String, _ en: String) -> String { lang == .vi ? vi : en }

    private var shownCTCError: InverterErrorDetail? {
        guard let id = ble.detectedCTCErrorID else { return nil }
        return CTCErrorDatabase.detail(id: id, cabinet: ble.cabinetType)
    }
    private var hasShownError: Bool {
        if ble.ctcFaultMode { return shownCTCError != nil }
        return ble.inverterErrorMode ? ble.detectedInverterError != nil : ble.detectedError != nil
    }
    private var shownError: ElevatorErrorDetail? {
        guard !ble.inverterErrorMode, !ble.ctcFaultMode, let err = ble.detectedError else { return nil }
        return ElevatorErrorDatabase.shared.localized(err, language: lang)
    }

    var body: some View {
        VStack(spacing: 6) {
            topUnifiedBar
            LCDScreenView(lcd: ble.lcd, flash: flashLCD)
            panelToggleBar
            if showLiftSimArea {
                VStack(spacing: 6) {
                    elevatorInfoCard
                    if showError {
                        errorTroubleshootingCard
                    } else {
                        errorCardPlaceholder
                    }
                    GeometryReader { geo in
                        Color.clear
                        if let sim = displayedLiftSim {
                            let scale = max(0, min((geo.size.width * 0.9) / LiftSimulationView.designWidth,
                                                   geo.size.height / LiftSimulationView.designHeight))
                            LiftSimulationView(state: sim, scale: scale)
                                .frame(width: geo.size.width, height: geo.size.height)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.vertical, 1)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 6) {
                        if showGroupPanel {
                            groupParamCard
                        }
                        if showCTC {
                            ctcCard
                        }
                        if !showGroupPanel && !showCTC {
                            elevatorInfoCard
                        }
                        if showError {
                            errorTroubleshootingCard
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
            if showGPIO {
                if let sig = selectedSignal {
                    signalExplanationBanner(sig)
                }
            }
            if ble.txMonitorEnabled {
                txMonitorView
            }
            keypadView
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.12, green: 0.13, blue: 0.15).ignoresSafeArea())
        .sheet(isPresented: $showDeviceSheet) {
            devicePickerSheet
        }
        .fullScreenCover(isPresented: $showKeypadOnly) {
            KeypadOnlyView(ble: ble)
        }
        .sheet(item: $sharedItem) { media in
            ShareSheetView(item: media.item)
        }
        .alert(tr("Không quay được video", "Cannot record video"), isPresented: $showRecorderError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(recorderErrorText)
        }
        .onChange(of: ble.isConnected) { connected in
            if !connected {
                isKeypadUnlocked = false
                showGPIO = false
                showError = false
                ctcOperation = nil
                selectedSignal = nil
                showErrorGuide = false
                showCTC = false
                ble.resetAllSpecs()
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase != .active {
                ble.releaseAllKeys()
            }
        }
    }

    private var displayedLiftSim: LiftSimState? {
        switch doorSimMode {
        case "off": return nil
        case "always": return ble.liftSim ?? ble.liftSimPreview
        default: return ble.liftSim
        }
    }

    private var showLiftSimArea: Bool {
        guard !showGPIO && !showGroupPanel && !showCTC else { return false }
        if !showError { return true }
        return displayedLiftSim != nil && !errorExpanded
    }

    private func enforceCTCPanels(selected title: String) {
        if title == "CTC" {
            showGPIO = false
            selectedSignal = nil
        } else if title == "GPIO" {
            if showCTC {
                showCTC = false
                ble.ctcFaultMode = false
            }
        }
    }

    private var panelToggleBar: some View {
        HStack(spacing: 6) {
            panelToggleButton(title: "GPIO", isOn: $showGPIO)
            panelToggleButton(title: "TROUBLE", isOn: $showError)
            panelToggleButton(title: "CTC", isOn: showCTCBinding)
        }
        .padding(.horizontal, 12)
    }

    private func panelToggleButton(title: String, isOn: Binding<Bool>) -> some View {
        Button(action: {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            isOn.wrappedValue.toggle()
            if isOn.wrappedValue {
                enforceCTCPanels(selected: title)
            }
        }) {
            HStack(spacing: 3) {
                Image(systemName: isOn.wrappedValue ? "eye.fill" : "eye.slash")
                    .font(.system(size: 9, weight: .bold))
                Text(title)
                    .font(.system(size: 10.5, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(isOn.wrappedValue ? Color.cyan : Color.white.opacity(0.08))
            .foregroundColor(isOn.wrappedValue ? .black : .gray)
            .cornerRadius(6)
        }
    }

    private func updatingNotice(_ err: ElevatorErrorDetail) -> String {
        let code: String = String(format: "%03d", err.code)
        let cabinet: String = ble.cabinetType.rawValue
        let vi: String = "• Mã [" + code + "] (" + cabinet + "): Đang cập nhật."
        let en: String = "• Code [" + code + "] (" + cabinet + "): Updating."
        return tr(vi, en)
    }

    private var ctcCard: some View {
        let cabinet = ble.cabinetType
        return VStack(alignment: .leading, spacing: 6) {
            ctcHeaderRow(cabinet: cabinet)
            ctcButtonsRow
            ctcGuideBody(cabinet: cabinet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.45))
        .cornerRadius(12)
        .overlay(ctcCardBorder)
        .padding(.horizontal, 12)
    }

    private var ctcCardBorder: some View {
        let borderColor: Color = ctcOperation != nil ? Color.cyan.opacity(0.6) : Color.white.opacity(0.12)
        return RoundedRectangle(cornerRadius: 12).stroke(borderColor, lineWidth: 1)
    }

    private func ctcHeaderRow(cabinet: ElevatorCabinetType) -> some View {
        let board: String = cabinet == .gt ? "GT-DINV" : "CTW3S1"
        let title: String = "CTC – " + cabinet.rawValue + " (" + board + ")"
        let titleSize: CGFloat = 11.5 * textScale
        return HStack(spacing: 6) {
            Image(systemName: "rectangle.split.2x1")
                .font(.caption)
                .foregroundColor(.cyan)
            Text(title)
                .font(.system(size: titleSize, weight: .heavy, design: .monospaced))
                .foregroundColor(.yellow)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            cabinetSelectorControl
        }
    }
    private var ctcButtonsRow: some View {
        HStack(spacing: 6) {
            ctcOperationButton(title: "Open Operation", operation: .open)
            ctcOperationButton(title: "Close Operation", operation: .close)
        }
    }

    @ViewBuilder
    private func ctcGuideBody(cabinet: ElevatorCabinetType) -> some View {
        if let op = ctcOperation {
            let items: [CTCGuideItem] = CTCOperationGuide.items(cabinet: cabinet, operation: op)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    ctcGuideItemView(item)
                }
            }
        } else {
            let hint: String = tr("Chọn Open Operation hoặc Close Operation để xem cách chỉnh thông số cửa.",
                                  "Choose Open Operation or Close Operation to see the door parameter adjustments.")
            let hintSize: CGFloat = 10.5 * textScale
            Text(hint)
                .font(.system(size: hintSize))
                .foregroundColor(.gray)
        }
    }

    private func ctcGuideItemView(_ item: CTCGuideItem) -> some View {
        let paths: [String] = lang == .vi ? item.pathsVI : item.pathsEN
        let headline: String = "- " + tr(item.titleVI, item.titleEN)
        let headSize: CGFloat = 10.5 * textScale
        let pathSize: CGFloat = 10 * textScale
        return VStack(alignment: .leading, spacing: 2) {
            Text(headline)
                .font(.system(size: headSize, weight: .bold))
                .foregroundColor(.white.opacity(0.95))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(paths.enumerated()), id: \.offset) { _, path in
                Text(path)
                    .font(.system(size: pathSize, design: .monospaced))
                    .foregroundColor(.cyan)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 8)
            }
        }
    }

    private func ctcOperationButton(title: String, operation: CTCOperation) -> some View {
        let isOn = ctcOperation == operation
        return Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            ctcOperation = isOn ? nil : operation
        }) {
            Text(title)
                .font(.system(size: 11 * textScale, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .foregroundColor(isOn ? .black : .white.opacity(0.9))
                .background(isOn ? Color.cyan : Color.white.opacity(0.14))
                .cornerRadius(6)
        }
    }

    // Thẻ tự động hiện khi bắt được mã thông số tủ nhóm S001 - S999
    private var groupParamCard: some View {
        let match = ble.detectedGroupParam
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.caption)
                    .foregroundColor(.cyan)
                if let m = match {
                    Text([m.code, m.name].filter { !$0.isEmpty }.joined(separator: "  "))
                        .font(.system(size: 11.5 * textScale, weight: .heavy, design: .monospaced))
                        .foregroundColor(.yellow)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if let m = match {
                if let p = m.param {
                    groupParamText(title: tr("• Chức năng cài đặt:", "• Setting function:"), body: tr(p.vi, p.en), color: .cyan)
                    if !p.detailVi.isEmpty {
                        groupParamText(title: tr("• Cách cài:", "• How to set:"), body: tr(p.detailVi, p.detailEn), color: .green)
                    }
                } else {
                    Text(tr("• Tên mục này chưa có trong tài liệu.", "• This item name is not in the manual."))
                        .font(.system(size: 11 * textScale))
                        .foregroundColor(.orange)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.45))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.cyan.opacity(0.6), lineWidth: 1)
        )
        .padding(.horizontal, 12)
    }

    private func groupParamText(title: String, body: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 10.5 * textScale, weight: .bold))
                .foregroundColor(color)
            Text(body)
                .font(.system(size: 11 * textScale))
                .foregroundColor(.white.opacity(0.95))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var errorExpanded: Bool {
        showErrorGuide || (panelCount == 1 && displayedLiftSim == nil)
    }

    private var errorTroubleshootingCard: some View {
        let borderColor: Color = hasShownError ? Color.red.opacity(0.55) : Color.white.opacity(0.12)
        return VStack(alignment: .leading, spacing: 6) {
            errorHeaderRow
            if errorExpanded {
                errorSearchField
                errorGuideBody
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.45))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(borderColor, lineWidth: 1)
        )
        .padding(.horizontal, 12)
    }

    private var errorCardPlaceholder: some View {
        VStack(alignment: .leading, spacing: 6) {
            errorHeaderRow
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .hidden()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var errorHeaderRow: some View {
        HStack(spacing: 6) {
            errorStatusIcon
            errorTitle
            Spacer()
            if canToggleErrorGuide {
                errorGuideButton
            }
        }
    }

    private var canToggleErrorGuide: Bool {
        if panelCount > 1 { return true }
        return displayedLiftSim != nil
    }

    private var errorStatusIcon: some View {
        let hasError: Bool = hasShownError
        let iconName: String = hasError ? "exclamationmark.triangle.fill" : "checkmark.shield.fill"
        let iconColor: Color = hasError ? Color.red : Color.green
        return Image(systemName: iconName)
            .font(.caption)
            .foregroundColor(iconColor)
    }

    @ViewBuilder
    private var errorTitle: some View {
        if ble.ctcFaultMode {
            if let ctc = shownCTCError {
                Text("CTC " + ble.cabinetType.rawValue + ": " + ctc.name)
                    .font(.system(size: 11.5 * textScale, weight: .heavy, design: .monospaced))
                    .foregroundColor(.yellow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Text(tr("Chưa phát hiện lỗi CTC", "No CTC error detected"))
                    .font(.system(size: 11 * textScale, weight: .medium, design: .monospaced))
                    .foregroundColor(.gray)
            }
        } else if ble.inverterErrorMode {
            if let inv = ble.detectedInverterError {
                Text("INV " + ble.cabinetType.rawValue + ": " + inv.name)
                    .font(.system(size: 11.5 * textScale, weight: .heavy, design: .monospaced))
                    .foregroundColor(.yellow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Text(tr("Chưa phát hiện lỗi Inverter (\(ble.cabinetType.rawValue))", "No inverter error detected (\(ble.cabinetType.rawValue))"))
                    .font(.system(size: 11 * textScale, weight: .medium, design: .monospaced))
                    .foregroundColor(.gray)
            }
        } else if let err = shownError {
            Text(errorTitleText(err))
                .font(.system(size: 11.5 * textScale, weight: .heavy, design: .monospaced))
                .foregroundColor(.yellow)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        } else {
            Text(tr("Hệ thống chưa phát hiện lỗi", "No error detected"))
                .font(.system(size: 11 * textScale, weight: .medium, design: .monospaced))
                .foregroundColor(.gray)
        }
    }

    private var maxErrorCode: Int {
        ElevatorErrorDatabase.shared.errors(for: ble.cabinetType).map { $0.code }.max() ?? 159
    }

    private func errorTitleText(_ err: ElevatorErrorDetail) -> String {
        let codeText: String = String(format: "%03d", err.code)
        return err.errorName + " [" + codeText + "]"
    }

    private var errorGuideButton: some View {
        let title: String = showErrorGuide ? tr("Ẩn sửa lỗi", "Hide fix") : tr("Hiện sửa lỗi", "Show fix")
        let iconName: String = showErrorGuide ? "chevron.up" : "chevron.down"
        let fillColor: Color = showErrorGuide ? Color.orange.opacity(0.85) : Color.blue.opacity(0.85)
        return Button(action: toggleErrorGuide) {
            HStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 10.5 * textScale, weight: .bold))
                Image(systemName: iconName)
                    .font(.system(size: 9.5 * textScale, weight: .bold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(fillColor)
            .cornerRadius(6)
        }
    }

    private func toggleErrorGuide() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        withAnimation(.easeInOut(duration: 0.18)) {
            showErrorGuide.toggle()
        }
    }

    private var errorSearchField: some View {
        let placeholder: String = ble.ctcFaultMode
            ? tr("Nhập tên lỗi CTC (OC FAULT...)", "Enter CTC error (OC FAULT...)")
            : (ble.inverterErrorMode
                ? tr("Nhập tên lỗi Inverter \(ble.cabinetType.rawValue)...", "Enter \(ble.cabinetType.rawValue) inverter error...")
                : tr("Nhập mã (1-" + String(maxErrorCode) + ") hoặc ER_...", "Enter code (1-" + String(maxErrorCode) + ") or ER_..."))
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption2)
                    .foregroundColor(.gray)
                TextField(placeholder, text: $ble.manualErrorSearch)
                    .font(.system(size: 11 * textScale, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .disableAutocorrection(true)
                    .onChange(of: ble.manualErrorSearch) { val in
                        ble.searchErrorManual(val)
                    }
                if !ble.manualErrorSearch.isEmpty {
                    errorSearchClearButton
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // Hai hàng cố định (không cuộn ngang) để các ô tích luôn thấy đủ, kể cả khi chưa kết nối BLE
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    historyModeToggle
                    inverterModeToggle
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    ctcFaultModeButton
                    Spacer(minLength: 0)
                    cabinetSelectorControl
                }
            }
        }
    }

    // Cỡ chữ của các ô tích: không phóng to theo textScale để khỏi tràn ngang
    private var chipScale: CGFloat { min(textScale, 1.1) }

    private func modeToggleChip(
        title: String,
        isOn: Binding<Bool>,
        activeColor: Color = .yellow,
        onChanged: (() -> Void)? = nil
    ) -> some View {
        let active = isOn.wrappedValue
        return Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            isOn.wrappedValue.toggle()
            onChanged?()
        }) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 10.5 * chipScale, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                ZStack(alignment: active ? .trailing : .leading) {
                    Capsule()
                        .fill(active ? Color.black.opacity(0.25) : Color.white.opacity(0.22))
                        .frame(width: 28, height: 16)
                    Circle()
                        .fill(active ? Color.black : Color.white)
                        .frame(width: 12, height: 12)
                        .padding(.horizontal, 2)
                }
            }
            .foregroundColor(active ? .black : .white.opacity(0.92))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(active ? activeColor : Color.white.opacity(0.14))
            .cornerRadius(6)
        }
    }

    private var historyModeToggle: some View {
        modeToggleChip(
            title: "Fault History",
            isOn: Binding(get: { ble.historyLine3Only }, set: { ble.historyLine3Only = $0 })
        )
    }

    private var inverterModeToggle: some View {
        let label = ble.inverterErrorMode ? "Inverter Error (\(ble.cabinetType.rawValue))" : "Inverter Error"
        return modeToggleChip(
            title: label,
            isOn: Binding(get: { ble.inverterErrorMode }, set: { ble.inverterErrorMode = $0 })
        )
    }

    private var ctcFaultModeButton: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            // Chỉ đổi chế độ tra lỗi CTC. Không chọn tab CTC, không ẩn GPIO.
            ble.ctcFaultMode.toggle()
        }) {
            HStack(spacing: 4) {
                Image(systemName: ble.ctcFaultMode ? "checkmark.square.fill" : "square")
                    .font(.system(size: 10 * chipScale, weight: .bold))
                Text("Fault CTC")
                    .font(.system(size: 10.5 * chipScale, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundColor(ble.ctcFaultMode ? .black : .white.opacity(0.9))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(ble.ctcFaultMode ? Color.yellow : Color.white.opacity(0.14))
            .cornerRadius(6)
        }
    }

    private var errorSearchClearButton: some View {
        Button(action: {
            // onChange của ô nhập sẽ gọi searchErrorManual("") và tự quét lại LCD
            ble.manualErrorSearch = ""
        }) {
            Image(systemName: "xmark.circle.fill")
                .font(.caption2)
                .foregroundColor(.gray)
        }
    }

    @ViewBuilder
    private var errorGuideBody: some View {
        if ble.ctcFaultMode {
            if let ctc = shownCTCError {
                inverterErrorContentView(ctc)
            } else {
                errorHintText("Bạn có thể nhập tên lỗi vào ô trên để tra cứu.", "You can also type the error name above.")
            }
        } else if ble.inverterErrorMode {
            if let inv = ble.detectedInverterError {
                inverterErrorContentView(inv)
            } else {
                errorHintText("Bạn có thể nhập tên lỗi vào ô trên để tra cứu (ví dụ: 1.CMD OFF ERR).", "You can also type the error name above (e.g. 1.CMD OFF ERR).")
            }
        } else if let err = shownError {
            errorDetailContentView(err)
        } else {
            errorHintText("Bạn có thể nhập mã số (1–" + String(maxErrorCode) + ") hoặc tên ER_... vào ô trên để tra cứu nhanh.", "Enter a code number (1–" + String(maxErrorCode) + ") or an ER_... name above to look it up quickly.")
        }
    }

    // Gợi ý khi chưa có lỗi. Nếu người dùng đã gõ mà không khớp thì báo "không tìm thấy"
    // thay vì để màn hình trông như chưa tra cứu.
    @ViewBuilder
    private func errorHintText(_ vi: String, _ en: String) -> some View {
        let query = ble.manualErrorSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            Text(tr(vi, en))
                .font(.system(size: 10.5 * textScale))
                .foregroundColor(.gray)
        } else {
            Text(tr("Không tìm thấy lỗi nào khớp với \"" + query + "\".", "No error matches \"" + query + "\"."))
                .font(.system(size: 10.5 * textScale, weight: .semibold))
                .foregroundColor(.orange)
        }
    }

    @ViewBuilder
    private func errorDetailContentView(_ err: ElevatorErrorDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if err.isUpdating {
                Text(updatingNotice(err))
                    .font(.system(size: 11 * textScale))
                    .foregroundColor(.orange)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("• Điều kiện phát hiện:", "• Detection condition:"))
                        .font(.system(size: 10.5 * textScale, weight: .bold))
                        .foregroundColor(.cyan)
                    Text(err.condition)
                        .font(.system(size: 10.5 * textScale))
                        .foregroundColor(.white.opacity(0.92))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("• Phản ứng hệ thống:", "• System reaction:"))
                        .font(.system(size: 10.5 * textScale, weight: .bold))
                        .foregroundColor(.orange)
                    Text(err.action)
                        .font(.system(size: 10.5 * textScale))
                        .foregroundColor(.white.opacity(0.92))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("• Điểm kiểm tra & Sửa lỗi:", "• Check points & fix:"))
                        .font(.system(size: 10.5 * textScale, weight: .bold))
                        .foregroundColor(.green)
                    Text(err.checkPoints)
                        .font(.system(size: 10.5 * textScale))
                        .foregroundColor(.white.opacity(0.92))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inverterErrorContentView(_ inv: InverterErrorDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !inv.description(lang).isEmpty {
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("• Mô tả lỗi:", "• Description:"))
                        .font(.system(size: 10.5 * textScale, weight: .bold))
                        .foregroundColor(.cyan)
                    Text(inv.description(lang))
                        .font(.system(size: 10.5 * textScale))
                        .foregroundColor(.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("• Điểm kiểm tra & Sửa lỗi:", "• Check points & fix:"))
                    .font(.system(size: 10.5 * textScale, weight: .bold))
                    .foregroundColor(.green)
                Text(inv.checkPoints(lang))
                    .font(.system(size: 10.5 * textScale))
                    .foregroundColor(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func signalExplanationBanner(_ sig: SelectedIOSignal) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(sig.name)
                    .font(.system(size: 13 * textScale, weight: .heavy, design: .monospaced))
                    .foregroundColor(.yellow)
                Text(HyundaiHHTProtocol.description(for: sig.name, cabinetType: ble.cabinetType, language: lang))
                    .font(.system(size: 12 * textScale, weight: .medium))
                    .foregroundColor(.white.opacity(0.95))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button(action: {
                selectedSignal = nil
            }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(red: 0.18, green: 0.20, blue: 0.24))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.yellow.opacity(0.65), lineWidth: 1.2)
        )
        .padding(.horizontal, 12)
    }

    private var topUnifiedBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Circle()
                    .fill(ble.isConnected ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(ble.statusText)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if ble.isConnected && ble.currentRSSI != 0 {
                    SignalBarsView(rssi: ble.currentRSSI)
                    Text("\(ble.currentRSSI) dBm")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(rssiColor(ble.currentRSSI))
                        .fixedSize()
                    if ble.currentRSSI <= -85 {
                        Text(tr("SÓNG YẾU", "WEAK"))
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.red)
                            .cornerRadius(4)
                            .fixedSize()
                    }
                }
            }
            Spacer()
            if recorder.isRecording {
                recordingPill
            }
            Image(systemName: isKeypadUnlocked ? "lock.open.fill" : "lock.fill")
                .font(.caption)
                .foregroundColor(isKeypadUnlocked ? .green : .orange)
            settingsMenu
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }

    // Màu theo cường độ sóng: xanh = tốt, cam = yếu dần, đỏ = sắp mất kết nối
    private func rssiColor(_ rssi: Int) -> Color {
        if rssi > -70 { return .green }
        if rssi > -85 { return .orange }
        return .red
    }

    private var recordingPill: some View {
        Button(action: toggleRecording) {
            HStack(spacing: 4) {
                Image(systemName: "stop.fill")
                    .font(.caption2.bold())
                Text(formatDuration(recorder.seconds))
                    .font(.caption2.bold().monospacedDigit())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.red)
            .foregroundColor(.white)
            .cornerRadius(8)
        }
    }

    // Menu bánh răng tách thành view riêng: chỉ vẽ lại khi chính các tùy chọn đổi,
    // không bị đóng mỗi lần mô phỏng cửa / tín hiệu BLE cập nhật.
    private var settingsMenu: some View {
        SettingsMenuView(
            isConnected: ble.isConnected,
            isRecording: recorder.isRecording,
            isKeypadUnlocked: isKeypadUnlocked,
            txMonitorEnabled: ble.txMonitorEnabled,
            keypadOnlyMode: showKeypadOnly,
            doorSimMode: doorSimMode,
            languageRaw: languageRaw,
            onScan: toggleScan,
            onCapture: captureScreen,
            onRecord: toggleRecording,
            onKeypadLock: toggleKeypadLock,
            onKeypadOnly: {
                ble.releaseAllKeys()
                showKeypadOnly = true
            },
            onTxMonitor: { ble.setTxMonitor($0) },
            onDoorSimMode: { doorSimMode = $0 },
            onLanguage: { languageRaw = $0 }
        )
        .equatable()
    }

    private var elevatorInfoCard: some View {
        VStack(spacing: 0) {
            infoCardHeader
            infoCardSubHeader
            if showGPIO {
                Divider().background(Color.white.opacity(0.12))
                ioMatrixSection
            }
        }
        .background(Color.black.opacity(0.45))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .padding(.horizontal, 12)
    }

    private var infoCardHeader: some View {
        HStack(spacing: 6) {
            Text(tr("DỰ ÁN:", "PROJECT:"))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(.gray)
            Text(ble.projectNo)
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundColor(ble.projectNo == "--" ? Color.gray.opacity(0.5) : Color.green)
                .lineLimit(1)
            Spacer(minLength: 4)
            if showGPIO {
                cabinetSelectorControl
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var cabinetSelectorControl: some View {
        HStack(spacing: 2) {
            cabinetTabButton(type: .wb)
            cabinetTabButton(type: .gt)
        }
        .padding(2)
        .background(Color.white.opacity(0.08))
        .cornerRadius(6)
    }

    private func cabinetTabButton(type: ElevatorCabinetType) -> some View {
        let isSelected = (ble.cabinetType == type)
        return Button(action: {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            ble.cabinetType = type
            selectedSignal = nil
        }) {
            Text(type.rawValue)
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundColor(isSelected ? .black : .gray)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(isSelected ? Color.cyan : Color.clear)
                .cornerRadius(4)
        }
    }

    private var infoCardSubHeader: some View {
        HStack {
            HStack(spacing: 4) {
                Text(tr("Số tầng:", "Max Floor:"))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(.gray)
                Text(ble.maxFloor)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(ble.maxFloor == "--" ? Color.gray.opacity(0.5) : Color.white)
            }
            Spacer()
            HStack(spacing: 4) {
                Text(tr("Tốc độ:", "E/L Speed:"))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(.gray)
                Text(ble.elSpeed)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(ble.elSpeed == "--" ? Color.gray.opacity(0.5) : Color.white)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
    }

    private var ioMatrixSection: some View {
        VStack(spacing: 2.5) {
            ioRowView(index: 1)
            Divider().background(Color.white.opacity(0.06)).padding(.horizontal, 8)
            ioRowView(index: 2)
            Divider().background(Color.white.opacity(0.06)).padding(.horizontal, 8)
            ioRowView(index: 3)
            Divider().background(Color.white.opacity(0.06)).padding(.horizontal, 8)
            ioRowView(index: 4)
            Divider().background(Color.white.opacity(0.06)).padding(.horizontal, 8)
            ioRowView(index: 5)
            Divider().background(Color.white.opacity(0.06)).padding(.horizontal, 8)
            ioRowView(index: 6)
            Divider().background(Color.white.opacity(0.06)).padding(.horizontal, 8)
            ioRowView(index: 7)
            if ble.cabinetType == .gt {
                Divider().background(Color.white.opacity(0.06)).padding(.horizontal, 8)
                ioRowView(index: 8)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func ioRowView(index: Int) -> some View {
        let key = "INPUT_" + String(index)
        IORowView(
            rowKey: key,
            names: HyundaiHHTProtocol.signalNames(for: ble.cabinetType)[key] ?? [],
            bits: ble.inputBits[key],
            selectedBit: (selectedSignal?.rowKey == key) ? selectedSignal?.bitIndex : nil,
            large: gpioLarge,
            onTap: { bitIndex, name in
                handleSignalTap(rowKey: key, bitIndex: bitIndex, name: name)
            }
        )
        .equatable()
    }

    private func handleSignalTap(rowKey: String, bitIndex: Int, name: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let tapped = SelectedIOSignal(rowKey: rowKey, bitIndex: bitIndex, name: name)
        if selectedSignal == tapped {
            selectedSignal = nil
        } else {
            selectedSignal = tapped
        }
    }

    private func toggleKeypadLock() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isKeypadUnlocked.toggle()
        if !isKeypadUnlocked {
            ble.releaseAllKeys()
        }
    }

    private func toggleScan() {
        if ble.isConnected {
            ble.disconnect()
        } else {
            pendingDevice = nil
            ble.startScan()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                showDeviceSheet = true
            }
        }
    }

    private func toggleRecording() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if recorder.isRecording {
            recorder.stop { url in
                if let videoURL = url {
                    self.sharedItem = SharedMediaItem(item: videoURL)
                } else {
                    self.recorderErrorText = tr("Không lưu được video.", "Could not save the video.")
                    self.showRecorderError = true
                }
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                recorder.start { message in
                    self.recorderErrorText = message
                    self.showRecorderError = true
                }
            }
        }
    }

    private func formatDuration(_ totalSeconds: Int) -> String {
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        let mStr = mins < 10 ? ("0" + String(mins)) : String(mins)
        let sStr = secs < 10 ? ("0" + String(secs)) : String(secs)
        return mStr + ":" + sStr
    }

    private static func activeWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }

    private func captureScreen() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard let window = ContentView.activeWindow() else { return }
            let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
            let image = renderer.image { _ in
                _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.easeInOut(duration: 0.12)) {
                flashLCD = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation(.easeOut(duration: 0.2)) {
                    flashLCD = false
                }
            }
            sharedItem = SharedMediaItem(item: image)
        }
    }

    private var txMonitorView: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(ble.txMonitorLines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(line.hasPrefix("⏸") ? .orange : (line.contains(" RX") || line.hasPrefix("RX") ? .cyan : .yellow))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.6))
        .cornerRadius(6)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
        .onTapGesture { ble.setTxMonitorPaused(!ble.txMonitorPaused) }
    }

    private var keypadView: some View {
        HStack(alignment: .center, spacing: 10) {
            HHTButton(
                title: "ESC",
                icon: "escape",
                color: Color.red.opacity(0.85),
                isEnabled: isKeypadUnlocked,
                onPressDown: { ble.touchDownHHTKey(HyundaiHHTProtocol.keyESC) },
                onPressUp: { ble.touchUpHHTKey(HyundaiHHTProtocol.keyESC) }
            )
            HHTButton(
                title: "UP",
                icon: "chevron.up",
                color: Color(white: 0.25),
                isEnabled: isKeypadUnlocked,
                onPressDown: { ble.touchDownHHTKey(HyundaiHHTProtocol.keyUP) },
                onPressUp: { ble.touchUpHHTKey(HyundaiHHTProtocol.keyUP) }
            )
            HHTButton(
                title: "DN",
                icon: "chevron.down",
                color: Color(white: 0.25),
                isEnabled: isKeypadUnlocked,
                onPressDown: { ble.touchDownHHTKey(HyundaiHHTProtocol.keyDN) },
                onPressUp: { ble.touchUpHHTKey(HyundaiHHTProtocol.keyDN) }
            )
            HHTButton(
                title: "ENT",
                icon: "return",
                color: Color.green.opacity(0.8),
                isEnabled: isKeypadUnlocked,
                onPressDown: { ble.touchDownHHTKey(HyundaiHHTProtocol.keyENT) },
                onPressUp: { ble.touchUpHHTKey(HyundaiHHTProtocol.keyENT) }
            )
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    // Hiển thị nút chọn Board ngay bên dưới thiết bị để tránh lỗi kẹt giao diện SwiftUI
    private var devicePickerSheet: some View {
        NavigationView {
            List(ble.discoveredDevices) { item in
                VStack(alignment: .leading, spacing: 10) {
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if pendingDevice?.id == item.id {
                                pendingDevice = nil
                            } else {
                                pendingDevice = item
                            }
                        }
                    }) {
                        HStack {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .foregroundColor(.blue)
                            VStack(alignment: .leading) {
                                Text(item.name)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.primary)
                                Text(item.id.uuidString)
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                            }
                            Spacer()
                            SignalBarsView(rssi: item.rssi)
                        }
                    }
                    .buttonStyle(.plain)

                    if pendingDevice?.id == item.id {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(tr("Chọn loại Board đang cắm:", "Select Connected Board:"))
                                .font(.caption.bold())
                                .foregroundColor(.secondary)

                            ForEach(SelectedBoardType.allCases) { board in
                                Button(action: {
                                    let targetPeripheral = item.peripheral
                                    applyBoardSelection(board)
                                    pendingDevice = nil
                                    showDeviceSheet = false
                                    ble.connect(to: targetPeripheral, board: board)
                                }) {
                                    Text(board.rawValue)
                                        .font(.system(size: 13, weight: .bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(Color.blue.opacity(0.15))
                                        .foregroundColor(.blue)
                                        .cornerRadius(8)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.vertical, 4)
            }
            .navigationTitle(tr("Chọn bo BLE", "Select BLE Board"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(tr("Quét lại", "Rescan")) {
                        pendingDevice = nil
                        ble.startScan()
                    }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(tr("Đóng", "Close")) {
                        pendingDevice = nil
                        showDeviceSheet = false
                    }
                }
            }
            .onAppear {
                if ble.discoveredDevices.count == 1 {
                    pendingDevice = ble.discoveredDevices.first
                }
            }
        }
    }

    private func applyBoardSelection(_ board: SelectedBoardType) {
        showGPIO = false
        showError = false
        showCTC = false
        ble.ctcFaultMode = false
        ctcOperation = nil
        selectedSignal = nil
    }
}

struct SettingsMenuView: View, Equatable {
    let isConnected: Bool
    let isRecording: Bool
    let isKeypadUnlocked: Bool
    let txMonitorEnabled: Bool
    let keypadOnlyMode: Bool
    let doorSimMode: String
    let languageRaw: String
    let onScan: () -> Void
    let onCapture: () -> Void
    let onRecord: () -> Void
    let onKeypadLock: () -> Void
    let onKeypadOnly: () -> Void
    let onTxMonitor: (Bool) -> Void
    let onDoorSimMode: (String) -> Void
    let onLanguage: (String) -> Void

    static func == (a: SettingsMenuView, b: SettingsMenuView) -> Bool {
        a.isConnected == b.isConnected &&
        a.isRecording == b.isRecording &&
        a.isKeypadUnlocked == b.isKeypadUnlocked &&
        a.txMonitorEnabled == b.txMonitorEnabled &&
        a.keypadOnlyMode == b.keypadOnlyMode &&
        a.doorSimMode == b.doorSimMode &&
        a.languageRaw == b.languageRaw
    }

    private func tr(_ vi: String, _ en: String) -> String { languageRaw == "en" ? en : vi }

    var body: some View {
        Menu {
            Button(action: onScan) {
                Label(isConnected ? tr("Ngắt kết nối", "Disconnect") : tr("Quét BLE", "Scan BLE"),
                      systemImage: isConnected ? "wifi.slash" : "antenna.radiowaves.left.and.right")
            }
            Button(action: onCapture) {
                Label(tr("Chụp ảnh màn hình", "Screenshot"), systemImage: "camera.fill")
            }
            Button(action: onRecord) {
                Label(isRecording ? tr("Dừng quay video", "Stop recording") : tr("Quay video màn hình", "Record screen"),
                      systemImage: isRecording ? "stop.circle.fill" : "record.circle")
            }
            Button(action: onKeypadLock) {
                Label(isKeypadUnlocked ? tr("Khóa phím", "Lock keypad") : tr("Mở khóa phím", "Unlock keypad"),
                      systemImage: isKeypadUnlocked ? "lock.fill" : "lock.open.fill")
            }
            Button(action: onKeypadOnly) {
                Label(tr("Chế độ Keypad Only", "Keypad Only mode"),
                      systemImage: "keyboard")
            }
            Toggle(isOn: Binding(get: { txMonitorEnabled }, set: { onTxMonitor($0) })) {
                Label(tr("Theo dõi byte gửi/nhận", "Byte monitor (TX/RX)"), systemImage: "list.bullet.rectangle")
            }
            Picker(selection: Binding(get: { doorSimMode }, set: { onDoorSimMode($0) })) {
                Label(tr("Tự động (khi chạy auto)", "Automatic (auto run)"), systemImage: "wand.and.stars").tag("auto")
                Label(tr("Luôn hiện", "Always show"), systemImage: "eye.fill").tag("always")
                Label(tr("Ẩn", "Hide"), systemImage: "eye.slash.fill").tag("off")
            } label: {
                Label(tr("Mô phỏng cửa", "Door simulator"), systemImage: "rectangle.split.2x1")
            }
            .pickerStyle(.menu)
            Picker(selection: Binding(get: { languageRaw }, set: { onLanguage($0) })) {
                Text("Tiếng Việt").tag("vi")
                Text("English").tag("en")
            } label: {
                Label(tr("Ngôn ngữ", "Language"), systemImage: "globe")
            }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 38, height: 32)
                .background(Color.white.opacity(0.14))
                .cornerRadius(8)
        }
    }
}
