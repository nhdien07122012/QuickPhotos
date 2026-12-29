# Changelog

Tất cả các thay đổi của dự án QuickPhotos được ghi nhận tại đây theo quy tắc bắt buộc trong `AGENTS.md`.

## [v1.11.0] - Build 16 - 2026-12-29

- Commit: `254232e60f29b31ba6f9367dc3026c232510975a` (CI retry: `6f30663948a836e7f0da9eaa97b52c2f0fe705b4`)
- GitHub Actions Run: `#52488239224` (success)
- Mục tiêu thay đổi tóm tắt: Bổ sung tính năng **Làm đẹp da chủ thể** (`Làm đẹp`, tab con thứ 5 trong tab `Nâng cao`) chạy **100% ngoại tuyến** trên iPhone (0 MB tăng dung lượng `.ipa`, xem trước Metal GPU thời gian thực), gồm 3 thông số **`Mịn da`**, **`Trắng sáng da`**, **`Sắc da hồng hào`** và tùy chọn **`Bảo vệ mắt & môi`** (giữ nguyên mắt, chân mày, môi sắc nét), kết hợp mặt nạ tách chủ thể Apple Vision và mặt nạ tông da YCbCr để không làm ảnh hưởng phông nền, tóc hay trang phục.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Models/EditParameters.swift`: Thêm `SkinRetouchParameters` (`smoothness`, `whitening`, `rosy`, `protectEyesAndLips`, `isActive`, `isIdentity`, `interpolated(amount:)`) và tích hợp trường `skin` tương thích ngược (`decodeIfPresent`) vào `EditParameters` + nhãn tóm tắt `"Làm đẹp da"` trong `activeSummaryTags`.
  - `Sources/Engine/SkinRetouchMaskBuilder.swift` (mới): Tạo 3D LUT `32x32x32` phân loại xác suất tông da YCbCr+HSV mượt (`CIFilter.colorCubeWithColorSpace`) và bộ tạo mặt nạ bảo vệ mắt, chân mày, môi bằng Apple Vision `VNDetectFaceLandmarksRequest` (`buildExclusionMask`).
  - `Sources/Engine/PhotoEditorEngine.swift`: Tách helper `alignMask` dùng chung cho nền ảnh & làm đẹp da; bổ sung `applySkinRetouch(...)` (mịn da tự nhiên có chế độ `fastDraft` 120Hz khi kéo, nâng sáng đều bằng `CIGammaAdjust` + khử ám vàng nhẹ, ánh hồng tự nhiên, trộn qua `CIBlendWithMask`) và tham số tùy chọn `skinProtectionMask` cho `apply`, `renderCGImage`, `renderUIImage`, `exportImageData`.
  - `Sources/Engine/BatchEditProcessor.swift`: Hỗ trợ sinh mặt nạ chủ thể và mặt nạ bảo vệ mắt/môi khi áp dụng hàng loạt bộ lọc có `skin.isActive`.
  - `Sources/Views/Components/SkinRetouchPanelView.swift` (mới): Giao diện Liquid Glass chuẩn SF Symbols (100% Tiếng Việt, không emoji) gồm 3 thanh trượt chạm đúp đặt lại, công tắc `Bảo vệ mắt & môi`, trạng thái nhận diện khuôn mặt và nút `Đặt lại`.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/EditorView.swift`: Thêm `AdvancedSubTab.beauty` (`"Làm đẹp"`), tải trước mặt nạ nền khi mở tab `Làm đẹp`, nâng cấp thanh chuyển 5 tab con trong `Nâng cao` sang dạng pill Liquid Glass cuộn ngang để không cắt chữ trên màn hình nhỏ, đồng bộ Undo/Redo, Auto Enhance, Preset, Copy/Paste, AI Upscale, Export và bảng thông tin Phiên bản.
  - `Tests/PhotoEditorEngineTests.swift`: Cập nhật `testAIUpscaleTargetSizeAndSubTabs` (5 tab con) và bổ sung `testSkinRetouchCodableMaskingAndRendering`.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.11` (`1.11.0`) và tăng `BUILD_NUMBER` lên Build 16.
- Lệnh hoàn tác mẫu:

```bash
git revert 254232e60f29b31ba6f9367dc3026c232510975a --no-edit
```

## [v1.10.0] - Build 15 - 2026-12-27

- Commit: `506005fffc483d5cb2c0e0101b6c8871d938018d`
- GitHub Actions Run: `#52052967006` (success)
- Mục tiêu thay đổi tóm tắt: Thay màn hình chờ trống bằng **lưới ảnh trực tiếp từ Thư viện iPhone (`PhotoKit`)** — mở ứng dụng thấy ngay các ảnh mới nhất trên máy (lọc nhanh `Gần đây` / `Yêu thích`, nút `Album` mở hộp thoại hệ thống), chạm vào bất kỳ ảnh nào để vào thẳng trình chỉnh sửa, và nhấn nút Thư viện góc trên trái để quay lại lưới ảnh bất kỳ lúc nào.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Services/PhotoLibraryBrowser.swift` (mới): Trình duyệt ảnh `PhotoKit` (`PHAsset`, `PHCachingImageManager`, `PHPhotoLibraryChangeObserver`) sắp xếp mới nhất lên đầu (tối đa 300 ảnh/lượt để nhẹ RAM), hỗ trợ lọc `Gần đây` / `Yêu thích`, nạp ảnh gốc có `DataContinuationGuard` chống resume lặp và tự cập nhật khi thư viện thay đổi.
  - `Sources/Views/Components/PhotoLibraryGridView.swift` (mới): Giao diện lưới ảnh 3 cột (4 cột trên màn rộng), hỗ trợ quyền truy cập Đầy đủ / Giới hạn / Từ chối (có nút `Mở Cài đặt` và `Chọn ảnh thủ công`), tự tải lại khi quay về ứng dụng từ Cài đặt, giữ lối tắt `Từ ảnh mẫu` & `Drive` ngay trên tab `Bộ lọc`.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/EditorView.swift`: Thêm `closeCurrentImage()` (bảo toàn preset, clipboard và cấu hình sao lưu Drive); thay `emptyStateView` bằng `PhotoLibraryGridView`, đổi nút góc trên trái khi đang chỉnh thành nút quay về lưới ảnh, thêm lối tắt `Đồng bộ Drive` & `Tạo bộ lọc từ ảnh mẫu` trên thanh công cụ màn hình lưới ảnh và cập nhật dòng thông tin trong bảng Phiên bản.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung `testPhotoLibraryBrowserGridHelpers`.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.10` (`1.10.0`) và tăng `BUILD_NUMBER` lên Build 15.
- Lệnh hoàn tác mẫu:

```bash
git revert 506005fffc483d5cb2c0e0101b6c8871d938018d --no-edit
```

## [v1.9.0] - Build 14 - 2026-12-19

- Commit: `e2a3e304f881890710760d57277c67e93728b533`
- GitHub Actions Run: `#50503107653` (success)
- Mục tiêu thay đổi tóm tắt: Tối ưu độ mượt khi chỉnh thông số và kéo thanh cường độ lên chuẩn **Metal GPU Live Preview (60–120 FPS)** tương tự ứng dụng Ảnh mặc định iPhone (hết giật lag khi kéo), đồng thời tinh chỉnh giao diện trực quan hơn (thước kéo `RulerScrubberView` cho cường độ bộ lọc, thanh dẫn nổi bật, rung haptic chuẩn bị sẵn, nút mắt so sánh ảnh gốc nổi trên khung ảnh, nhãn HUD giá trị trực tiếp và mở rộng diện tích hiển thị ảnh).
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Views/Components/MetalImagePreviewView.swift` (mới), `Sources/Views/Components/ZoomableImageCanvas.swift`: Hiển thị trực tiếp `CIImage` lên `MTKView` qua `CIContext(mtlCommandQueue:)` giữ trong suốt nền; bổ sung nút mắt nhấn giữ so sánh ảnh gốc và badge mức phóng đại (`1.x`–`5.0x`).
  - `Sources/Engine/ColorCubeBuilder.swift`, `Sources/Engine/PhotoEditorEngine.swift`: Hỗ trợ `fastDimension` (`16^3` LUT khi kéo, `24^3` khi thả tay/xuất ảnh), `rasterizeProxyImage` (rasterize sẵn proxy `1400 px` & `768 px` một lần khi nạp ảnh) và chế độ `fastDraft` bỏ qua tạm thời `CINoiseReduction` lúc đang kéo tay.
  - `Sources/ViewModels/EditorViewModel.swift`: Cập nhật đồ thị `CIImage` đồng bộ trực tiếp không qua `CGImage` trên CPU mỗi khung hình khi kéo; chuyển tác vụ `UIImage` fallback và `histogram` (throttle `120 ms`) sang nền chỉ khi rảnh hoặc thả tay; bổ sung `beginPresetIntensityEditing`, `endPresetIntensityEditing` và `activeHUDLabel`.
  - `Sources/Views/Components/RulerScrubberView.swift`, `Sources/Views/Components/BasicAdjustmentDialView.swift`, `Sources/Views/Components/PresetStripView.swift`, `Sources/Views/Components/AdjustmentSliderRow.swift`, `Sources/Views/EditorView.swift`: Chuẩn bị sẵn `ScrubberHaptics`, thêm 41 vạch chia + thanh dẫn nối về vị trí mặc định, thay thanh kéo `Cường độ bộ lọc` bằng `RulerScrubberView` mượt và đặt ngay dưới `Bộ lọc có sẵn`, làm rõ badge giá trị và mở rộng khung ảnh (`0.65` / `0.52`).
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung `testRasterizedProxyAndFastDraftRendering` và `testMetalPreviewAspectFitRectCalculation`.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.9` (`1.9.0`) và tăng `BUILD_NUMBER` lên Build 14.
- Lệnh hoàn tác mẫu:

