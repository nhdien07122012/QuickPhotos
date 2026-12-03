import PhotosUI
import SwiftUI

struct EditorView: View {
    @State private var viewModel = EditorViewModel()
    @State private var selectedItem: PhotosPickerItem?
    @State private var showVersionSheet = false
    @State private var showExportOptions = false

    var body: some View {
        VStack(spacing: 0) {
            topToolbar

            Divider()
                .overlay(Color(white: 0.16))

            if viewModel.hasImage {
                editorBody
            } else {
                emptyStateView
            }
        }
        .background(Color(white: 0.05).ignoresSafeArea())
        .overlay(alignment: .top) {
            if let banner = viewModel.statusBanner {
                bannerView(banner)
                    .padding(.top, 56)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: viewModel.statusBanner)
        .onChange(of: selectedItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    viewModel.loadImage(from: data)
                }
            }
        }
        .sheet(isPresented: $showVersionSheet) {
            versionInfoSheet
        }
        .confirmationDialog("Tùy chọn xuất ảnh", isPresented: $showExportOptions, titleVisibility: .visible) {
            ForEach(ExportFormat.allCases) { format in
                Button(format.title) {
                    viewModel.exportFormat = format
                    viewModel.saveEditedPhoto()
                }
            }
            Button("Hủy", role: .cancel) {}
        }
    }

    private var topToolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Text("QuickPhotos")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)

                Button {
                    showVersionSheet = true
                } label: {
                    Text(AppVersion.uiVersion)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color(white: 0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Spacer()

            if viewModel.hasImage {
                Button {
                    viewModel.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 16, weight: .medium))
                }
                .disabled(!viewModel.canUndo)
                .accessibilityLabel("Hoàn tác")

                Button {
                    viewModel.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 16, weight: .medium))
                }
                .disabled(!viewModel.canRedo)
                .accessibilityLabel("Làm lại")

                Button {
                    viewModel.applyAutoEnhance()
                } label: {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 16, weight: .medium))
                }
                .accessibilityLabel("Tự động cân bằng")

                Button {
                    viewModel.resetAll()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 16, weight: .medium))
                }
                .disabled(viewModel.parameters.isIdentity)
                .accessibilityLabel("Đặt lại tất cả")
            }

            PhotosPicker(selection: $selectedItem, matching: .images) {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 16, weight: .medium))
            }
            .accessibilityLabel("Chọn ảnh")

            if viewModel.hasImage {
                Button {
                    showExportOptions = true
                } label: {
                    if viewModel.isExporting {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Lưu", systemImage: "square.and.arrow.down")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(viewModel.isExporting)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(white: 0.08))
    }

    private var editorBody: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                ZoomableImageCanvas(
                    image: viewModel.displayedUIImage,
                    isLoading: viewModel.isLoadingPhoto,
                    isComparingOriginal: $viewModel.isComparingOriginal
                )
                .frame(height: geometry.size.height * 0.6)

                HStack(spacing: 6) {
                    Image(systemName: "hand.tap")
                        .font(.caption2)
                    Text("Nhấn giữ ảnh để so sánh gốc, chạm đúp thanh trượt để đặt lại")
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Color(white: 0.07))

                Divider()
                    .overlay(Color(white: 0.16))

                categoryBar

                Divider()
                    .overlay(Color(white: 0.14))

                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(AdjustmentControl.controls(in: viewModel.selectedCategory)) { control in
                            AdjustmentSliderRow(
                                control: control,
                                value: viewModel.parameters.value(for: control),
                                onEditingChanged: { editing in
                                    if editing {
                                        viewModel.beginSliderEditing()
                                    } else {
                                        viewModel.endSliderEditing()
                                    }
                                },
                                onValueChanged: { newValue in
                                    viewModel.updateParameter(newValue, for: control)
                                },
                                onReset: {
                                    viewModel.resetSingle(control)
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .background(Color(white: 0.07))
            }
        }
    }

    private var categoryBar: some View {
        HStack(spacing: 8) {
            ForEach(AdjustmentCategory.allCases) { category in
                let isSelected = viewModel.selectedCategory == category
                Button {
                    viewModel.selectedCategory = category
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: category.symbolName)
                            .font(.system(size: 13, weight: .semibold))
                        Text(category.title)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(isSelected ? Color(white: 0.18) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(white: 0.08))
    }

    private var emptyStateView: some View {
        VStack(spacing: 18) {
            Spacer()

            Image(systemName: "photo.stack")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(Color.accentColor)

            VStack(spacing: 6) {
                Text("Chỉnh ảnh nhanh trên iPhone")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)

                Text("Chọn một bức ảnh từ Thư viện để điều chỉnh ánh sáng, màu sắc và chi tiết với độ mượt cao.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            PhotosPicker(selection: $selectedItem, matching: .images) {
                Label("Chọn ảnh từ Thư viện", systemImage: "photo.on.rectangle.angled")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)

            Spacer()

            Text(AppVersion.fullVersion)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func bannerView(_ banner: StatusBanner) -> some View {
        HStack(spacing: 8) {
            Image(systemName: banner.style.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(bannerColor(for: banner.style))

            Text(banner.message)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(white: 0.14))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color(white: 0.24), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func bannerColor(for style: StatusBanner.Style) -> Color {
        switch style {
        case .success:
            return .green
        case .error:
            return .red
        case .info:
            return Color.accentColor
        }
    }

    private var versionInfoSheet: some View {
        NavigationStack {
            List {
                Section("Thông tin ứng dụng") {
                    LabeledContent("Tên ứng dụng", value: "QuickPhotos")
                    LabeledContent("Phiên bản", value: AppVersion.fullVersion)
                    LabeledContent("Mã bản dựng", value: "\(AppVersion.buildNumber)")
                    LabeledContent("Thời điểm đóng gói", value: AppVersion.buildDate)
                }
                Section("Nền tảng xử lý") {
                    LabeledContent("Bộ máy ảnh", value: "Core Image + Metal")
                    LabeledContent("Hỗ trợ định dạng", value: "HEIC, JPEG")
                }
            }
            .navigationTitle("Phiên bản")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") {
                        showVersionSheet = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
