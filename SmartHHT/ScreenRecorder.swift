import SwiftUI
import Combine
import CoreBluetooth
import AVFoundation
import ReplayKit

// Quay video màn hình bằng ReplayKit: hệ thống tự ghi nguyên màn hình app,
// không bắt giao diện vẽ lại từng khung nên không làm app bị khựng
final class ScreenRecorder: ObservableObject {
    @Published var isRecording = false
    @Published var seconds = 0
    private var timer: Timer?

    func start(onError: @escaping (String) -> Void) {
        let recorder = RPScreenRecorder.shared()
        guard recorder.isAvailable else {
            onError("Screen recording is not available on this device.")
            return
        }
        guard !recorder.isRecording else { return }
        recorder.isMicrophoneEnabled = false
        recorder.startRecording { [weak self] error in
            DispatchQueue.main.async {
                if let error = error {
                    onError(error.localizedDescription)
                    return
                }
                guard let self = self else { return }
                self.seconds = 0
                self.isRecording = true
                self.timer?.invalidate()
                self.timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    self?.seconds += 1
                }
            }
        }
    }

    func stop(completion: @escaping (URL?) -> Void) {
        timer?.invalidate()
        timer = nil
        isRecording = false
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("HHT_" + String(Int(Date().timeIntervalSince1970)) + ".mp4")
        try? FileManager.default.removeItem(at: url)
        RPScreenRecorder.shared().stopRecording(withOutput: url) { error in
            DispatchQueue.main.async {
                completion(error == nil ? url : nil)
            }
        }
    }
}
struct SharedMediaItem: Identifiable {
let id = UUID()
let item: Any
}