```bash
git revert e2a3e304f881890710760d57277c67e93728b533 --no-edit
```

## [v1.8.0] - Build 13 - 2026-12-13

- Commit: `8e1b7b33e2a0083f6f46f490848b955cf82d1695`
- GitHub Actions Run: `#49122006331` (success)
- Mục tiêu thay đổi tóm tắt: Bổ sung hai tính năng mới: **Phân tích ảnh mẫu thành bộ lọc** (tải lên một tấm ảnh bất kỳ để tự trích xuất tông màu, ánh sáng, độ tương phản, phai phim, HSL, cân bằng trắng và phân tách sắc độ thành Preset tự lưu) và **Sao lưu & Đồng bộ Preset lên Drive của iPhone** (liên kết/tạo thư mục trên iCloud Drive qua ứng dụng Tệp bằng Security-Scoped Bookmark để tự động sao lưu và khôi phục lại toàn bộ preset nếu gỡ app, kèm xuất/nhập tệp `.json`); đồng thời đưa lối tắt `Từ ảnh mẫu`, `Nhiều ảnh` và `Sao lưu Drive` lên ngay đầu tab `Bộ lọc`.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Engine/ReferenceStyleAnalyzer.swift` (mới): Phân tích ảnh mẫu ngoại tuyến (phân vị độ sáng, độ phai vùng đen, cân bằng trắng trung tính, bão hòa/vibrance, HSL 6 kênh, Color Grading sáng/tối, vignette, clarity) để sinh `StyleAnalysisReport` với công thức `EditParameters` khớp bộ máy `PhotoEditorEngine` + bảng màu và tóm tắt Tiếng Việt.
  - `Sources/Services/PresetStore.swift`, `Sources/Services/PresetBackupManager.swift` (mới), `project.yml`: Thêm `mergeUserPresets(_:)` chống trùng lặp; tạo trình quản lý sao lưu JSON (`PresetBackupArchive`, `PresetBackupDocument`) với `UIDocumentPickerViewController` chọn/tạo thư mục, `NSFileCoordinator`, tự động sao lưu khi lưu/xóa preset và bật khóa `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`.
  - `Sources/Views/Components/ReferenceStyleSheetView.swift` (mới), `Sources/Views/Components/PresetBackupSheetView.swift` (mới): Giao diện Liquid Glass phân tích ảnh mẫu có xem trước trực tiếp + thanh cường độ khớp màu, và giao diện quản lý liên kết/sao lưu/khôi phục thư mục Drive + xuất/nhập tệp `.json`.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/Components/PresetStripView.swift`, `Sources/Views/EditorView.swift`: Tích hợp lưu preset từ ảnh mẫu, tự động sao lưu nền, thanh lối tắt nhanh đầu tab `Bộ lọc`, các mục trong Menu `...`, nút truy cập khi chưa chọn ảnh và thông tin phiên bản.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung `testReferenceStyleAnalyzerExtractsWarmBWAndSplitToneLooks` và `testPresetBackupArchiveEncodeMergeAndFolderSync`.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.8` (`1.8.0`) và tăng `BUILD_NUMBER` lên Build 13.
- Lệnh hoàn tác mẫu:

```bash
git revert 8e1b7b33e2a0083f6f46f490848b955cf82d1695 --no-edit
```

## [v1.7.0] - Build 12 - 2026-12-13

- Commit: `a8ddd172c14bc5a6509d6336332d408343299286`
- GitHub Actions Run: `#49112564020` (success)
- Mục tiêu thay đổi tóm tắt: Bổ sung tính năng **Sao chép bộ lọc & Áp dụng hàng loạt cho nhiều ảnh** (`Sao chép bộ lọc` / `Dán bộ lọc` và chọn nhiều ảnh trong Thư viện để áp dụng chung một công thức chỉnh ảnh), hỗ trợ xem trước ảnh thu nhỏ đã áp bộ lọc, chọn lọc thành phần sao chép (`Ánh sáng/Màu sắc/Hiệu ứng`, `Tách nền`, `Cắt xén`), giữ nguyên EXIF/GPS gốc của từng ảnh và xử lý tuần tự an toàn RAM trên iPhone.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Models/EditParameters.swift`: Bổ sung `BatchCopyOptions`, `filtered(with:)`, `hasColorOrToneEdits` và `activeSummaryTags`.
  - `Sources/Services/PhotoLibraryService.swift`: Tách helper `ensureAddOnlyAuthorization()` để xin quyền lưu Thư viện một lần trước khi xử lý hàng loạt.
  - `Sources/Engine/BatchEditProcessor.swift` (mới): Tạo bộ xử lý tuần tự từng ảnh trong `autoreleasepool` (`processSinglePhotoData`, `renderPreviewThumbnail`, `processAndSave`), hỗ trợ hủy giữa chừng và báo tiến trình.
  - `Sources/Views/Components/BatchApplyView.swift` (mới): Màn hình Liquid Glass chọn tối đa 50 ảnh (`PhotosPicker`), xem trước tối đa 12 thumbnail đã áp bộ lọc, tùy chọn thành phần sao chép, chọn định dạng xuất (`HEIC`/`JPEG`/`PNG`), thanh tiến trình và tóm tắt kết quả.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/Components/PresetStripView.swift`, `Sources/Views/EditorView.swift`: Thêm `copyCurrentEdits`, `pasteCopiedEdits` (lưu tạm vào `UserDefaults`), card `Sao chép & Áp dụng nhiều ảnh` dưới tab `Bộ lọc`, các mục menu trên thanh công cụ và dòng thông tin trong bảng Phiên bản.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung `testBatchCopyOptionsFilteringAndSummaryTags` và `testBatchProcessorAppliesSameFilterToMultiplePhotos`.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.7` (`1.7.0`) và tăng `BUILD_NUMBER` lên Build 12.
- Lệnh hoàn tác mẫu:

```bash
git revert a8ddd172c14bc5a6509d6336332d408343299286 --no-edit
```

## [v1.6.0] - Build 11 - 2026-12-07

- Commit: `61ee0a969e20355b75e4b947473ae4a82d0500fb`
- GitHub Actions Run: `#47741567952` (success)
- Mục tiêu thay đổi tóm tắt: Nâng cấp tab `AI Đám mây` (Google Gemini) để tự động tải và hiển thị danh sách mô hình mới nhất hiện có trên chính tài khoản/khóa API đang dùng qua endpoint `GET /v1beta/models` thay vì danh sách cố định, tự lọc các mô hình ảnh và sắp xếp theo phiên bản giảm dần (hỗ trợ nút tải lại, chuyển đổi hiện toàn bộ mô hình, và tự thử lại khi mô hình không nhận tham số `imageSize`/`imageConfig`).
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Engine/GeminiCloudEngine.swift`: Thay enum cố định bằng struct `GeminiModelInfo` động; bổ sung `parseModelsPage(from:)`, `sortModels(_:)`, `fetchAvailableModels(apiKey:)` phân trang tới 100 mô hình/trang; bổ sung cơ chế fallback `imageSize` -> bỏ `imageConfig` khi gặp lỗi `400` không tương thích tham số.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/Components/EnhancePanelView.swift`: Thêm trạng thái tải mô hình tài khoản (`loadGeminiModels`), lưu lựa chọn `selectedGeminiModelID` vào `UserDefaults`, tự tải danh sách ngay khi mở tab hoặc sau khi lưu khóa API, hiển thị danh sách mô hình ảnh mới nhất kèm công tắc hiện tất cả mô hình hỗ trợ `generateContent`.
  - `Tests/PhotoEditorEngineTests.swift`: Cập nhật `testGeminiCloudPayloadAndResponseParsing` cho `GeminiModelInfo` và thêm `testGeminiListModelsParsingFilteringAndSorting`.
  - `Sources/App/AppVersion.swift`, `project.yml`: Giữ phiên bản UI `v1.6` (`1.6.0`) và tăng `BUILD_NUMBER` lên Build 11.
