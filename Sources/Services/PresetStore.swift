import Foundation

struct PresetMergeResult: Equatable, Sendable {
    let importedCount: Int
    let skippedDuplicateCount: Int
    let totalUserPresets: Int
}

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

    func mergeUserPresets(_ incoming: [PhotoPreset]) -> PresetMergeResult {
        var existing = loadUserPresets()
        var imported = 0
        var skipped = 0

        for raw in incoming {
            var preset = raw
            preset.isBuiltIn = false
            preset.parameters.crop = .identity
            let trimmedName = preset.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedName.isEmpty {
                preset.name = "Preset nhập"
            } else {
                preset.name = trimmedName
            }

            let isDuplicate = existing.contains { current in
                if current.id == preset.id {
                    return true
                }
                let sameName = current.name.trimmingCharacters(in: .whitespacesAndNewlines) == preset.name
                return sameName && current.parameters == preset.parameters
            }

            if isDuplicate {
                skipped += 1
            } else {
                existing.append(preset)
                imported += 1
            }
        }

        if imported > 0 {
            persist(existing)
        }

        return PresetMergeResult(
            importedCount: imported,
            skippedDuplicateCount: skipped,
            totalUserPresets: existing.count
        )
    }

    private func persist(_ userPresets: [PhotoPreset]) {
        guard let data = try? JSONEncoder().encode(userPresets) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
