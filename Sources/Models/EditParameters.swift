import Foundation

enum AdjustmentCategory: String, CaseIterable, Identifiable, Sendable {
    case light
    case color
    case detail

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light:
            return "Ánh sáng"
        case .color:
            return "Màu sắc"
        case .detail:
            return "Chi tiết"
        }
    }

    var symbolName: String {
        switch self {
        case .light:
            return "sun.max"
        case .color:
            return "paintpalette"
        case .detail:
            return "camera.aperture"
        }
    }
}

enum AdjustmentControl: String, CaseIterable, Identifiable, Sendable {
    case exposure
    case contrast
    case highlights
    case shadows
    case warmth
    case tint
    case vibrance
    case saturation
    case sharpness
    case vignette

    var id: String { rawValue }

    var category: AdjustmentCategory {
        switch self {
        case .exposure, .contrast, .highlights, .shadows:
            return .light
        case .warmth, .tint, .vibrance, .saturation:
            return .color
        case .sharpness, .vignette:
            return .detail
        }
    }

    var title: String {
        switch self {
        case .exposure:
            return "Phơi sáng"
        case .contrast:
            return "Tương phản"
        case .highlights:
            return "Vùng sáng"
        case .shadows:
            return "Vùng tối"
        case .warmth:
            return "Độ ấm"
        case .tint:
            return "Sắc thái"
        case .vibrance:
            return "Độ rực màu"
        case .saturation:
            return "Bão hòa"
        case .sharpness:
            return "Độ nét"
        case .vignette:
            return "Tối góc"
        }
    }

    var symbolName: String {
        switch self {
        case .exposure:
            return "plusminus.circle"
        case .contrast:
            return "circle.lefthalf.filled"
        case .highlights:
            return "sun.min"
        case .shadows:
            return "moon"
        case .warmth:
            return "thermometer.medium"
        case .tint:
            return "drop.halffull"
        case .vibrance:
            return "sparkles"
        case .saturation:
            return "circle.hexagongrid"
        case .sharpness:
            return "triangle"
        case .vignette:
            return "viewfinder"
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .exposure:
            return -2.0...2.0
        case .contrast, .highlights, .shadows, .warmth, .tint, .vibrance, .saturation:
            return -1.0...1.0
        case .sharpness, .vignette:
            return 0.0...1.0
        }
    }

    var defaultValue: Double {
        0.0
    }

    static func controls(in category: AdjustmentCategory) -> [AdjustmentControl] {
        allCases.filter { $0.category == category }
    }
}

struct EditParameters: Codable, Equatable, Sendable {
    var exposure: Double = 0.0
    var contrast: Double = 0.0
    var highlights: Double = 0.0
    var shadows: Double = 0.0
    var warmth: Double = 0.0
    var tint: Double = 0.0
    var vibrance: Double = 0.0
    var saturation: Double = 0.0
    var sharpness: Double = 0.0
    var vignette: Double = 0.0

    static let identity = EditParameters()

    var isIdentity: Bool {
        self == .identity
    }

    func value(for control: AdjustmentControl) -> Double {
        switch control {
        case .exposure: return exposure
        case .contrast: return contrast
        case .highlights: return highlights
        case .shadows: return shadows
        case .warmth: return warmth
        case .tint: return tint
        case .vibrance: return vibrance
        case .saturation: return saturation
        case .sharpness: return sharpness
        case .vignette: return vignette
        }
    }

    mutating func setValue(_ newValue: Double, for control: AdjustmentControl) {
        let range = control.range
        let clamped = min(max(newValue, range.lowerBound), range.upperBound)
        switch control {
        case .exposure: exposure = clamped
        case .contrast: contrast = clamped
        case .highlights: highlights = clamped
        case .shadows: shadows = clamped
        case .warmth: warmth = clamped
        case .tint: tint = clamped
        case .vibrance: vibrance = clamped
        case .saturation: saturation = clamped
        case .sharpness: sharpness = clamped
        case .vignette: vignette = clamped
        }
    }

    func interpolated(amount: Double) -> EditParameters {
        let t = min(max(amount, 0.0), 1.0)
        return EditParameters(
            exposure: exposure * t,
            contrast: contrast * t,
            highlights: highlights * t,
            shadows: shadows * t,
            warmth: warmth * t,
            tint: tint * t,
            vibrance: vibrance * t,
            saturation: saturation * t,
            sharpness: sharpness * t,
            vignette: vignette * t
        )
    }
}