- Lệnh hoàn tác mẫu:

```bash
git revert 61ee0a969e20355b75e4b947473ae4a82d0500fb --no-edit
```

## [v1.6.0] - Build 10 - 2026-12-07

- Commit: `c1b6fa552961473d91d2f20467c16c320f9b72e8`
- GitHub Actions Run: `#47739433326` (success)
- Mục tiêu thay đổi tóm tắt: Thay thế hoàn toàn nhà cung cấp Replicate trong chế độ `AI Đám mây` (`Nâng cao -> Siêu nét`) bằng Google Gemini Image API (`gemini-3.1-flash-image-preview`, `gemini-3-pro-image-preview`, `gemini-2.5-flash-image`) sử dụng khóa API từ Google AI Studio; giữ nguyên 100% chế độ `Khuôn mặt` (GFPGAN v1.4 CoreML ngoại tuyến), `Tăng nét` (Real-ESRGAN x4plus) và mọi tính năng khác.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Engine/ReplicateCloudEngine.swift` (đã xóa), `Sources/Engine/GeminiCloudEngine.swift` (mới): Gọi REST API `generativelanguage.googleapis.com/v1beta/models/{model}:generateContent` với header `x-goog-api-key`, tự chọn `aspectRatio` gần nhất, cấu hình `imageSize` (`1K`/`2K`/`4K` cho dòng Gemini 3), ánh xạ chi tiết lỗi khóa API/hạn mức/bộ lọc an toàn sang Tiếng Việt và giải mã ảnh trả về.
  - `Sources/Services/KeychainTokenStore.swift`: Chuyển Keychain sang lưu khóa Google Gemini (`com.nhdien.quickphotos.gemini` / `api_key`) và che khóa dạng `AIza****1234`.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/Components/EnhancePanelView.swift`, `Sources/Views/EditorView.swift`: Cập nhật giao diện & trạng thái tab `AI Đám mây` cho Google Gemini (chọn 3 mô hình Gemini Image, thanh `Giữ nét gốc`, chọn độ phân giải `1K`/`2K`/`4K`) và bảng thông tin phiên bản.
  - `Tests/PhotoEditorEngineTests.swift`: Cập nhật Unit Test kiểm tra dựng payload Gemini, chọn tỷ lệ khung hình, giải mã phản hồi ảnh `inlineData`, phân loại lỗi API/an toàn và che khóa API.
  - `Sources/App/AppVersion.swift`, `project.yml`: Giữ phiên bản UI `v1.6` (`1.6.0`) và tăng `BUILD_NUMBER` lên Build 10.
