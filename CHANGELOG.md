# Changelog

Tất cả các thay đổi của dự án QuickPhotos được ghi nhận tại đây theo quy tắc bắt buộc trong `AGENTS.md`.

## [v1.0.0] - Build 1 - 2026-12-03

- Commit: `4b10b87d65281f81b34921193eeddd02d41c0a7a`
- GitHub Actions Run: `#47078245995` (success)
- Mục tiêu thay đổi tóm tắt: Khởi tạo trọn gói Phase 0 + Phase 1 cho ứng dụng Native iOS QuickPhotos (iOS 18.0+, giao diện Tiếng Việt, Flat UI + SF Symbols), kèm bộ quy tắc chuẩn và workflow CI đóng gói unsigned IPA.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `AGENTS.md`, `GEMINI.md`, `CHANGELOG.md`, `.gitignore`: Thiết lập bộ quy chuẩn kỷ luật, nhật ký thay đổi và cấu hình bỏ qua file build tạm.
  - `project.yml`, `Resources/Assets.xcassets/*`: Khai báo cấu hình XcodeGen cho target `QuickPhotos` (iOS 18.0+) và `QuickPhotosTests`.
  - `scripts/bump-build.mjs`: Script tự động tăng `buildNumber`, sinh `Sources/App/AppVersion.swift` và đồng bộ `project.yml`.
  - `.github/workflows/build-ipa.yml`: Workflow CI chạy Unit Test trên iOS Simulator, build unsigned Release `.app`, đóng gói `.ipa`, upload Artifact và cập nhật GitHub Release `latest`.
  - `Sources/App/QuickPhotosApp.swift`, `Sources/App/AppVersion.swift`: Điểm khởi chạy ứng dụng SwiftUI ở chế độ nền tối phòng màu và quản lý phiên bản.
  - `Sources/Models/EditParameters.swift`: Mô hình tham số chỉnh sửa (`Codable`, `Equatable`, `Sendable`) gồm Ánh sáng, Màu sắc, Chi tiết và hàm nội suy cho preset.
  - `Sources/Engine/PhotoEditorEngine.swift`, `Sources/Engine/MetadataPreserver.swift`: Bộ máy xử lý ảnh Core Image dùng chung một `CIContext`, render proxy độ phân giải màn hình, bảo toàn EXIF/GPS và chuẩn hóa hướng ảnh.
  - `Sources/Services/PhotoLibraryService.swift`: Dịch vụ xin quyền `.addOnly` và lưu ảnh HEIC/JPEG về Apple Photos kèm metadata gốc.
  - `Sources/ViewModels/EditorViewModel.swift`: Quản lý trạng thái chỉnh sửa, ngăn xếp Hoàn tác/Làm lại, tự động cân bằng ảnh và render bất đồng bộ chống giật khi kéo thanh trượt.
  - `Sources/Views/EditorView.swift`, `Sources/Views/Components/AdjustmentSliderRow.swift`, `Sources/Views/Components/ZoomableImageCanvas.swift`: Giao diện chỉnh 1 ảnh chuẩn Flat UI iOS 18, hỗ trợ nhấn giữ xem ảnh gốc, phóng to/thu nhỏ, chạm đúp reset thông số và bảng thông tin phiên bản.
  - `Tests/PhotoEditorEngineTests.swift`: Bộ Unit Test kiểm tra thông số, độ phơi sáng, nhiệt độ màu, tối góc, co giãn ảnh proxy, bảo toàn metadata và xuất ảnh.
- Lệnh hoàn tác mẫu:

```bash
git revert 4b10b87d65281f81b34921193eeddd02d41c0a7a --no-edit
```
