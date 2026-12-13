import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct FolderPickerView: UIViewControllerRepresentable {
    let onPicked: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPicked: (URL) -> Void

        init(onPicked: @escaping (URL) -> Void) {
            self.onPicked = onPicked
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onPicked(url)
        }
    }
}

struct PresetBackupSheetView: View {
    private enum FolderPickPurpose {
        case link
        case restore
    }

    @Environment(\.dismiss) private var dismiss

    @Bindable var viewModel: EditorViewModel

    @State private var showFolderPicker = false
    @State private var folderPickPurpose: FolderPickPurpose = .link
    @State private var showFileExporter = false
    @State private var showFileImporter = false
    @State private var exportDocument = PresetBackupDocument()
    @State private var feedbackMessage: String?
    @State private var feedbackIsError = false

    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if let feedbackMessage {
                        feedbackBanner(message: feedbackMessage, isError: feedbackIsError)
                    }

                    folderLinkCard
                    backupAndRestoreCard
                    manualFileCard
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .navigationTitle("Sao lưu & Đồng bộ Drive")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Đóng") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            viewModel.refreshBackupStatus()
        }
        .sheet(isPresented: $showFolderPicker) {
            FolderPickerView { url in
                handlePickedFolder(url)
            }
            .ignoresSafeArea()
        }
        .fileExporter(
            isPresented: $showFileExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "QuickPhotos-Presets-Backup"
        ) { result in
            switch result {
            case .success:
                setFeedback("Đã xuất tệp sao lưu Preset (.json).", isError: false)
            case .failure(let error):
                setFeedback(error.localizedDescription, isError: true)
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.json]
        ) { result in
            switch result {
            case .success(let url):
                do {
                    let merge = try viewModel.importPresetsFromJSONFile(url)
                    setFeedback(mergeMessage(merge), isError: false)
                } catch {
                    setFeedback(error.localizedDescription, isError: true)
                }
            case .failure(let error):
                setFeedback(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Cards

    private func feedbackBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                .foregroundStyle(isError ? .red : .green)
            Text(message)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var folderLinkCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Thư mục đồng bộ trên Drive", systemImage: "folder.badge.gearshape")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(viewModel.userPresets.count) preset")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            if viewModel.isBackupFolderLinked {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Đã liên kết: \(viewModel.backupFolderName ?? "Thư mục Drive")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                        if let date = viewModel.lastBackupDate {
                            Text("Đồng bộ gần nhất: \(dateFormatter.string(from: date))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
            } else {
                Text("Chọn hoặc tạo một thư mục trong iCloud Drive (qua ứng dụng Tệp) để lưu trữ an toàn các bộ lọc tự lưu. Dữ liệu vẫn còn nguyên nếu bạn xóa ứng dụng.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                Button {
                    folderPickPurpose = .link
                    showFolderPicker = true
                } label: {
                    Label(
                        viewModel.isBackupFolderLinked ? "Đổi thư mục Drive" : "Chọn / Tạo thư mục trên Drive",
                        systemImage: "folder.badge.plus"
                    )
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: !viewModel.isBackupFolderLinked, tint: Color.accentColor)

                if viewModel.isBackupFolderLinked {
                    Button(role: .destructive) {
                        viewModel.unlinkBackupFolder()
                        setFeedback("Đã gỡ liên kết thư mục Drive.", isError: false)
                    } label: {
                        Text("Gỡ")
                            .font(.subheadline.weight(.semibold))
                            .padding(.vertical, 6)
                    }
                    .liquidGlassButton(prominent: false, tint: .red)
                }
            }

            Divider()

            Toggle("Tạo thư mục con QuickPhotos-Presets", isOn: $viewModel.backupUseSubfolder)
                .font(.caption.weight(.medium))
                .tint(Color.accentColor)

            Toggle("Tự động sao lưu khi lưu hoặc xóa preset", isOn: $viewModel.autoBackupEnabled)
                .font(.caption.weight(.medium))
                .tint(Color.accentColor)
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var backupAndRestoreCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Sao lưu & Khôi phục", systemImage: "icloud.and.arrow.up")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Button {
                do {
                    try viewModel.backupPresetsToDrive()
                    setFeedback("Đã sao lưu \(viewModel.userPresets.count) bộ lọc lên thư mục Drive.", isError: false)
                } catch {
                    setFeedback(error.localizedDescription, isError: true)
                }
            } label: {
                Label("Sao lưu ngay lên thư mục Drive", systemImage: "icloud.and.arrow.up.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .liquidGlassButton(prominent: true, tint: Color.accentColor)
            .disabled(!viewModel.isBackupFolderLinked)

            Button {
                if viewModel.isBackupFolderLinked {
                    do {
                        let merge = try viewModel.restorePresetsFromLinkedDrive()
                        setFeedback(mergeMessage(merge), isError: false)
                    } catch {
                        setFeedback(error.localizedDescription, isError: true)
                    }
                } else {
                    folderPickPurpose = .restore
                    showFolderPicker = true
                }
            } label: {
                Label(
                    viewModel.isBackupFolderLinked
                        ? "Khôi phục / Đồng bộ từ thư mục Drive"
                        : "Chọn thư mục Drive đã lưu để khôi phục",
                    systemImage: "icloud.and.arrow.down"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .liquidGlassButton(prominent: false, tint: Color.accentColor)

            Text("Nếu vừa cài lại ứng dụng, hãy chọn lại thư mục trên iCloud Drive để tự động gộp bộ lọc mà không bị trùng lặp.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var manualFileCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Xuất / Nhập tệp thủ công (.json)", systemImage: "doc.text")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                Button {
                    do {
                        exportDocument = try viewModel.makeBackupDocument()
                        showFileExporter = true
                    } catch {
                        setFeedback(error.localizedDescription, isError: true)
                    }
                } label: {
                    Label("Xuất tệp", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: false, tint: Color.accentColor)

                Button {
                    showFileImporter = true
                } label: {
                    Label("Nhập tệp", systemImage: "square.and.arrow.down")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: false, tint: Color.accentColor)
            }
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    // MARK: - Helpers

    private func handlePickedFolder(_ url: URL) {
        switch folderPickPurpose {
        case .link:
            do {
                try viewModel.linkBackupFolder(url)
                setFeedback("Đã liên kết thư mục \"\(url.lastPathComponent)\".", isError: false)
            } catch {
                setFeedback(error.localizedDescription, isError: true)
            }
        case .restore:
            do {
                let merge = try viewModel.restorePresetsFromPickedDriveFolder(url)
                setFeedback(mergeMessage(merge), isError: false)
            } catch {
                setFeedback(error.localizedDescription, isError: true)
            }
        }
    }

    private func mergeMessage(_ merge: PresetMergeResult) -> String {
        if merge.importedCount == 0 {
            return "Tất cả bộ lọc trong bản sao lưu đã có sẵn trên máy (bỏ qua \(merge.skippedDuplicateCount) mục trùng)."
        }
        return "Đã khôi phục thêm \(merge.importedCount) bộ lọc (tổng cộng \(merge.totalUserPresets) preset tự lưu)."
    }

    private func setFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
    }
}
