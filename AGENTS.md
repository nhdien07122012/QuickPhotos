# Project Standard Rules & AI Agent Instructions (QuickPhotos)

Tài liệu này là bộ quy chuẩn kỷ luật bắt buộc dành cho mọi AI Agent và Developer khi làm việc trên dự án Native iOS **QuickPhotos**. Mọi hành động chỉnh sửa mã nguồn, cấu trúc dữ liệu hoặc giao diện đều phải tuân thủ nghiêm ngặt các điều khoản dưới đây:

## 1. QUY TẮC BẢO TOÀN PHẠM VI & XÁC NHẬN KHI CÓ ẢNH HƯỞNG LIÊN ĐỚI (Scope Preservation & Impact Confirmation - BẮT BUỘC SỐ 1)

> **ĐIỀU KHOẢN BẤT DI BẤT DỊCH:**

1. **Giữ nguyên 100% các chức năng không được đề cập:**
   - Mỗi khi người dùng yêu cầu thêm mới, sửa lỗi hoặc thay đổi một tính năng/giao diện cụ thể: AI CHỈ ĐƯỢC PHÉP can thiệp đúng vào phạm vi được yêu cầu.
   - Mọi tính năng, màn hình, cấu trúc dữ liệu, luồng tính toán khác KHÔNG được đề cập trong yêu cầu BẮT BUỘC PHẢI GIỮ NGUYÊN HOÀN TOÀN. Tuyệt đối không tự ý tái cấu trúc (refactor), xóa bỏ, đổi tên hàm hay thay đổi cách hoạt động vốn có của các phần khác.
2. **Bắt buộc dừng lại hỏi ý kiến trước khi làm nếu có tác động liên đới:**
   - Nếu việc thực hiện yêu cầu bắt buộc phải sửa đổi, can thiệp hoặc có nguy cơ làm ảnh hưởng/lỗi bất kỳ chức năng liên quan nào khác: AI PHẢI DỪNG LẠI NGAY LẬP TỨC, GIẢI THÍCH RÕ NGUY CƠ VÀ XIN Ý KIẾN NGƯỜI DÙNG trước khi viết code.
   - Chỉ được phép tiến hành khi người dùng đã xem xét và đồng ý với phương án tác động liên đới đó.
3. **Kiểm tra hồi quy (No Regression):**
   - Tuyệt đối không xóa bỏ hay sửa đổi các hàm tiện ích dùng chung (engine xử lý ảnh, bảo toàn metadata, theme, navigation...) mà các màn hình hoặc luồng xử lý khác đang sử dụng.

## 2. QUY TẮC NHẬT KÝ THAY ĐỔI (Changelog & Rollback Rule)

- Mọi lần thay đổi (dù lớn hay nhỏ), BẮT BUỘC phải cập nhật một mục phiên bản mới lên đầu file `CHANGELOG.md` trước khi commit.
- Mỗi bản ghi trong `CHANGELOG.md` phải có đầy đủ:
  - Số hiệu Phiên bản (Version) & Mã bản dựng (Build Number).
  - Commit SHA.
  - GitHub Actions Run (`#<run_id>` kèm trạng thái).
  - Mục tiêu thay đổi tóm tắt.
  - Chi tiết kỹ thuật các file đã chỉnh sửa.
  - Lệnh hoàn tác mẫu (`git revert <commit_sha> --no-edit`) để người dùng có thể rollback lập tức khi cần.
- Khi cập nhật bổ sung Commit SHA hoặc CI Run ID sau khi push code thành công, thêm `[skip ci]` vào cuối commit message tài liệu (ví dụ `docs: record verified CI run for Build 1 [skip ci]`) để tránh kích hoạt lại CI dư thừa.

## 3. QUY TẮC PHIÊN BẢN GIAO DIỆN (UI Versioning Rule)

