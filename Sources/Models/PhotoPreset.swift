import Foundation

struct PhotoPreset: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var parameters: EditParameters
    var isBuiltIn: Bool

    init(
        id: UUID = UUID(),
        name: String,
        parameters: EditParameters,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.parameters = parameters
        self.isBuiltIn = isBuiltIn
    }

    static let builtInPresets: [PhotoPreset] = [
        PhotoPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "Gốc",
            parameters: .identity,
            isBuiltIn: true
        ),
        PhotoPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            name: "Phim ấm",
            parameters: EditParameters(
                exposure: 0.15,
                contrast: 0.12,
                highlights: -0.20,
                shadows: 0.25,
                warmth: 0.28,
                tint: 0.06,
                vibrance: 0.18,
                fade: 0.24,
                grain: 0.22,
                vignette: 0.20,
                colorGrading: ColorGradingParameters(
                    shadowHue: 195,
                    shadowSaturation: 0.20,
                    highlightHue: 42,
                    highlightSaturation: 0.24,
                    balance: 0.10
                )
            ),
            isBuiltIn: true
        ),
        PhotoPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            name: "Chân dung trong",
            parameters: EditParameters(
                exposure: 0.25,
                contrast: 0.08,
                highlights: -0.25,
                shadows: 0.30,
                whites: 0.12,
                warmth: 0.10,
                vibrance: 0.20,
                clarity: -0.06,
                sharpness: 0.22,
                noiseReduction: 0.18,
                hslMix: HSLColorMix(
                    orange: HSLAdjustment(hue: 0.04, saturation: -0.08, luminance: 0.18)
                )
            ),
            isBuiltIn: true
        ),
        PhotoPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000004")!,
            name: "Điện ảnh lạnh",
            parameters: EditParameters(
                contrast: 0.22,
                highlights: -0.32,
                shadows: 0.16,
                blacks: -0.14,
                warmth: -0.22,
                saturation: -0.10,
                clarity: 0.25,
                dehaze: 0.18,
                vignette: 0.28,
                colorGrading: ColorGradingParameters(
                    shadowHue: 205,
                    shadowSaturation: 0.35,
                    highlightHue: 36,
                    highlightSaturation: 0.26,
                    balance: -0.10
                )
            ),
            isBuiltIn: true
        ),
        PhotoPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000005")!,
            name: "Đen trắng sâu",
            parameters: EditParameters(
                contrast: 0.35,
                highlights: -0.25,
                shadows: 0.20,
                whites: 0.18,
                blacks: -0.22,
                saturation: -1.0,
                clarity: 0.32,
                grain: 0.28,
                vignette: 0.30
            ),
            isBuiltIn: true
        ),
        PhotoPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000006")!,
            name: "Hoàng hôn rực",
            parameters: EditParameters(
                exposure: 0.10,
                contrast: 0.18,
                highlights: -0.35,
                shadows: 0.28,
                warmth: 0.36,
                tint: 0.14,
                vibrance: 0.34,
                dehaze: 0.20,
                vignette: 0.18
            ),
            isBuiltIn: true
        )
    ]
}
