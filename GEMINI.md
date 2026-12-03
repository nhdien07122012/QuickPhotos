# Project Standard Rules & AI Agent Instructions (QuickPhotos)

Tài liệu này được đồng bộ hoàn toàn với `AGENTS.md` để AI Agent tự động tuân thủ khi làm việc trong dự án Native iOS **QuickPhotos**.

## 1. QUY TẮC BẢO TOÀN PHẠM VI & XÁC NHẬN KHI CÓ ẢNH HƯỞNG LIÊN ĐỚI (BẮT BUỘC SỐ 1)

1. **Giữ nguyên 100% các chức năng không được đề cập:** Chỉ can thiệp đúng phạm vi được yêu cầu; tuyệt đối không tự ý refactor, đổi tên hàm hay làm thay đổi hành vi của các phần khác.
2. **Bắt buộc dừng lại hỏi ý kiến trước khi làm nếu có tác động liên đới:** Giải thích rõ nguy cơ và xin ý kiến người dùng trước khi sửa mã nguồn.
3. **Kiểm tra hồi quy (No Regression):** Không xóa bỏ hay sửa đổi các hàm tiện ích dùng chung mà các thành phần khác đang phụ thuộc.

## 2. QUY TẮC NHẬT KÝ THAY ĐỔI (`CHANGELOG.md` & Rollback)

- Mọi thay đổi đều phải cập nhật một mục mới lên đầu `CHANGELOG.md` trước khi commit, gồm đủ: Version & Build Number, Commit SHA, GitHub Actions Run `#<run_id>`, mục tiêu tóm tắt, chi tiết kỹ thuật các file đã sửa, và lệnh hoàn tác mẫu `git revert <commit_sha> --no-edit`.
- Khi cập nhật bổ sung Commit SHA / CI Run ID sau khi push, thêm `[skip ci]` vào commit message tài liệu.

## 3. QUY TẮC PHIÊN BẢN GIAO DIỆN (UI Versioning)

- Thay đổi lớn: tăng minor version hiển thị trên UI (`v1.0` -> `v1.1`).
- Vá lỗi nhỏ: giữ nguyên UI version, chỉ tăng `BUILD_NUMBER`.

## 4. QUY TẮC ĐỒNG BỘ BUILD NATIVE iOS & TERMINAL

- Chạy `node scripts/bump-build.mjs` trước khi commit thay đổi tính năng/sửa lỗi để tăng `BUILD_NUMBER` trong `Sources/App/AppVersion.swift` và đồng bộ `MARKETING_VERSION` + `CURRENT_PROJECT_VERSION` trong `project.yml`.
- Khi chạy script phức tạp trên PowerShell, tạo file script tạm thời rồi xóa bỏ sau khi chạy.

## 5. QUY TẮC LIQUID GLASS / FLAT UI & SF SYMBOLS (BẮT BUỘC - KHÔNG DÙNG EMOJI)

- Tuyệt đối KHÔNG dùng emoji ở bất kỳ thành phần UI, thông báo, modal hay tiêu đề nào.
- Sử dụng 100% SF Symbols vector phẳng chuẩn Apple, giao diện Liquid Glass iOS 26+ (fallback tối giản cho iOS 18–25), hoàn toàn Tiếng Việt, nhãn chữ và biểu tượng tách biệt rõ ràng.

## 6. CHECKLIST TRƯỚC KHI HOÀN THÀNH

- Bảo toàn phạm vi 100%, không emoji, kiểm tra cú pháp & Unit Test, chạy `bump-build.mjs`, cập nhật `CHANGELOG.md`, push sạch lên GitHub và xác minh CI `.github/workflows/build-ipa.yml` thành công.