- Lệnh hoàn tác mẫu:

```bash
git revert c1b6fa552961473d91d2f20467c16c320f9b72e8 --no-edit
```

## [v1.6.0] - Build 9 - 2026-12-07

- Commit: `a5038dc1bba293f3cf5ebe3ef2538b49c9b06d8f`
- GitHub Actions Run: `#47733809008` (success)
- Mục tiêu thay đổi tóm tắt: Bổ sung phục hồi khuôn mặt mờ nặng kiểu Remini ở tab `Nâng cao -> Siêu nét` với 3 chế độ: `Khuôn mặt` (GFPGAN v1.4 CoreML ngoại tuyến + Apple Vision căn chỉnh khuôn mặt, mô hình tải theo nhu cầu trong app nên gói `.ipa` vẫn gọn nhẹ), `Tăng nét` (giữ nguyên Real-ESRGAN 2x / 4x) và `AI Đám mây` (Replicate API: CodeFormer / Clarity Upscaler, khóa API lưu trong Keychain).
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Engine/FaceRestorationEngine.swift` (mới): `GFPGANModelManager` tải `GFPGAN.mlpackage` (Manifest.json + model.mlmodel khoảng 322 MB) bằng `URLSessionDownloadTask` có tiến trình và hủy, biên dịch trên máy bằng `MLModel.compileModel(at:)` vào `Application Support/QuickPhotosModels` (loại khỏi sao lưu), hỗ trợ xóa mô hình. `FaceRestorationEngine` dò khuôn mặt bằng `VNDetectFaceLandmarksRequest`, căn chỉnh theo mẫu mắt FFHQ 512x512, chạy GFPGAN, ghép lại bằng mặt nạ elip làm mềm (`CIBlendWithMask`) và giữ nguyên độ phân giải ảnh gốc.
  - `Sources/Engine/ReplicateCloudEngine.swift` (mới): Luồng tải ảnh `POST /v1/files`, lấy phiên bản mới nhất của mô hình, tạo và thăm dò `POST /v1/predictions` (hủy an toàn, giới hạn 180 giây), tải kết quả; các hàm dựng payload và phân tích phản hồi tách riêng để kiểm thử.
  - `Sources/Services/KeychainTokenStore.swift` (mới): Lưu khóa API Replicate trong Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), che khóa khi hiển thị.
  - `Sources/ViewModels/EditorViewModel.swift`: Thêm `AIEnhanceMode`, trạng thái tải/cài mô hình GFPGAN, tác vụ `runFaceRestoration`, `runCloudAIRestore`, quản lý khóa API; dùng chung cơ chế kết quả AI, hủy và hoàn nguyên với Real-ESRGAN (`runAIUpscale` giữ nguyên hành vi).
  - `Sources/Views/Components/EnhancePanelView.swift`, `Sources/Views/EditorView.swift`: Bảng `Siêu nét` mới với bộ chọn 3 chế độ Liquid Glass, thẻ kết quả + `Hoàn nguyên`, thẻ tiến trình + `Hủy`; cập nhật dòng thông tin AI trong bảng phiên bản.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung 4 Unit Test (căn chỉnh khuôn mặt và phép nghịch đảo, ghép mặt nạ giữ nguyên nền, payload và phân tích phản hồi Replicate, che/kiểm tra khóa API).
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.6` (`1.6.0`) và tăng `BUILD_NUMBER` lên Build 9.
- Lệnh hoàn tác mẫu:

