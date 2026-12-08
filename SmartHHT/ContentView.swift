import SwiftUI
import Combine
import CoreBluetooth
import AVFoundation
import ReplayKit

struct ContentView: View {
@StateObject private var ble = HyundaiBLEManager()
@StateObject private var recorder = ScreenRecorder()
@AppStorage("appLanguage") private var languageRaw: String = "vi"
@State private var showRecorderError = false
@State private var recorderErrorText = ""
@State private var showDeviceSheet = false
@State private var isKeypadUnlocked = false
@State private var sharedItem: SharedMediaItem?
@State private var flashLCD = false
@State private var selectedSignal: SelectedIOSignal?
@State private var showErrorGuide = false
// Tab ẩn/hiện, app nhớ lựa chọn cho lần mở sau
@AppStorage("showGPIOPanel") private var showGPIO = true
@AppStorage("showErrorPanel") private var showError = true
// Tab HRGC (tủ nhóm): bảng giải thích S001-S999 + kiểu nhập phím riêng cho tủ nhóm
@AppStorage("showGroupParamPanel") private var showGroupParam = false
// Tab IGC5: giống HRGC (cùng bảng giải thích) nhưng nhập phím theo kiểu GPIO / TROUBLE
@AppStorage("showIGC5Panel") private var showIGC5 = false
// Tab CTC (tủ cửa): chọn thì GPIO / HRGC tự ẩn, TROUBLE vẫn dùng được
@AppStorage("showCTCPanel") private var showCTC = false
@State private var ctcOperation: CTCOperation? = nil
// Mô phỏng cửa: "auto" = chỉ hiện khi thang chạy auto, "always" = luôn hiện, "off" = ẩn
@AppStorage("doorSimMode") private var doorSimMode: String = "auto"
// HRGC hoặc IGC5 đang được chọn: cùng hiện bảng giải thích thông số tủ nhóm
private var showGroupPanel: Bool { showGroupParam || showIGC5 }
private var panelCount: Int {
[showGPIO, showError, showGroupParam, showIGC5, showCTC].filter { $0 }.count
}
// Chỉ hiện 1 mục thì chữ to hơn; riêng GPIO luôn giữ cỡ như khi hiện cùng TROUBLE
private var textScale: CGFloat {
(panelCount <= 1 && !showGPIO) ? 1.35 : 1.0
}
// GPIO luôn giữ dạng bảng thường, không phóng to khi hiện một mình
private var gpioLarge: Bool { false }
    private var lang: AppLanguage { AppLanguage(rawValue: languageRaw) ?? .vi }
    private func tr(_ vi: String, _ en: String) -> String { lang == .vi ? vi : en }
    // Mã lỗi đang hiển thị theo ngôn ngữ đã chọn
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
                // Vùng đen dành cho mô phỏng cửa thang
                VStack(spacing: 6) {
                    elevatorInfoCard
                    if showError {
                        errorTroubleshootingCard
                    } else {
                        // Tắt TROUBLE: giữ chỗ trống đúng bằng thanh TROUBLE thu gọn
                        // để mô phỏng cửa giữ nguyên kích thước và vị trí như khi bật TROUBLE
                        errorCardPlaceholder
                    }
                    GeometryReader { geo in
                        Color.clear
                        if let sim = displayedLiftSim {
                            // Mô phỏng cửa tỉ lệ 18 rộng x 30 cao (khung 300 x 500), rộng tối đa 18/20 bề ngang LCD.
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
            // Nội dung dài thì cuộn, chữ không bị ép nhỏ
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 6) {
                    // Đặt trên cùng để thấy ngay, không phải cuộn qua bảng GPIO
                    if showGroupPanel {
                        groupParamCard
                    }
                    if showCTC {
                        ctcCard
                    }
                    // HRGC / IGC5 / CTC không có dự án, số tầng, tốc độ nên ẩn thẻ thông tin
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
            // Bấm vào tín hiệu GPIO thì giải thích tự hiện
            if showGPIO {
                if let sig = selectedSignal {
                    signalExplanationBanner(sig)
                }
            }
            keypadView
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.12, green: 0.13, blue: 0.15).ignoresSafeArea())
        .sheet(isPresented: $showDeviceSheet) {
            devicePickerSheet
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
                ble.clearGroupParam()
                ble.clearLiftSim()
            }
        }
        .onAppear {
            // Không để HRGC và IGC5 cùng bật (nếu lần trước lưu cả hai thì giữ HRGC)
            if showGroupParam && showIGC5 { showIGC5 = false }
            if showGroupPanel {
                enforceExclusivePanels(groupSelected: true)
            }
            applyGroupMode()
        }
        .onChange(of: showGroupParam) { _ in applyGroupMode() }
        .onChange(of: showIGC5) { _ in applyGroupMode() }
    }
    // Bật dò thông số tủ nhóm khi HRGC hoặc IGC5 được chọn.
    // Kiểu nhập phím riêng của tủ nhóm (hrgcKeys) chỉ dùng khi chọn tab HRGC;
    // IGC5, GPIO, TROUBLE, CTC dùng kiểu nhập phím thường.
    private var groupTabName: String { showIGC5 ? "IGC5" : "HRGC" }

    private func applyGroupMode() {
        ble.setGroupScan(enabled: showGroupPanel, hrgcKeys: showGroupParam)
    }

    // Chỉ hiện mô phỏng khi cả GPIO, TROUBLE và HRGC đều không được chọn.
    private var displayedLiftSim: LiftSimState? {
        switch doorSimMode {
        case "off": return nil
        case "always": return ble.liftSim ?? ble.liftSimPreview
        default: return ble.liftSim
        }
    }

    // Hiện mô phỏng khi GPIO / HRGC / CTC đều tắt. TROUBLE bật vẫn hiện được,
    // miễn là phần sửa lỗi đang ẩn (nhiều lỗi vẫn cho chạy auto, ví dụ 135).
    private var showLiftSimArea: Bool {
        guard !showGPIO && !showGroupPanel && !showCTC else { return false }
        if !showError { return true }
        return displayedLiftSim != nil && !errorExpanded
    }

    // HRGC-IGC5 không hiện chung với GPIO / TROUBLE
    private func enforceExclusivePanels(groupSelected: Bool) {
        if groupSelected {
            showGPIO = false
            showError = false
            showCTC = false
            selectedSignal = nil
        } else {
            showGroupParam = false
            showIGC5 = false
        }
    }

    // CTC: ẩn GPIO, HRGC và IGC5, giữ TROUBLE. Chọn GPIO / HRGC / IGC5 thì tắt CTC.
    private func enforceCTCPanels(selected title: String) {
        if title == "CTC" {
            showGPIO = false
            showGroupParam = false
            showIGC5 = false
            selectedSignal = nil
        } else if title == "GPIO" || title == "HRGC" || title == "IGC5" {
            showCTC = false
        }
    }

    private var panelToggleBar: some View {
        HStack(spacing: 6) {
            panelToggleButton(title: "GPIO", isOn: $showGPIO)
            panelToggleButton(title: "TROUBLE", isOn: $showError)
            panelToggleButton(title: "HRGC", isOn: $showGroupParam)
            panelToggleButton(title: "IGC5", isOn: $showIGC5)
            panelToggleButton(title: "CTC", isOn: $showCTC)
        }
        .padding(.horizontal, 12)
    }
    
    private func panelToggleButton(title: String, isOn: Binding<Bool>) -> some View {
        Button(action: {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            isOn.wrappedValue.toggle()
            if isOn.wrappedValue {
                if title == "CTC" {
                    enforceCTCPanels(selected: title)
                } else {
                    enforceCTCPanels(selected: title)
                    // HRGC và IGC5 không bật cùng lúc
                    if title == "HRGC" { showIGC5 = false }
                    if title == "IGC5" { showGroupParam = false }
                    enforceExclusivePanels(groupSelected: title == "HRGC" || title == "IGC5")
                }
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
    
    // Câu thông báo mã lỗi chưa có trong bảng (tách ra để trình biên dịch không phải suy luận chuỗi dài)
    private func updatingNotice(_ err: ElevatorErrorDetail) -> String {
        let code: String = String(format: "%03d", err.code)
        let cabinet: String = ble.cabinetType.rawValue
        let vi: String = "• Mã [\(code)] (\(cabinet)): Đang cập nhật."
        let en: String = "• Code [\(code)] (\(cabinet)): Updating."
        return tr(vi, en)
    }

    // Bảng giải thích thông số cài đặt tủ nhóm HRGC-IGC5
    // Tab CTC: chú thích chỉnh thông số mở / đóng cửa theo tủ WB / GT đang chọn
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
        let title: String = "CTC – \(cabinet.rawValue) (\(board))"
        let titleSize: CGFloat = 11.5 * textScale
        return HStack(spacing: 6) {
            Image(systemName: "rectangle.split.2x1")
                .font(.caption)
                .foregroundColor(.cyan)
            Text(title)
                .font(.system(size: titleSize, weight: .heavy, design: .monospaced))
                .foregroundColor(.yellow)
            Spacer(minLength: 0)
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
                ForEach(items.indices, id: \.self) { index in
                    ctcGuideItemView(items[index])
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
            ForEach(paths.indices, id: \.self) { i in
                Text(paths[i])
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
            withAnimation(.easeInOut(duration: 0.15)) {
                ctcOperation = isOn ? nil : operation
            }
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

    private var groupParamCard: some View {
        let match = ble.detectedGroupParam
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: match != nil ? "slider.horizontal.3" : "magnifyingglass")
                    .font(.caption)
                    .foregroundColor(match != nil ? .cyan : .gray)
                if let m = match {
                    Text([m.code, m.name].filter { !$0.isEmpty }.joined(separator: "  "))
                        .font(.system(size: 11.5 * textScale, weight: .heavy, design: .monospaced))
                        .foregroundColor(.yellow)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(tr(groupTabName + ": chờ mục cài đặt trên LCD", groupTabName + ": waiting for a setting item on LCD"))
                        .font(.system(size: 11 * textScale, weight: .medium, design: .monospaced))
                        .foregroundColor(.gray)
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
                .stroke(match != nil ? Color.cyan.opacity(0.6) : Color.white.opacity(0.12), lineWidth: 1)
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
        // Chỉ còn mục mã lỗi thì mở sẵn, trừ khi thang đang auto (nhường chỗ cho mô phỏng)
        showErrorGuide || (panelCount == 1 && displayedLiftSim == nil)
    }
    
    // Tách nhỏ từng phần để trình biên dịch Swift kiểm tra kiểu kịp thời gian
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

    // Bản sao vô hình của thanh TROUBLE thu gọn, chỉ để giữ chỗ (không bấm được)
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
                Text("CTC \(ble.cabinetType.rawValue): \(ctc.name)")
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
                Text("INV: " + inv.name)
                    .font(.system(size: 11.5 * textScale, weight: .heavy, design: .monospaced))
                    .foregroundColor(.yellow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Text(tr("Chưa phát hiện lỗi Inverter", "No inverter error detected"))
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

    // Mã lỗi lớn nhất của tủ đang chọn (GT đã có tới 164)
    private var maxErrorCode: Int {
        ElevatorErrorDatabase.shared.errors(for: ble.cabinetType).map { $0.code }.max() ?? 159
    }

    private func errorTitleText(_ err: ElevatorErrorDetail) -> String {
        let codeText: String = String(format: "%03d", err.code)
        return "\(err.errorName) [\(codeText)]"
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
                ? tr("Nhập tên lỗi Inverter (OC FAULT...)", "Enter inverter error (OC FAULT...)")
                : tr("Nhập mã (1-\(maxErrorCode)) hoặc ER_...", "Enter code (1-\(maxErrorCode)) or ER_..."))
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

            HStack(spacing: 6) {
                historyModeButton
                inverterModeButton
                ctcFaultModeButton
                Spacer(minLength: 0)
                // Công tắc WB/GT cho tra lỗi, chỉ hiện khi tab TROUBLE đang bật
                cabinetSelectorControl
            }
        }
    }

    private var ctcFaultModeButton: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            ble.ctcFaultMode.toggle()
        }) {
            HStack(spacing: 4) {
                Image(systemName: ble.ctcFaultMode ? "checkmark.square.fill" : "square")
                    .font(.system(size: 10 * textScale, weight: .bold))
                Text("Fault CTC")
                    .font(.system(size: 10.5 * textScale, weight: .bold))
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

    private var inverterModeButton: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            ble.inverterErrorMode.toggle()
        }) {
            HStack(spacing: 4) {
                Image(systemName: ble.inverterErrorMode ? "checkmark.square.fill" : "square")
                    .font(.system(size: 10 * textScale, weight: .bold))
                Text("Inverter Error")
                    .font(.system(size: 10.5 * textScale, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundColor(ble.inverterErrorMode ? .black : .white.opacity(0.9))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(ble.inverterErrorMode ? Color.yellow : Color.white.opacity(0.14))
            .cornerRadius(6)
        }
    }

    private var historyModeButton: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            ble.historyLine3Only.toggle()
        }) {
            HStack(spacing: 4) {
                Image(systemName: ble.historyLine3Only ? "checkmark.square.fill" : "square")
                    .font(.system(size: 10 * textScale, weight: .bold))
                Text("Fault History")
                    .font(.system(size: 10.5 * textScale, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundColor(ble.historyLine3Only ? .black : .white.opacity(0.9))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(ble.historyLine3Only ? Color.yellow : Color.white.opacity(0.14))
            .cornerRadius(6)
        }
    }
    private var errorSearchClearButton: some View {
        Button(action: {
            ble.manualErrorSearch = ""
            ble.scanErrorsFromLCD()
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
                Text(tr("Bạn có thể nhập tên lỗi vào ô trên để tra cứu.", "You can also type the error name above."))
                    .font(.system(size: 10.5 * textScale))
                    .foregroundColor(.gray)
            }
        } else if ble.inverterErrorMode {
            if let inv = ble.detectedInverterError {
                inverterErrorContentView(inv)
            } else {
                Text(tr("Bạn có thể nhập tên lỗi vào ô trên để tra cứu (ví dụ: 1.CMD OFF ERR).", "(e.g. 1.CMD OFF ERR)You can also type the error name above (e.g. 1.CMD OFF ERR)."))
                    .font(.system(size: 10.5 * textScale))
                    .foregroundColor(.gray)
            }
        } else if let err = shownError {
            errorDetailContentView(err)
        } else {
            Text(tr("Bạn có thể nhập mã số (1–\(maxErrorCode)) hoặc tên ER_... vào ô trên để tra cứu nhanh.", "Enter a code number (1–\(maxErrorCode)) or an ER_... name above to look it up quickly."))
                .font(.system(size: 10.5 * textScale))
                .foregroundColor(.gray)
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

    // Đang quay thì hiện nút dừng + thời gian ngay trên thanh trên cùng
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

    // Nút cài đặt: gom Quét BLE, Chụp ảnh, Quay video, Khóa phím, Mô phỏng cửa, Ngôn ngữ
    private var settingsMenu: some View {
        Menu {
            Button(action: toggleScan) {
                Label(ble.isConnected ? tr("Ngắt kết nối", "Disconnect") : tr("Quét BLE", "Scan BLE"),
                      systemImage: ble.isConnected ? "wifi.slash" : "antenna.radiowaves.left.and.right")
            }
            Button(action: captureScreen) {
                Label(tr("Chụp ảnh màn hình", "Screenshot"), systemImage: "camera.fill")
            }
            Button(action: toggleRecording) {
                Label(recorder.isRecording ? tr("Dừng quay video", "Stop recording") : tr("Quay video màn hình", "Record screen"),
                      systemImage: recorder.isRecording ? "stop.circle.fill" : "record.circle")
            }
            Button(action: toggleKeypadLock) {
                Label(isKeypadUnlocked ? tr("Khóa phím", "Lock keypad") : tr("Mở khóa phím", "Unlock keypad"),
                      systemImage: isKeypadUnlocked ? "lock.fill" : "lock.open.fill")
            }
            Divider()
            Picker(selection: $doorSimMode) {
                Label(tr("Tự động (khi chạy auto)", "Automatic (auto run)"), systemImage: "wand.and.stars").tag("auto")
                Label(tr("Luôn hiện", "Always show"), systemImage: "eye.fill").tag("always")
                Label(tr("Ẩn", "Hide"), systemImage: "eye.slash.fill").tag("off")
            } label: {
                Label(tr("Mô phỏng cửa", "Door simulator"), systemImage: "rectangle.split.2x1")
            }
            .pickerStyle(.menu)
            Picker(selection: $languageRaw) {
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
            // Công tắc WB/GT của bảng GPIO chỉ hiện khi tab GPIO đang bật
            if showGPIO {
                cabinetSelectorControl
            }
            Button(action: {
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.impactOccurred()
                ble.resetAllSpecs()
                selectedSignal = nil
            }) {
                HStack(spacing: 2) {
                    Image(systemName: "arrow.counterclockwise")
                    Text(tr("Đặt lại", "Reset"))
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.orange.opacity(0.9))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.08))
                .cornerRadius(5)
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
            ble.startScan()
            // Chờ menu đóng hẳn rồi mới mở bảng chọn thiết bị
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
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
            // Chờ menu đóng hẳn rồi mới bắt đầu quay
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

    // Chụp nguyên màn hình app đang hiển thị (LCD + mã lỗi + bảng GPIO nếu đang bật)
    private func captureScreen() {
        // Chờ menu đóng hẳn để menu không lọt vào ảnh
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
// 4 phím ESC - UP - DN - ENT nằm 1 hàng, trải đều theo chiều ngang để cầm 2 tay dễ bấm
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
private var devicePickerSheet: some View {
NavigationView {
List(ble.discoveredDevices) { item in
Button(action: {
ble.connect(to: item.peripheral)
showDeviceSheet = false
}) {
HStack {
Image(systemName: "antenna.radiowaves.left.and.right")
.foregroundColor(.blue)
VStack(alignment: .leading) {
Text(item.name)
.fontWeight(.semibold)
Text(item.id.uuidString)
.font(.caption2)
.foregroundColor(.gray)
}
Spacer()
SignalBarsView(rssi: item.rssi)
}
}
}
.navigationTitle(tr("Chọn bo BLE", "Select BLE Board"))
.toolbar {
ToolbarItem(placement: .navigationBarTrailing) {
Button(tr("Quét lại", "Rescan")) { ble.startScan() }
}
}
}
}
}
