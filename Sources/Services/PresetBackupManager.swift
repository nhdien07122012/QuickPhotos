import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct PresetBackupArchive: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let appVersion: String
    let exportedAt: Date
    let presets: [PhotoPreset]
}

enum PresetBackupError: LocalizedError, Equatable {
    case noLinkedFolder
    case folderAccessDenied
    case backupFileNotFound
    case invalidBackupFormat
    case ioError(String)

    var errorDescription: String? {
        switch self {
        case .noLinkedFolder:
            return "Chưa liên kết thư mục đồng bộ trên iCloud Drive / Tệp."
        case .folderAccessDenied:
            return "Không có quyền truy cập thư mục đã chọn. Hãy chọn lại thư mục trên Drive."
        case .backupFileNotFound:
            return "Không tìm thấy tệp QuickPhotos-Presets-Backup.json trong thư mục này."
        case .invalidBackupFormat:
            return "Tệp sao lưu không đúng định dạng preset của QuickPhotos."
        case .ioError(let detail):
            return "Lỗi đọc/ghi dữ liệu sao lưu: \(detail)"
        }
    }
}

struct PresetBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

final class PresetBackupManager: @unchecked Sendable {
    static let shared = PresetBackupManager()

    static let backupFileName = "QuickPhotos-Presets-Backup.json"
    static let defaultSubfolderName = "QuickPhotos-Presets"

    private let bookmarkKey = "QuickPhotos.backupFolderBookmark"
    private let folderNameKey = "QuickPhotos.backupFolderName"
    private let useSubfolderKey = "QuickPhotos.backupUseSubfolder"
    private let autoBackupKey = "QuickPhotos.backupAutoEnabled"
    private let lastSyncKey = "QuickPhotos.backupLastSyncDate"

    var isFolderLinked: Bool {
        UserDefaults.standard.data(forKey: bookmarkKey) != nil
    }

    var linkedFolderName: String? {
        UserDefaults.standard.string(forKey: folderNameKey)
    }

    var useSubfolder: Bool {
        get {
            if UserDefaults.standard.object(forKey: useSubfolderKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: useSubfolderKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: useSubfolderKey)
        }
    }