```bash
git revert a5038dc1bba293f3cf5ebe3ef2538b49c9b06d8f --no-edit
```

## [v1.5.0] - Build 8 - 2026-12-07

- Commit: `420c8c0714e0cc32c56f7229179558da7516b238`
- GitHub Actions Run: `#47729733052` (success)
- Mục tiêu thay đổi tóm tắt: Thay thế hoàn toàn bộ lọc Siêu nét kiểu chỉnh màu của Build 7 bằng AI Tái tạo điểm ảnh thực sự (`RealESRGAN-x4plus` CoreML) chạy ngoại tuyến trên iPhone, hỗ trợ phóng đại tái tạo chi tiết 2x / 4x theo cơ chế chia mảnh (tiling 256x256), thanh tiến trình + nút Hủy và nhấn giữ so sánh Trước/Sau AI.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `.github/workflows/build-ipa.yml`, `project.yml`, `.gitignore`: Cấu hình CI tự động tải `RealESRGAN-x4plus.mlpackage.zip`, biên dịch bằng `xcrun coremlcompiler compile` thành `RealESRGAN-x4plus.mlmodelc` và nhúng vào app bundle mà không làm phình repo Git.
  - `Sources/Engine/NeuralUpscalerEngine.swift`: Bộ máy AI CoreML chia mảnh 256x256 (padding 16px, giới hạn trần 4096px, hỗ trợ cả Float16/Float32 và ImageBuffer, báo tiến trình và hủy an toàn).
  - `Sources/Models/EditParameters.swift`, `Sources/Engine/PhotoEditorEngine.swift`: Gỡ bỏ các thông số và bộ lọc sharpening Build 7.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/Components/EnhancePanelView.swift`, `Sources/Views/Components/BasicAdjustmentDialView.swift`, `Sources/Views/EditorView.swift`: Quản lý tách biệt ảnh gốc và ảnh đã tái tạo AI để giữ EXIF, nhấn giữ so sánh ảnh gốc trước AI, nút 1 chạm `AI Nét` ở tab `Điều chỉnh`, bảng điều khiển chọn 2x/4x + thanh tiến trình ở tab `Nâng cao -> Siêu nét` và overlay tiến trình trên ảnh.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung 2 Unit Test kiểm tra tính toán kích thước 2x/4x và chạy suy luận CoreML `RealESRGAN-x4plus` thực tế trong bundle.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.5` (`1.5.0`) và tăng `BUILD_NUMBER` lên Build 8.