- **Khi có thay đổi lớn** (thêm tính năng mới, thay đổi luồng nghiệp vụ quan trọng hoặc cập nhật layout lớn): Tăng minor version hiển thị trên UI (ví dụ nhãn phiên bản trên thanh điều hướng `v1.0` -> `v1.1`).
- **Khi là bản vá lỗi nhỏ / tinh chỉnh giao diện nhỏ:** Giữ nguyên UI version tag, chỉ tăng `BUILD_NUMBER` trong `Sources/App/AppVersion.swift` và `CURRENT_PROJECT_VERSION` trong `project.yml`, đồng thời ghi chú rõ trong `CHANGELOG.md`.

## 4. QUY TẮC ĐỒNG BỘ CẤU HÌNH NATIVE iOS & MÔI TRƯỜNG THỰC THI

1. **Tự động tăng Build Number & đồng bộ `project.yml`:**
   - Khi hoàn tất tính năng hoặc sửa lỗi, BẮT BUỘC chạy `node scripts/bump-build.mjs` để tăng `BUILD_NUMBER` trong `Sources/App/AppVersion.swift` và đồng bộ `CURRENT_PROJECT_VERSION` + `MARKETING_VERSION` trong `project.yml` (nguồn sinh `.xcodeproj` cho XcodeGen trên CI).
2. **An toàn môi trường thực thi (PowerShell / Terminal):**
   - Khi chạy các script phức tạp hoặc có chuỗi ký tự đặc biệt trên terminal, ưu tiên tạo script tạm thời (`.mjs` hoặc `.py`), thực thi rồi xóa bỏ để tránh lỗi cú pháp escape chuỗi.

## 5. QUY TẮC THIẾT KẾ GIAO DIỆN LIQUID GLASS / PHẲNG & HỆ THỐNG ICON SF SYMBOLS (BẮT BUỘC - KHÔNG DÙNG EMOJI)

- **Tuyệt đối KHÔNG sử dụng icon emoji** trong bất kỳ thành phần giao diện, nút bấm, menu, thanh công cụ, action sheet, tiêu đề modal, thông báo toast/alert, nhãn lựa chọn, hay tiêu đề kỹ thuật nào của ứng dụng.
- Bắt buộc sử dụng **SF Symbols** vector phẳng chính thức của Apple cho toàn bộ giao diện Native SwiftUI.
- **Phong cách thiết kế:** Giao diện **Liquid Glass chuẩn iOS 26+** (có fallback `.ultraThinMaterial` phẳng tối giản cho iOS 18–25), hiện đại, tinh tế; nhãn chữ (hoàn toàn Tiếng Việt) và biểu tượng phải tách biệt rõ ràng, không ghép emoji vào chuỗi văn bản.
- **Quy tắc vĩnh viễn:** Mọi tính năng phát triển trong tương lai đều phải tuân thủ nguyên tắc này mà không cần hỏi lại người dùng.

## 6. CHECKLIST BẮT BUỘC TRƯỚC KHI BÁO CÁO HOÀN THÀNH

Trước khi thông báo hoàn tất nhiệm vụ cho người dùng, AI phải tự kiểm tra:
- Bảo toàn phạm vi: Tất cả chức năng ngoài yêu cầu đều nguyên vẹn 100%, không bị ảnh hưởng ngoài ý muốn.
- Nếu có ảnh hưởng liên đới: Đã hỏi ý kiến và được người dùng đồng ý trước khi can thiệp.
- Flat UI & SF Symbols: Tuyệt đối không dùng emoji, 100% sử dụng SF Symbols chuẩn.
- Đã kiểm tra cú pháp, các Unit Test liên quan, đảm bảo không gây crash ứng dụng.
- Đã tăng Build Number và đồng bộ `Sources/App/AppVersion.swift` + `project.yml` qua `node scripts/bump-build.mjs`.
- Đã ghi đầy đủ nhật ký kỹ thuật vào `CHANGELOG.md`.
- Đã commit, push mã nguồn sạch sẽ lên Git remote và xác minh workflow `.github/workflows/build-ipa.yml` thành công.