    var autoBackupEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: autoBackupKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: autoBackupKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: autoBackupKey)
        }
    }

    var lastSyncDate: Date? {
        get {
            UserDefaults.standard.object(forKey: lastSyncKey) as? Date
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: lastSyncKey)
            } else {
                UserDefaults.standard.removeObject(forKey: lastSyncKey)
            }
        }
    }

    // MARK: - Pure encode / decode / file coordination (unit-testable)

    static func encodeArchive(presets: [PhotoPreset], appVersion: String = AppVersion.appVersion) throws -> Data {
        let cleaned = presets.map { item -> PhotoPreset in
            var copy = item
            copy.isBuiltIn = false
            copy.parameters.crop = .identity
            return copy
        }
        let archive = PresetBackupArchive(
            schemaVersion: 1,
            appVersion: appVersion,
            exportedAt: Date(),
            presets: cleaned
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    static func decodePresets(from data: Data) throws -> [PhotoPreset] {
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        if let archive = try? isoDecoder.decode(PresetBackupArchive.self, from: data) {
            return archive.presets
        }

        let defaultDecoder = JSONDecoder()
        if let archive = try? defaultDecoder.decode(PresetBackupArchive.self, from: data) {
            return archive.presets
        }

        if let rawPresets = try? defaultDecoder.decode([PhotoPreset].self, from: data) {
            return rawPresets
        }

        throw PresetBackupError.invalidBackupFormat
    }

    static func resolveBackupFileURL(in folderURL: URL, createSubfolder: Bool) -> URL {
        let targetDir: URL
        if createSubfolder && folderURL.lastPathComponent != defaultSubfolderName {
            targetDir = folderURL.appendingPathComponent(defaultSubfolderName, isDirectory: true)
        } else {
            targetDir = folderURL
        }
        return targetDir.appendingPathComponent(backupFileName, isDirectory: false)
    }

    static func writeArchive(presets: [PhotoPreset], toFolder folderURL: URL, createSubfolder: Bool) throws -> URL {
        let data = try encodeArchive(presets: presets)
        let targetFile = resolveBackupFileURL(in: folderURL, createSubfolder: createSubfolder)
        let parentDir = targetFile.deletingLastPathComponent()

        var coordinatorError: NSError?
        var writeError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: targetFile, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
            do {
                try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
                try data.write(to: coordinatedURL, options: .atomic)
            } catch {
                writeError = error
            }
        }

        if let coordinatorError {
            throw PresetBackupError.ioError(coordinatorError.localizedDescription)
        }
        if let writeError {
            throw PresetBackupError.ioError(writeError.localizedDescription)
        }
        return targetFile
    }

    static func readArchive(fromFolder folderURL: URL) throws -> [PhotoPreset] {
        let directFile = folderURL.appendingPathComponent(backupFileName, isDirectory: false)
        let subfolderFile = folderURL
            .appendingPathComponent(defaultSubfolderName, isDirectory: true)
            .appendingPathComponent(backupFileName, isDirectory: false)

        let fm = FileManager.default
        let candidateFile: URL
        if fm.fileExists(atPath: directFile.path) {
            candidateFile = directFile
        } else if fm.fileExists(atPath: subfolderFile.path) {
            candidateFile = subfolderFile
        } else {
            throw PresetBackupError.backupFileNotFound
        }

        var coordinatorError: NSError?
        var readData: Data?
        var readError: Error?

        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: candidateFile, options: [], error: &coordinatorError) { coordinatedURL in
            do {
                readData = try Data(contentsOf: coordinatedURL)
            } catch {
                readError = error
            }
        }

        if let coordinatorError {
            throw PresetBackupError.ioError(coordinatorError.localizedDescription)
        }
        if let readError {
            throw PresetBackupError.ioError(readError.localizedDescription)
        }
        guard let readData else {
            throw PresetBackupError.backupFileNotFound
        }
        return try decodePresets(from: readData)
    }

    // MARK: - Security-scoped bookmark management

    func linkFolder(_ folderURL: URL) throws {
        let accessed = folderURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let bookmarkData = try folderURL.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmarkData, forKey: bookmarkKey)
            UserDefaults.standard.set(folderURL.lastPathComponent, forKey: folderNameKey)
        } catch {
            throw PresetBackupError.ioError(error.localizedDescription)
        }
    }

    func unlinkFolder() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        UserDefaults.standard.removeObject(forKey: folderNameKey)
        UserDefaults.standard.removeObject(forKey: lastSyncKey)
    }

    func backupNow(presets: [PhotoPreset]) throws -> URL {
        let folderURL = try resolveLinkedFolder()
        let accessed = folderURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        let writtenURL = try Self.writeArchive(presets: presets, toFolder: folderURL, createSubfolder: useSubfolder)
        lastSyncDate = Date()
        return writtenURL
    }

    func restoreFromLinkedFolder() throws -> [PhotoPreset] {
        let folderURL = try resolveLinkedFolder()
        let accessed = folderURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        let restored = try Self.readArchive(fromFolder: folderURL)
        lastSyncDate = Date()
        return restored
    }

    func restoreFromPickedFolder(_ folderURL: URL, linkAfterRestore: Bool = true) throws -> [PhotoPreset] {
        let accessed = folderURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        let restored = try Self.readArchive(fromFolder: folderURL)
        if linkAfterRestore {
            try? linkFolder(folderURL)
        }
        lastSyncDate = Date()
        return restored
    }

    func makeBackupDocument(presets: [PhotoPreset]) throws -> PresetBackupDocument {
        let data = try Self.encodeArchive(presets: presets)
        return PresetBackupDocument(data: data)
    }

    func readPresets(fromPickedJSONFile fileURL: URL) throws -> [PhotoPreset] {
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }
        do {
            let data = try Data(contentsOf: fileURL)
            return try Self.decodePresets(from: data)
        } catch let error as PresetBackupError {
            throw error
        } catch {
            throw PresetBackupError.ioError(error.localizedDescription)
        }
    }

    private func resolveLinkedFolder() throws -> URL {
        guard let bookmarkData = UserDefaults.standard.data(forKey: bookmarkKey) else {
            throw PresetBackupError.noLinkedFolder
        }
        var isStale = false
        do {
            let resolvedURL = try URL(
                resolvingBookmarkData: bookmarkData,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale {
                try? linkFolder(resolvedURL)
            }
            return resolvedURL
        } catch {
            throw PresetBackupError.folderAccessDenied
        }
    }
}