- Lệnh hoàn tác mẫu:

```bash
git revert 420c8c0714e0cc32c56f7229179558da7516b238 --no-edit
```

## [v1.4.0] - Build 7 - 2026-12-06

- Commit: `3f98bf35ced664e1b91c00ef856f45151811b919`
- GitHub Actions Run: `#47663651485` (success)
- Mục tiêu thay đổi tóm tắt: Bổ sung tính năng Tăng chất lượng ảnh & Làm nét ảnh mờ (`Siêu nét`) ngoại tuyến bằng chuỗi Core Image đa tầng, tích hợp nút bật/tắt 1 chạm trong tab `Điều chỉnh` và phân mục tinh chỉnh chuyên sâu thứ 4 trong tab `Nâng cao` (kèm tùy chọn Tăng độ phân giải 2x khi xuất ảnh).
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Models/EditParameters.swift`, `Sources/Engine/PhotoEditorEngine.swift`: Bổ sung `EnhancePresetLevel`, `PhotoEnhanceParameters`, chuỗi `applyEnhance` (Phóng to 2x Lanczos giới hạn trần 4096px -> Khử nhiễu nén -> Chi tiết vi mô -> Khử mờ đa bán kính chống halo) và kích hoạt upscale 2x khi xuất ảnh.
  - `Sources/Views/Components/EnhancePanelView.swift`: Tạo bảng điều khiển `Siêu nét` gồm 4 mức cài sẵn (`Tắt`, `Nhẹ`, `Vừa`, `Mạnh`), 3 thanh trượt tinh chỉnh và công tắc Tăng độ phân giải 2x kèm xem trước kích thước xuất.
  - `Sources/Views/Components/BasicAdjustmentDialView.swift`, `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/EditorView.swift`: Thêm nút 1 chạm `Siêu nét` cạnh nút `Tự động` trong tab `Điều chỉnh` và phân mục thứ 4 `Siêu nét` trong tab `Nâng cao`.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung 4 Unit Test kiểm tra tương thích Codable, tăng tương phản biên khi khử mờ, phóng to 2x giữ giới hạn trần 4096px và xuất ảnh 2x.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.4` (`1.4.0`) và tăng `BUILD_NUMBER` lên Build 7.
- Lệnh hoàn tác mẫu:

```bash
git revert 3f98bf35ced664e1b91c00ef856f45151811b919 --no-edit
```

## [v1.3.0] - Build 6 - 2026-12-06

