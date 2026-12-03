import Foundation

final class PresetStore {
    static let shared = PresetStore()

    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.fileURL = docs.appendingPathComponent("QuickPhotosPresets.json")
        }
    }

    func loadAllPresets() -> [PhotoPreset] {
        let userPresets = loadUserPresets()
        return PhotoPreset.builtInPresets + userPresets
    }

    func loadUserPresets() -> [PhotoPreset] {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([PhotoPreset].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveUserPreset(name: String, parameters: EditParameters) -> PhotoPreset {
        var cleaned = parameters
        cleaned.crop = .identity
        let newPreset = PhotoPreset(name: name, parameters: cleaned, isBuiltIn: false)
        var userPresets = loadUserPresets()
        userPresets.insert(newPreset, at: 0)
        persist(userPresets)
        return newPreset
    }

    func deleteUserPreset(id: UUID) {
        var userPresets = loadUserPresets()
        userPresets.removeAll { $0.id == id }
        persist(userPresets)
    }

    private func persist(_ userPresets: [PhotoPreset]) {
        guard let data = try? JSONEncoder().encode(userPresets) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
