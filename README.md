# Smart HHT (HHT-100)

Ứng dụng iOS (SwiftUI) thay bộ HHT cho tủ điều khiển thang máy: kết nối BLE, hiển thị LCD 4x20,
bàn phím ESC/UP/DN/ENT, dò lỗi TROUBLE, bảng GPIO, thông số HRGC-IGC5, tủ cửa CTC, mô phỏng cửa.

## Cấu trúc
| Đường dẫn | Nội dung |
|---|---|
| `project.yml` | Cấu hình project (XcodeGen), tên app, bundle id, quyền Bluetooth |
| `.github/workflows/build.yml` | GitHub Actions: build và xuất file `SmartHHT.ipa` |
| `SmartHHT/SmartHHTApp.swift` | Điểm vào của app |
| `SmartHHT/ContentView.swift` | Giao diện chính |
| `SmartHHT/BLEManager.swift` | Kết nối BLE, gửi phím, nhận LCD |
| `SmartHHT/HHTProtocol.swift` | UUID BLE, mã phím, bảng ký tự LCD, tên GPIO |
| `SmartHHT/ErrorData*.swift`, `ErrorEnglish.swift` | Bảng mã lỗi WB / GT và bản tiếng Anh |
| `SmartHHT/HRGCParams.swift` | Thông số HRGC S001–S999 |
| `SmartHHT/DoorSimulation.swift` | Mô phỏng cửa thang |
| `SmartHHT/InverterErrors.swift`, `CTCErrors.swift`, `CTCGuide.swift` | Lỗi biến tần, tủ cửa CTC |
| `SmartHHT/Models.swift`, `Components.swift`, `ScreenRecorder.swift` | Kiểu dữ liệu, thành phần giao diện, quay màn hình |

File `.xcodeproj` không lưu trong repo; GitHub Actions tạo ra từ `project.yml` mỗi lần build.
Thêm file `.swift` mới vào thư mục `SmartHHT/` là đủ, không cần sửa gì khác.

## Build
Mỗi lần push, vào tab **Actions** → lần chạy mới nhất → mục **Artifacts** → tải `SmartHHT-ipa`.
File IPA chưa ký số, cần ký lại khi cài lên iPhone (AltStore, Sideloadly...).

## Đổi tên app / bundle id
Sửa trong `project.yml`: `CFBundleDisplayName` và `PRODUCT_BUNDLE_IDENTIFIER`.