- Commit: `2d2bf7a4fd708e94e3241dac1f8bbf4940387b19`
- GitHub Actions Run: `#47618401585` (success)
- Mục tiêu thay đổi tóm tắt: Bổ sung tính năng tách nền / xóa phông làm nổi bật chủ thể ngoại tuyến bằng Apple Vision (`VNGenerateForegroundInstanceMaskRequest`) + Core Image tại tab thứ 5 (`Nền ảnh`) trên Menu Dock Liquid Glass, hỗ trợ Xóa phông (làm mờ + tối/giảm bão hòa nền), Xóa nền trong suốt (xuất PNG), và Thay nền màu trơn.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Engine/SubjectMaskGenerator.swift`: Tạo mặt nạ tách chủ thể bằng `VNGenerateForegroundInstanceMaskRequest` chuẩn hóa đúng tọa độ ảnh.
  - `Sources/Models/EditParameters.swift`, `Sources/Engine/MetadataPreserver.swift`: Thêm tab thứ 5 `.background` (`Nền ảnh`), cấu hình `BackgroundEditParameters`, `BackgroundMode`, `RGBAColor` và định dạng xuất `ExportFormat.png` giữ kênh alpha trong suốt.
  - `Sources/Engine/PhotoEditorEngine.swift`: Bổ sung `applyBackground(_:to:rawMask:crop:)` hỗ trợ làm mờ hậu cảnh + chỉnh sáng/bão hòa nền, xóa nền trong suốt, thay nền màu trơn và làm mềm viền đồng bộ theo độ phân giải ảnh.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/Components/BackgroundPanelView.swift`, `Sources/Views/Components/ZoomableImageCanvas.swift`, `Sources/Views/EditorView.swift`: Thêm bảng điều khiển tab `Nền ảnh` (6 màu mẫu + ColorPicker + thanh trượt), lưới caro hiển thị vùng trong suốt khi xóa nền và ưu tiên lựa chọn PNG trong hộp thoại Lưu.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung 4 Unit Test cho 5 tab, Codable tương thích ngược, thay nền màu trơn, tách nền trong suốt xuất PNG và xóa phông làm tối hậu cảnh.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.3` (`1.3.0`) và tăng `BUILD_NUMBER` lên Build 6.
- Lệnh hoàn tác mẫu:

```bash
git revert 2d2bf7a4fd708e94e3241dac1f8bbf4940387b19 --no-edit
```

## [v1.2.0] - Build 5 - 2026-12-05

- Commit: `6508e6f9ef16b8176d9b5263b54c223991974c5a`
- GitHub Actions Run: `#47503924697` (success)
- Mục tiêu thay đổi tóm tắt: Khắc phục lỗi màn hình bắt đầu ở các tab chức năng (sửa lỗi vòng tròn xanh đặc che mất biểu tượng, căn giữa tiêu đề và hiển thị ngữ cảnh riêng cho từng tab) và bật chế độ Sáng / Tối (Light Mode / Dark Mode) tự động theo hệ thống iPhone.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/App/QuickPhotosApp.swift`, `Sources/Theme/AppTheme.swift`, `Sources/Theme/LiquidGlassStyle.swift`: Gỡ bỏ khóa `.preferredColorScheme(.dark)`, bổ sung hệ màu ngữ nghĩa `AppTheme` dùng `systemGroupedBackground`, `secondarySystemGroupedBackground`, `secondarySystemFill`, `Color.primary` để giao diện tự động thích ứng mượt giữa Sáng và Tối.
  - `Sources/Views/EditorView.swift`: Sửa lỗi vòng tròn xanh che mất biểu tượng (dùng `.liquidGlassCircle()` không phủ tint trùng màu icon), căn giữa toàn bộ tiêu đề/mô tả và tách nội dung màn hình bắt đầu rõ ràng theo 4 tab (`Điều chỉnh`, `Bộ lọc`, `Nâng cao`, `Cắt xén`).
  - `Sources/Views/Components/*`: Đồng bộ màu sắc thích ứng Sáng/Tối cho `BasicAdjustmentDialView`, `RulerScrubberView`, `ZoomableImageCanvas`, `AdjustmentSliderRow`, `ToneCurvePreviewView`, `ColorMixerPanelView`, `PresetStripView` và `CropControlsView`.
  - `Sources/App/AppVersion.swift`, `project.yml`: Giữ nguyên UI tag `v1.2` (`1.2.0`) và tăng `BUILD_NUMBER` lên Build 5.
- Lệnh hoàn tác mẫu:

```bash
git revert 6508e6f9ef16b8176d9b5263b54c223991974c5a --no-edit
```

## [v1.2.0] - Build 4 - 2026-12-04

- Commit: `0acf3478846b5052134bf411c2e200dccc84537b`
- GitHub Actions Run: `#47262093361` (success)
- Mục tiêu thay đổi tóm tắt: Thiết kế lại bố cục 4 tab chuẩn Apple Photos iOS 26 (`Điều chỉnh`, `Bộ lọc`, `Nâng cao`, `Cắt xén`): tách riêng khu vực `Preset tự lưu` bên dưới `Bộ lọc có sẵn`, làm mới tab `Điều chỉnh` với vòng tròn cuộn ngang + thước chia vạch gồm 15 công cụ cơ bản giống iPhone mặc định, và gom màu sắc/sắc độ/hiệu ứng chuyên sâu vào tab `Nâng cao`.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Models/EditParameters.swift`, `Sources/Engine/PhotoEditorEngine.swift`: Cập nhật `EditorTab` thành 4 tab (`Điều chỉnh`, `Bộ lọc`, `Nâng cao`, `Cắt xén`), bổ sung `brilliance` (`Độ chói`), `brightness` (`Độ sáng`), `definition` (`Độ nét`), hỗ trợ `vignette` 2 chiều (`Độ sáng viền`), và khai báo `basicControls` (15 công cụ).
  - `Sources/Views/Components/RulerScrubberView.swift`, `Sources/Views/Components/BasicAdjustmentDialView.swift`: Tạo bánh xe vòng tròn cuộn ngang + thước chia vạch dọc có snap điểm 0, phản hồi xúc giác và vòng cung tiến độ giống ứng dụng Ảnh mặc định iPhone.
  - `Sources/Views/Components/PresetStripView.swift`: Tách riêng phần `Bộ lọc có sẵn` phía trên và khu vực `Preset tự lưu` phía dưới kèm nút Lưu mới, xóa preset cá nhân và thanh Cường độ.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/EditorView.swift`: Hiển thị tiêu đề chế độ in hoa trên toolbar (`ĐIỀU CHỈNH`...), badge thông số nổi Liquid Glass ở đáy ảnh, tab `Nâng cao` gom Sắc độ / Màu sắc HSL & Phân màu / Hiệu ứng.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung 3 Unit Test kiểm tra đủ 15 công cụ cơ bản, `brightness`, `brilliance`, `definition` và `vignette` làm sáng viền.
  - `Sources/App/AppVersion.swift`, `project.yml`: Nâng phiên bản UI `v1.2` (`1.2.0`) và tăng `BUILD_NUMBER` lên Build 4.
- Lệnh hoàn tác mẫu:

```bash
git revert 0acf3478846b5052134bf411c2e200dccc84537b --no-edit
```

## [v1.1.0] - Build 3 - 2026-12-03

- Commit: `17e153cbf6116d79c2ce09a60a7b13c3705a8010`
- GitHub Actions Run: `#47089741207` (success)
- Mục tiêu thay đổi tóm tắt: Khắc phục triệt để lỗi vỡ bố cục thanh điều hướng (bóp chữ dọc và viền kính phình to) và chuyển thanh Menu Bar sang native iOS 26 `TabView` + `NavigationStack` `.toolbar` để hiển thị chuẩn hiệu ứng kính lỏng nổi có thấu kính khúc xạ quang học.
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Sources/Models/EditParameters.swift`, `Sources/ViewModels/EditorViewModel.swift`: Gọn hóa `EditorTab` thành 5 tab chuẩn (`Mẫu màu`, `Ánh sáng`, `Màu sắc`, `Hiệu ứng`, `Cắt xoay`), hiển thị cả nhóm Hiệu ứng và Chi tiết trong tab `Hiệu ứng` để giữ nguyên 100% công cụ.
  - `Sources/Views/EditorView.swift`: Tái cấu trúc màn hình chính dùng native `TabView` (thanh Menu Bar Liquid Glass iOS 26 nổi phía dưới có hiệu ứng thấu kính) và `NavigationStack` `.toolbar` (viên nang Liquid Glass chuẩn kích thước cho nút Chọn ảnh/Hoàn tác/Làm lại, Menu `ellipsis`, và nút `.confirmationAction` Lưu).
  - `Sources/Views/Components/AdjustmentSliderRow.swift`, `ToneCurvePreviewView.swift`, `ColorMixerPanelView.swift`, `PresetStripView.swift`, `CropControlsView.swift`: Dùng nền tối phẳng nhẹ cho các thẻ bên trong vùng cuộn để loại bỏ kính lồng kính; xóa `FloatingGlassMenuBar.swift`.
  - `Sources/App/AppVersion.swift`, `project.yml`: Giữ UI tag `v1.1` (`1.1.0`) và tăng `BUILD_NUMBER` lên Build 3.
- Lệnh hoàn tác mẫu:

```bash
git revert 17e153cbf6116d79c2ce09a60a7b13c3705a8010 --no-edit
```

## [v1.1.0] - Build 2 - 2026-12-03

- Commit: `a4754a572e5f68a1903442a0097b4273498ee761` (feature commit: `3432d16bf76d075c892ec68bdcf63fdf295feff6`)
- GitHub Actions Run: `#47082926415` (success)
- Mục tiêu thay đổi tóm tắt: Thiết kế bộ App Icon 3 biến thể Trắng / Đen / Clear-Tinted chuẩn iOS 18+, tái thiết kế giao diện Liquid Glass iOS 26+ kèm Menu Bar nổi, và bổ sung đầy đủ bộ công cụ chỉnh ảnh chuẩn Lightroom (Preset, Điểm trắng/đen, Đường cong sắc độ, Histogram RGB, Trộn màu HSL 6 dải, Phân màu Shadows/Highlights, Hiệu ứng Clarity/Dehaze/Fade/Grain, Chi tiết Giảm nhiễu, Cắt/Xoay/Cân bằng góc nghiêng).
- Chi tiết kỹ thuật các file đã chỉnh sửa:
  - `Resources/Assets.xcassets/AppIcon.appiconset/*`: Tạo 3 icon 1024x1024 `AppIcon-Light.png` (RGB), `AppIcon-Dark.png` (RGBA trong suốt) và `AppIcon-Tinted.png` (RGBA luminosity mask) kèm `Contents.json` chuẩn iOS 18+.
  - `Sources/Theme/LiquidGlassStyle.swift`: Hệ thống modifier Liquid Glass iOS 26+ (`GlassEffectContainer`, `.glassEffect`, `.buttonStyle(.glass)` / `.glassProminent`) có fallback vật liệu kính cho iOS 18-25.
  - `Sources/Models/EditParameters.swift`, `Sources/Models/PhotoPreset.swift`, `Sources/Services/PresetStore.swift`: Mở rộng toàn bộ tham số Lightroom (tương thích ngược JSON Build 1), 6 preset tích hợp và lưu/xóa preset cá nhân.
  - `Sources/Engine/ColorCubeBuilder.swift`, `Sources/Engine/PhotoEditorEngine.swift`: Bổ sung 3D LUT `CIColorCubeWithColorSpace` cho HSL 6 kênh + Phân màu, Đường cong sắc độ hợp nhất, Khử sương mù, Độ rõ nét, Hạt phim, Giảm nhiễu, Cắt/Xoay/Cân bằng góc nghiêng và tính toán Histogram RGB.
  - `Sources/ViewModels/EditorViewModel.swift`, `Sources/Views/EditorView.swift`, `Sources/Views/Components/*`: Tái thiết kế UI với `FloatingGlassMenuBar`, `HistogramOverlayView`, `ToneCurvePreviewView`, `PresetStripView`, `ColorMixerPanelView`, `CropControlsView` và nút nổi Liquid Glass.
  - `.github/workflows/build-ipa.yml`: Cấu hình runner `macos-15` tự động chọn `Xcode 26` (`iOS 26 SDK`) mới nhất để biên dịch Liquid Glass.
  - `Tests/PhotoEditorEngineTests.swift`: Bổ sung 5 Unit Test kiểm tra tương thích JSON, Cắt/Xoay, HSL/Color Grading, Phai màu phim và Histogram RGB.
  - `AGENTS.md`, `GEMINI.md`, `Sources/App/AppVersion.swift`, `project.yml`: Cập nhật chuẩn Liquid Glass và nâng phiên bản lên `v1.1.0` (`v1.1` - Build 2).
- Lệnh hoàn tác mẫu:

```bash
git revert a4754a572e5f68a1903442a0097b4273498ee761 3432d16bf76d075c892ec68bdcf63fdf295feff6 --no-edit
```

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
