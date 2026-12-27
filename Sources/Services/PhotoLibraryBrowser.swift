import Foundation
import Observation
import Photos
import UIKit

enum PhotoLibraryFilter: String, CaseIterable, Identifiable, Sendable {
    case recent
    case favorites

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recent: return "Gần đây"
        case .favorites: return "Yêu thích"
        }
    }

    var symbolName: String {
        switch self {
        case .recent: return "photo.on.rectangle"
        case .favorites: return "heart.fill"
        }
    }
}

struct LibraryAssetItem: Identifiable, Hashable, Sendable {
    let id: String
    let isFavorite: Bool
    let pixelWidth: Int
    let pixelHeight: Int
    let creationDate: Date?
}

private final class DataContinuationGuard: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false
    private let continuation: CheckedContinuation<Data?, Never>

    init(_ continuation: CheckedContinuation<Data?, Never>) {
        self.continuation = continuation
    }

    func resume(with data: Data?) {
        lock.lock()
        guard !resumed else {
            lock.unlock()
            return
        }
        resumed = true
        lock.unlock()
        continuation.resume(returning: data)
    }
}

@MainActor
@Observable
final class PhotoLibraryBrowser: NSObject, PHPhotoLibraryChangeObserver {
    var authorizationStatus: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    var selectedFilter: PhotoLibraryFilter = .recent
    var assets: [LibraryAssetItem] = []
    var isLoading = false

    @ObservationIgnored
    private var assetLookup: [String: PHAsset] = [:]
    @ObservationIgnored
    private let imageManager = PHCachingImageManager()
    @ObservationIgnored
    private var isRegisteredObserver = false

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    nonisolated static func gridColumnsCount(for width: CGFloat) -> Int {
        width >= 600 ? 4 : 3
    }

    nonisolated static func filterSummaryText(count: Int, filter: PhotoLibraryFilter) -> String {
        switch filter {
        case .recent:
            return "\(count) ảnh gần đây"
        case .favorites:
            return "\(count) ảnh yêu thích"
        }
    }

    func requestAccessAndFetchIfNeeded() async {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        authorizationStatus = current

        if current == .notDetermined {
            let updated = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            authorizationStatus = updated
        }

        if authorizationStatus == .authorized || authorizationStatus == .limited {
            registerObserverIfNeeded()
            if assets.isEmpty {
                reloadAssets()
            }
        }
    }

    func refreshAuthorizationAndReload() {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if authorizationStatus == .authorized || authorizationStatus == .limited {
            registerObserverIfNeeded()
            reloadAssets()
        }
    }

    func selectFilter(_ filter: PhotoLibraryFilter) {
        guard selectedFilter != filter else { return }
        selectedFilter = filter
        if authorizationStatus == .authorized || authorizationStatus == .limited {
            reloadAssets()
        }
    }

    func reloadAssets() {
        guard authorizationStatus == .authorized || authorizationStatus == .limited else {
            assets = []
            assetLookup = [:]
            return
        }

        isLoading = true
        let filter = selectedFilter

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 300
        if filter == .favorites {
            options.predicate = NSPredicate(format: "isFavorite == YES")
        }

        let fetched = PHAsset.fetchAssets(with: .image, options: options)
        var items: [LibraryAssetItem] = []
        items.reserveCapacity(fetched.count)
        var lookup: [String: PHAsset] = [:]
        lookup.reserveCapacity(fetched.count)

        fetched.enumerateObjects { asset, _, _ in
            items.append(
                LibraryAssetItem(
                    id: asset.localIdentifier,
                    isFavorite: asset.isFavorite,
                    pixelWidth: asset.pixelWidth,
                    pixelHeight: asset.pixelHeight,
                    creationDate: asset.creationDate
                )
            )
            lookup[asset.localIdentifier] = asset
        }

        self.assets = items
        self.assetLookup = lookup
        self.isLoading = false
    }

    func requestThumbnail(
        for assetID: String,
        targetSize: CGSize,
        completion: @escaping @MainActor (UIImage?) -> Void
    ) -> PHImageRequestID {
        guard let asset = assetLookup[assetID] else {
            completion(nil)
            return PHInvalidImageRequestID
        }

        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        options.isSynchronous = false

        return imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            Task { @MainActor in
                completion(image)
            }
        }
    }

    func cancelThumbnailRequest(_ requestID: PHImageRequestID) {
        guard requestID != PHInvalidImageRequestID else { return }
        imageManager.cancelImageRequest(requestID)
    }

    func loadFullImageData(for assetID: String) async -> Data? {
        guard let asset = assetLookup[assetID] else { return nil }

        let options = PHImageRequestOptions()
        options.version = .current
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.isSynchronous = false

        return await withCheckedContinuation { continuation in
            let guardBox = DataContinuationGuard(continuation)
            PHImageManager.default().requestImageDataAndOrientation(
                for: asset,
                options: options
            ) { data, _, _, info in
                if let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool, isDegraded {
                    return
                }
                guardBox.resume(with: data)
            }
        }
    }

    private func registerObserverIfNeeded() {
        guard !isRegisteredObserver else { return }
        PHPhotoLibrary.shared().register(self)
        isRegisteredObserver = true
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in
            self.reloadAssets()
        }
    }
}
