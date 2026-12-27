import Photos
import PhotosUI
import SwiftUI
import UIKit

struct PhotoLibraryGridView: View {
    @Bindable var browser: PhotoLibraryBrowser
    let activeTab: EditorTab
    @Binding var pickerSelection: PhotosPickerItem?
    let loadingAssetID: String?
    let onSelectAsset: (String) -> Void
    let onOpenReferenceAnalyzer: () -> Void
    let onOpenBackupSync: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            Group {
                switch browser.authorizationStatus {
                case .authorized, .limited:
                    authorizedContent
                case .denied, .restricted:
                    deniedAccessView
                case .notDetermined:
                    requestingAccessView
                @unknown default:
                    deniedAccessView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await browser.requestAccessAndFetchIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            browser.refreshAuthorizationAndReload()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Picker("Lọc ảnh", selection: Binding(
                    get: { browser.selectedFilter },
                    set: { browser.selectFilter($0) }
                )) {
                    ForEach(PhotoLibraryFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.segmented)

                PhotosPicker(selection: $pickerSelection, matching: .images) {
                    Label("Album", systemImage: "rectangle.stack")
                        .font(.caption.weight(.semibold))
                }
                .liquidGlassButton(prominent: false, tint: Color.accentColor)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Text(PhotoLibraryBrowser.filterSummaryText(count: browser.assets.count, filter: browser.selectedFilter))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                if activeTab == .filters {
                    Button(action: onOpenReferenceAnalyzer) {
                        Label("Từ ảnh mẫu", systemImage: "wand.and.rays")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)

                    Button(action: onOpenBackupSync) {
                        Label("Drive", systemImage: "icloud.and.arrow.down")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                } else {
                    Text("Chạm ảnh để chỉnh sửa")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Authorized Grid

    @ViewBuilder
    private var authorizedContent: some View {
        VStack(spacing: 0) {
            if browser.authorizationStatus == .limited {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(Color.accentColor)
                    Text("Đang hiện ảnh được cấp quyền giới hạn.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    PhotosPicker(selection: $pickerSelection, matching: .images) {
                        Text("Chọn thêm")
                            .font(.caption2.weight(.semibold))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.cardBackground)
            }

            if browser.isLoading && browser.assets.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    ProgressView("Đang tải ảnh từ máy...")
                    Spacer()
                }
            } else if browser.assets.isEmpty {
                emptyLibraryCard
            } else {
                GeometryReader { geometry in
                    let columnCount = PhotoLibraryBrowser.gridColumnsCount(for: geometry.size.width)
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: columnCount)

                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(browser.assets) { item in
                                LibraryThumbnailCell(
                                    item: item,
                                    browser: browser,
                                    isLoading: loadingAssetID == item.id
                                ) {
                                    onSelectAsset(item.id)
                                }
                            }
                        }
                        .padding(.bottom, 20)
                    }
                }
            }
        }
    }

    private var emptyLibraryCard: some View {
        VStack(spacing: 16) {
            Spacer()

            VStack(spacing: 14) {
                Image(systemName: browser.selectedFilter == .favorites ? "heart.slash" : "photo.on.rectangle.angled")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 76, height: 76)
                    .liquidGlassCircle()

                Text(browser.selectedFilter == .favorites ? "Chưa có ảnh yêu thích" : "Chưa có ảnh trong Thư viện")
                    .font(.headline)
                    .foregroundStyle(.primary)

                PhotosPicker(selection: $pickerSelection, matching: .images) {
                    Label("Chọn ảnh từ Thư viện", systemImage: "photo.on.rectangle.angled")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
            .background(AppTheme.cardSurface(cornerRadius: 24))
            .padding(.horizontal, 20)

            Spacer()
        }
    }

    private var deniedAccessView: some View {
        VStack(spacing: 16) {
            Spacer()

            VStack(spacing: 14) {
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 76, height: 76)
                    .liquidGlassCircle()

                Text("Chưa có quyền xem ảnh trong máy")
                    .font(.headline)
                    .multilineTextAlignment(.center)

                Text("Cho phép quyền Thư viện ảnh trong Cài đặt để hiện trực tiếp ảnh mới nhất ngay khi mở ứng dụng, hoặc chọn thủ công bằng nút bên dưới.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(settingsURL)
                    }
                } label: {
                    Label("Mở Cài đặt", systemImage: "gear")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)

                PhotosPicker(selection: $pickerSelection, matching: .images) {
                    Label("Chọn ảnh thủ công", systemImage: "photo.on.rectangle.angled")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: false, tint: Color.accentColor)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
            .background(AppTheme.cardSurface(cornerRadius: 24))
            .padding(.horizontal, 20)

            Spacer()
        }
    }

    private var requestingAccessView: some View {
        VStack(spacing: 14) {
            Spacer()
            ProgressView("Đang mở Thư viện ảnh...")
                .padding(20)
                .background(AppTheme.cardSurface(cornerRadius: 18))
            Spacer()
        }
    }
}

private struct LibraryThumbnailCell: View {
    let item: LibraryAssetItem
    let browser: PhotoLibraryBrowser
    let isLoading: Bool
    let onTap: () -> Void

    @State private var thumbnail: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    AppTheme.dialFill
                }
            }
            .overlay(alignment: .bottomLeading) {
                if item.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                        .padding(6)
                }
            }
            .overlay {
                if isLoading {
                    Color.black.opacity(0.35)
                        .overlay {
                            ProgressView()
                                .tint(.white)
                        }
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture {
                onTap()
            }
            .onAppear {
                guard thumbnail == nil else { return }
                requestID = browser.requestThumbnail(
                    for: item.id,
                    targetSize: CGSize(width: 280, height: 280)
                ) { image in
                    if let image {
                        self.thumbnail = image
                    }
                }
            }
            .onDisappear {
                browser.cancelThumbnailRequest(requestID)
                requestID = PHInvalidImageRequestID
            }
    }
}
