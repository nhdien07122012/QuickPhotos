import Foundation
import SwiftUI

enum EditorTab: String, CaseIterable, Identifiable, Sendable {
    case adjust
    case filters
    case advanced
    case background
    case crop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .adjust:
            return "Điều chỉnh"
        case .filters:
            return "Bộ lọc"
        case .advanced:
            return "Nâng cao"
        case .background:
            return "Nền ảnh"
        case .crop:
            return "Cắt xén"
        }
    }

    var headerTitle: String {
        title.uppercased()
    }

    var symbolName: String {
        switch self {
        case .adjust:
            return "dial.medium"
        case .filters:
            return "camera.filters"
        case .advanced:
            return "swatchpalette"
        case .background:
            return "person.and.background.dotted"
        case .crop:
            return "crop.rotate"
        }
    }
}

enum AdjustmentCategory: String, CaseIterable, Identifiable, Sendable {
    case light
    case color
    case effects
    case detail

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light:
            return "Ánh sáng"
        case .color:
            return "Màu sắc"
        case .effects:
            return "Hiệu ứng"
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
        case .effects:
            return "camera.filters"
        case .detail:
            return "camera.aperture"
        }
    }
}

enum AdjustmentControl: String, CaseIterable, Identifiable, Sendable {
    case exposure
    case brilliance
    case highlights
    case shadows
    case contrast
    case brightness
    case whites
    case blacks
    case curveShadows
    case curveMidtones
    case curveHighlights

    case saturation
    case vibrance
    case warmth
    case tint

    case clarity
    case dehaze
    case fade
    case grain
    case vignette

    case sharpness
    case definition
    case noiseReduction

    var id: String { rawValue }

    var category: AdjustmentCategory {
        switch self {
        case .exposure, .brilliance, .contrast, .brightness, .highlights, .shadows, .whites, .blacks,
             .curveShadows, .curveMidtones, .curveHighlights:
            return .light
        case .warmth, .tint, .vibrance, .saturation:
            return .color
        case .clarity, .dehaze, .fade, .grain, .vignette:
            return .effects
        case .sharpness, .definition, .noiseReduction:
            return .detail
        }
    }

    var title: String {
        switch self {
        case .exposure: return "Phơi sáng"
        case .brilliance: return "Độ chói"
        case .highlights: return "Vùng sáng"
        case .shadows: return "Vùng tối"
        case .contrast: return "Tương phản"
        case .brightness: return "Độ sáng"
        case .whites: return "Điểm trắng"
        case .blacks: return "Điểm đen"
        case .curveShadows: return "Đường cong tối"
        case .curveMidtones: return "Đường cong giữa"
        case .curveHighlights: return "Đường cong sáng"
        case .saturation: return "Độ bão hòa"
        case .vibrance: return "Độ tươi"
        case .warmth: return "Độ ấm"
        case .tint: return "Tông màu"
        case .clarity: return "Độ rõ nét"
        case .dehaze: return "Khử sương mù"
        case .fade: return "Phai màu phim"
        case .grain: return "Hạt phim"
        case .vignette: return "Độ sáng viền"
        case .sharpness: return "Độ sắc nét"
        case .definition: return "Độ nét"
        case .noiseReduction: return "Khử nhiễu"
        }
    }

    var symbolName: String {
        switch self {
        case .exposure: return "plusminus.circle"
        case .brilliance: return "sun.max.circle"
        case .highlights: return "sun.min"
        case .shadows: return "moon"
        case .contrast: return "circle.lefthalf.filled"
        case .brightness: return "sun.max"
        case .whites: return "circle.fill"
        case .blacks: return "circle.bottomhalf.filled"
        case .curveShadows: return "point.bottomleft.forward.to.point.topright.scurvepath"
        case .curveMidtones: return "waveform.path"
        case .curveHighlights: return "sun.max.fill"
        case .saturation: return "circle.hexagongrid"
        case .vibrance: return "sparkles"
        case .warmth: return "thermometer.medium"
        case .tint: return "drop.halffull"
        case .clarity: return "diamond"
        case .dehaze: return "cloud.sun"
        case .fade: return "aqi.medium"
        case .grain: return "circle.dotted"
        case .vignette: return "circle.dashed"
        case .sharpness: return "triangle"
        case .definition: return "viewfinder.circle"
        case .noiseReduction: return "waveform.badge.minus"
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .exposure:
            return -2.0...2.0
        case .brilliance, .contrast, .brightness, .highlights, .shadows, .whites, .blacks,
             .curveShadows, .curveMidtones, .curveHighlights,
             .warmth, .tint, .vibrance, .saturation,
             .clarity, .dehaze, .vignette:
            return -1.0...1.0
        case .fade, .grain, .sharpness, .definition, .noiseReduction:
            return 0.0...1.0
        }
    }

    var defaultValue: Double {
        0.0
    }

    /// 15 công cụ điều chỉnh cơ bản kiểu ứng dụng Ảnh mặc định trên iPhone.
    static let basicControls: [AdjustmentControl] = [
        .exposure,
        .brilliance,
        .highlights,
        .shadows,
        .contrast,
        .brightness,
        .blacks,
        .saturation,
        .vibrance,
        .warmth,
        .tint,
        .sharpness,
        .definition,
        .noiseReduction,
        .vignette
    ]

    static let advancedToneControls: [AdjustmentControl] = [
        .whites,
        .curveShadows,
        .curveMidtones,
        .curveHighlights
    ]

    static let advancedEffectControls: [AdjustmentControl] = [
        .clarity,
        .dehaze,
        .fade,
        .grain
    ]

    static func controls(in category: AdjustmentCategory) -> [AdjustmentControl] {
        allCases.filter { $0.category == category }
    }
}

enum HSLColorChannel: String, CaseIterable, Identifiable, Codable, Sendable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple

    var id: String { rawValue }

    var title: String {
        switch self {
        case .red: return "Đỏ"
        case .orange: return "Cam"
        case .yellow: return "Vàng"
        case .green: return "Lục"
        case .blue: return "Lam"
        case .purple: return "Tím"
        }
    }

    /// Tâm màu theo độ (0-360) trong không gian HSV.
    var centerHueDegrees: Double {
        switch self {
        case .red: return 0.0
        case .orange: return 30.0
        case .yellow: return 60.0
        case .green: return 120.0
        case .blue: return 225.0
        case .purple: return 285.0
        }
    }

    var displayColor: Color {
        switch self {
        case .red: return Color(red: 0.96, green: 0.28, blue: 0.28)
        case .orange: return Color(red: 0.98, green: 0.56, blue: 0.18)
        case .yellow: return Color(red: 0.96, green: 0.82, blue: 0.22)
        case .green: return Color(red: 0.24, green: 0.80, blue: 0.42)
        case .blue: return Color(red: 0.20, green: 0.56, blue: 0.98)
        case .purple: return Color(red: 0.68, green: 0.36, blue: 0.96)
        }
    }
}

struct HSLAdjustment: Codable, Equatable, Hashable, Sendable {
    var hue: Double = 0.0
    var saturation: Double = 0.0
    var luminance: Double = 0.0

    static let identity = HSLAdjustment()

    var isIdentity: Bool {
        abs(hue) < 0.0001 && abs(saturation) < 0.0001 && abs(luminance) < 0.0001
    }

    func interpolated(amount: Double) -> HSLAdjustment {
        HSLAdjustment(
            hue: hue * amount,
            saturation: saturation * amount,
            luminance: luminance * amount
        )
    }
}

struct HSLColorMix: Codable, Equatable, Hashable, Sendable {
    var red: HSLAdjustment = .identity
    var orange: HSLAdjustment = .identity
    var yellow: HSLAdjustment = .identity
    var green: HSLAdjustment = .identity
    var blue: HSLAdjustment = .identity
    var purple: HSLAdjustment = .identity

    static let identity = HSLColorMix()

    var isIdentity: Bool {
        red.isIdentity && orange.isIdentity && yellow.isIdentity &&
        green.isIdentity && blue.isIdentity && purple.isIdentity
    }

    subscript(channel: HSLColorChannel) -> HSLAdjustment {
        get {
            switch channel {
            case .red: return red
            case .orange: return orange
            case .yellow: return yellow
            case .green: return green
            case .blue: return blue
            case .purple: return purple
            }
        }
        set {
            let clamped = HSLAdjustment(
                hue: min(max(newValue.hue, -1.0), 1.0),
                saturation: min(max(newValue.saturation, -1.0), 1.0),
                luminance: min(max(newValue.luminance, -1.0), 1.0)
            )
            switch channel {
            case .red: red = clamped
            case .orange: orange = clamped
            case .yellow: yellow = clamped
            case .green: green = clamped
            case .blue: blue = clamped
            case .purple: purple = clamped
            }
        }
    }

    func interpolated(amount: Double) -> HSLColorMix {
        HSLColorMix(
            red: red.interpolated(amount: amount),
            orange: orange.interpolated(amount: amount),
            yellow: yellow.interpolated(amount: amount),
            green: green.interpolated(amount: amount),
            blue: blue.interpolated(amount: amount),
            purple: purple.interpolated(amount: amount)
        )
    }
}

struct ColorGradingParameters: Codable, Equatable, Hashable, Sendable {
    var shadowHue: Double = 220.0
    var shadowSaturation: Double = 0.0
    var highlightHue: Double = 40.0
    var highlightSaturation: Double = 0.0
    var balance: Double = 0.0

    static let identity = ColorGradingParameters()

    var isIdentity: Bool {
        abs(shadowSaturation) < 0.0001 && abs(highlightSaturation) < 0.0001
    }

    func interpolated(amount: Double) -> ColorGradingParameters {
        ColorGradingParameters(
            shadowHue: shadowHue,
            shadowSaturation: shadowSaturation * amount,
            highlightHue: highlightHue,
            highlightSaturation: highlightSaturation * amount,
            balance: balance
        )
    }
}

enum CropAspectRatio: String, CaseIterable, Identifiable, Codable, Sendable {
    case original
    case square
    case portrait4x5
    case portrait3x4
    case classic2x3
    case widescreen16x9

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "Gốc"
        case .square: return "1:1"
        case .portrait4x5: return "4:5"
        case .portrait3x4: return "3:4"
        case .classic2x3: return "2:3"
        case .widescreen16x9: return "16:9"
        }
    }

    var numericRatio: CGFloat? {
        switch self {
        case .original: return nil
        case .square: return 1.0
        case .portrait4x5: return 4.0 / 5.0
        case .portrait3x4: return 3.0 / 4.0
        case .classic2x3: return 2.0 / 3.0
        case .widescreen16x9: return 16.0 / 9.0
        }
    }
}

struct CropTransform: Codable, Equatable, Hashable, Sendable {
    var aspectRatio: CropAspectRatio = .original
    var straightenDegrees: Double = 0.0
    var quarterTurns: Int = 0
    var flipHorizontal: Bool = false
    var flipVertical: Bool = false

    static let identity = CropTransform()

    var isIdentity: Bool {
        aspectRatio == .original &&
        abs(straightenDegrees) < 0.001 &&
        (quarterTurns % 4) == 0 &&
        !flipHorizontal &&
        !flipVertical
    }
}

enum BackgroundMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case original
    case blur
    case transparent
    case solidColor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "Gốc"
        case .blur: return "Xóa phông"
        case .transparent: return "Xóa nền"
        case .solidColor: return "Nền màu"
        }
    }

    var symbolName: String {
        switch self {
        case .original: return "photo"
        case .blur: return "aqi.medium"
        case .transparent: return "checkerboard.rectangle"
        case .solidColor: return "paintpalette.fill"
        }
    }
}

struct RGBAColor: Codable, Equatable, Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double = 1.0

    init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = min(max(red, 0.0), 1.0)
        self.green = min(max(green, 0.0), 1.0)
        self.blue = min(max(blue, 0.0), 1.0)
        self.alpha = min(max(alpha, 0.0), 1.0)
    }

    init(color: Color) {
        let uiColor = UIColor(color)
        var r: CGFloat = 1
        var g: CGFloat = 1
        var b: CGFloat = 1
        var a: CGFloat = 1
        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            self.red = Double(r)
            self.green = Double(g)
            self.blue = Double(b)
            self.alpha = Double(a)
        } else {
            self.red = 1
            self.green = 1
            self.blue = 1
            self.alpha = 1
        }
    }

    var ciColor: CIColor {
        CIColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    var swiftUIColor: Color {
        Color(red: red, green: green, blue: blue, opacity: alpha)
    }

    static let studioWhite = RGBAColor(red: 0.98, green: 0.98, blue: 0.99)
    static let studioBlack = RGBAColor(red: 0.07, green: 0.07, blue: 0.09)
    static let studioGray = RGBAColor(red: 0.52, green: 0.54, blue: 0.58)
    static let studioBlue = RGBAColor(red: 0.11, green: 0.36, blue: 0.68)
    static let warmCream = RGBAColor(red: 0.95, green: 0.91, blue: 0.84)
    static let sageGreen = RGBAColor(red: 0.42, green: 0.56, blue: 0.48)

    static let presets: [(name: String, color: RGBAColor)] = [
        ("Trắng", .studioWhite),
        ("Đen", .studioBlack),
        ("Xám", .studioGray),
        ("Xanh", .studioBlue),
        ("Kem", .warmCream),
        ("Rêu", .sageGreen)
    ]
}

struct BackgroundEditParameters: Codable, Equatable, Hashable, Sendable {
    var mode: BackgroundMode = .original
    var blurRadius: Double = 0.55
    var backgroundExposure: Double = -0.25
    var backgroundSaturation: Double = 0.0
    var edgeFeather: Double = 0.20
    var solidColor: RGBAColor = .studioWhite

    static let identity = BackgroundEditParameters()

    var isIdentity: Bool {
        mode == .original
    }

    var isActive: Bool {
        mode != .original
    }
}

struct SkinRetouchParameters: Codable, Equatable, Hashable, Sendable {
    var smoothness: Double = 0.0
    var whitening: Double = 0.0
    var rosy: Double = 0.0
    var protectEyesAndLips: Bool = true

    static let identity = SkinRetouchParameters()

    init(
        smoothness: Double = 0.0,
        whitening: Double = 0.0,
        rosy: Double = 0.0,
        protectEyesAndLips: Bool = true
    ) {
        self.smoothness = min(max(smoothness, 0.0), 1.0)
        self.whitening = min(max(whitening, 0.0), 1.0)
        self.rosy = min(max(rosy, 0.0), 1.0)
        self.protectEyesAndLips = protectEyesAndLips
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawSmoothness = try c.decodeIfPresent(Double.self, forKey: .smoothness) ?? 0.0
        let rawWhitening = try c.decodeIfPresent(Double.self, forKey: .whitening) ?? 0.0
        let rawRosy = try c.decodeIfPresent(Double.self, forKey: .rosy) ?? 0.0
        self.smoothness = min(max(rawSmoothness, 0.0), 1.0)
        self.whitening = min(max(rawWhitening, 0.0), 1.0)
        self.rosy = min(max(rawRosy, 0.0), 1.0)
        self.protectEyesAndLips = try c.decodeIfPresent(Bool.self, forKey: .protectEyesAndLips) ?? true
    }

    var isActive: Bool {
        smoothness > 0.0001 || whitening > 0.0001 || rosy > 0.0001
    }

    var isIdentity: Bool {
        !isActive
    }

    func interpolated(amount: Double) -> SkinRetouchParameters {
        let t = min(max(amount, 0.0), 1.0)
        return SkinRetouchParameters(
            smoothness: smoothness * t,
            whitening: whitening * t,
            rosy: rosy * t,
            protectEyesAndLips: protectEyesAndLips
        )
    }
}

struct EditParameters: Codable, Equatable, Sendable {
    var exposure: Double = 0.0
    var brilliance: Double = 0.0
    var contrast: Double = 0.0
    var brightness: Double = 0.0
    var highlights: Double = 0.0
    var shadows: Double = 0.0
    var whites: Double = 0.0
    var blacks: Double = 0.0
    var curveShadows: Double = 0.0
    var curveMidtones: Double = 0.0
    var curveHighlights: Double = 0.0

    var warmth: Double = 0.0
    var tint: Double = 0.0
    var vibrance: Double = 0.0
    var saturation: Double = 0.0

    var clarity: Double = 0.0
    var dehaze: Double = 0.0
    var fade: Double = 0.0
    var grain: Double = 0.0
    var vignette: Double = 0.0

    var sharpness: Double = 0.0
    var definition: Double = 0.0
    var noiseReduction: Double = 0.0

    var hslMix: HSLColorMix = .identity
    var colorGrading: ColorGradingParameters = .identity
    var crop: CropTransform = .identity
    var background: BackgroundEditParameters = .identity
    var skin: SkinRetouchParameters = .identity

    static let identity = EditParameters()

    init(
        exposure: Double = 0.0,
        brilliance: Double = 0.0,
        contrast: Double = 0.0,
        brightness: Double = 0.0,
        highlights: Double = 0.0,
        shadows: Double = 0.0,
        whites: Double = 0.0,
        blacks: Double = 0.0,
        curveShadows: Double = 0.0,
        curveMidtones: Double = 0.0,
        curveHighlights: Double = 0.0,
        warmth: Double = 0.0,
        tint: Double = 0.0,
        vibrance: Double = 0.0,
        saturation: Double = 0.0,
        clarity: Double = 0.0,
        dehaze: Double = 0.0,
        fade: Double = 0.0,
        grain: Double = 0.0,
        vignette: Double = 0.0,
        sharpness: Double = 0.0,
        definition: Double = 0.0,
        noiseReduction: Double = 0.0,
        hslMix: HSLColorMix = .identity,
        colorGrading: ColorGradingParameters = .identity,
        crop: CropTransform = .identity,
        background: BackgroundEditParameters = .identity,
        skin: SkinRetouchParameters = .identity
    ) {
        self.exposure = exposure
        self.brilliance = brilliance
        self.contrast = contrast
        self.brightness = brightness
        self.highlights = highlights
        self.shadows = shadows
        self.whites = whites
        self.blacks = blacks
        self.curveShadows = curveShadows
        self.curveMidtones = curveMidtones
        self.curveHighlights = curveHighlights
        self.warmth = warmth
        self.tint = tint
        self.vibrance = vibrance
        self.saturation = saturation
        self.clarity = clarity
        self.dehaze = dehaze
        self.fade = fade
        self.grain = grain
        self.vignette = vignette
        self.sharpness = sharpness
        self.definition = definition
        self.noiseReduction = noiseReduction
        self.hslMix = hslMix
        self.colorGrading = colorGrading
        self.crop = crop
        self.background = background
        self.skin = skin
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exposure = try c.decodeIfPresent(Double.self, forKey: .exposure) ?? 0.0
        brilliance = try c.decodeIfPresent(Double.self, forKey: .brilliance) ?? 0.0
        contrast = try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 0.0
        brightness = try c.decodeIfPresent(Double.self, forKey: .brightness) ?? 0.0
        highlights = try c.decodeIfPresent(Double.self, forKey: .highlights) ?? 0.0
        shadows = try c.decodeIfPresent(Double.self, forKey: .shadows) ?? 0.0
        whites = try c.decodeIfPresent(Double.self, forKey: .whites) ?? 0.0
        blacks = try c.decodeIfPresent(Double.self, forKey: .blacks) ?? 0.0
        curveShadows = try c.decodeIfPresent(Double.self, forKey: .curveShadows) ?? 0.0
        curveMidtones = try c.decodeIfPresent(Double.self, forKey: .curveMidtones) ?? 0.0
        curveHighlights = try c.decodeIfPresent(Double.self, forKey: .curveHighlights) ?? 0.0
        warmth = try c.decodeIfPresent(Double.self, forKey: .warmth) ?? 0.0
        tint = try c.decodeIfPresent(Double.self, forKey: .tint) ?? 0.0
        vibrance = try c.decodeIfPresent(Double.self, forKey: .vibrance) ?? 0.0
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 0.0
        clarity = try c.decodeIfPresent(Double.self, forKey: .clarity) ?? 0.0
        dehaze = try c.decodeIfPresent(Double.self, forKey: .dehaze) ?? 0.0
        fade = try c.decodeIfPresent(Double.self, forKey: .fade) ?? 0.0
        grain = try c.decodeIfPresent(Double.self, forKey: .grain) ?? 0.0
        vignette = try c.decodeIfPresent(Double.self, forKey: .vignette) ?? 0.0
        sharpness = try c.decodeIfPresent(Double.self, forKey: .sharpness) ?? 0.0
        definition = try c.decodeIfPresent(Double.self, forKey: .definition) ?? 0.0
        noiseReduction = try c.decodeIfPresent(Double.self, forKey: .noiseReduction) ?? 0.0
        hslMix = try c.decodeIfPresent(HSLColorMix.self, forKey: .hslMix) ?? .identity
        colorGrading = try c.decodeIfPresent(ColorGradingParameters.self, forKey: .colorGrading) ?? .identity
        crop = try c.decodeIfPresent(CropTransform.self, forKey: .crop) ?? .identity
        background = try c.decodeIfPresent(BackgroundEditParameters.self, forKey: .background) ?? .identity
        skin = try c.decodeIfPresent(SkinRetouchParameters.self, forKey: .skin) ?? .identity
    }

    var isIdentity: Bool {
        self == .identity
    }

    func value(for control: AdjustmentControl) -> Double {
        switch control {
        case .exposure: return exposure
        case .brilliance: return brilliance
        case .contrast: return contrast
        case .brightness: return brightness
        case .highlights: return highlights
        case .shadows: return shadows
        case .whites: return whites
        case .blacks: return blacks
        case .curveShadows: return curveShadows
        case .curveMidtones: return curveMidtones
        case .curveHighlights: return curveHighlights
        case .warmth: return warmth
        case .tint: return tint
        case .vibrance: return vibrance
        case .saturation: return saturation
        case .clarity: return clarity
        case .dehaze: return dehaze
        case .fade: return fade
        case .grain: return grain
        case .vignette: return vignette
        case .sharpness: return sharpness
        case .definition: return definition
        case .noiseReduction: return noiseReduction
        }
    }

    mutating func setValue(_ newValue: Double, for control: AdjustmentControl) {
        let range = control.range
        let clamped = min(max(newValue, range.lowerBound), range.upperBound)
        switch control {
        case .exposure: exposure = clamped
        case .brilliance: brilliance = clamped
        case .contrast: contrast = clamped
        case .brightness: brightness = clamped
        case .highlights: highlights = clamped
        case .shadows: shadows = clamped
        case .whites: whites = clamped
        case .blacks: blacks = clamped
        case .curveShadows: curveShadows = clamped
        case .curveMidtones: curveMidtones = clamped
        case .curveHighlights: curveHighlights = clamped
        case .warmth: warmth = clamped
        case .tint: tint = clamped
        case .vibrance: vibrance = clamped
        case .saturation: saturation = clamped
        case .clarity: clarity = clamped
        case .dehaze: dehaze = clamped
        case .fade: fade = clamped
        case .grain: grain = clamped
        case .vignette: vignette = clamped
        case .sharpness: sharpness = clamped
        case .definition: definition = clamped
        case .noiseReduction: noiseReduction = clamped
        }
    }

    func interpolated(amount: Double) -> EditParameters {
        let t = min(max(amount, 0.0), 1.0)
        return EditParameters(
            exposure: exposure * t,
            brilliance: brilliance * t,
            contrast: contrast * t,
            brightness: brightness * t,
            highlights: highlights * t,
            shadows: shadows * t,
            whites: whites * t,
            blacks: blacks * t,
            curveShadows: curveShadows * t,
            curveMidtones: curveMidtones * t,
            curveHighlights: curveHighlights * t,
            warmth: warmth * t,
            tint: tint * t,
            vibrance: vibrance * t,
            saturation: saturation * t,
            clarity: clarity * t,
            dehaze: dehaze * t,
            fade: fade * t,
            grain: grain * t,
            vignette: vignette * t,
            sharpness: sharpness * t,
            definition: definition * t,
            noiseReduction: noiseReduction * t,
            hslMix: hslMix.interpolated(amount: t),
            colorGrading: colorGrading.interpolated(amount: t),
            crop: crop,
            background: background,
            skin: skin.interpolated(amount: t)
        )
    }
}

struct BatchCopyOptions: Equatable, Sendable {
    var includeColorAndTone: Bool = true
    var includeBackground: Bool = false
    var includeCrop: Bool = false

    var hasAnySelection: Bool {
        includeColorAndTone || includeBackground || includeCrop
    }
}

extension EditParameters {
    func filtered(with options: BatchCopyOptions) -> EditParameters {
        var result = options.includeColorAndTone ? self : .identity
        result.background = options.includeBackground ? background : .identity
        result.crop = options.includeCrop ? crop : .identity
        return result
    }

    var hasColorOrToneEdits: Bool {
        filtered(with: BatchCopyOptions(includeColorAndTone: true, includeBackground: false, includeCrop: false)) != .identity
    }

    var activeSummaryTags: [String] {
        var tags: [String] = []
        let hasTone = abs(exposure) > 0.0001 || abs(brilliance) > 0.0001 || abs(contrast) > 0.0001
            || abs(brightness) > 0.0001 || abs(highlights) > 0.0001 || abs(shadows) > 0.0001
            || abs(whites) > 0.0001 || abs(blacks) > 0.0001 || abs(curveShadows) > 0.0001
            || abs(curveMidtones) > 0.0001 || abs(curveHighlights) > 0.0001
        if hasTone {
            tags.append("Ánh sáng & Sắc độ")
        }

        let hasColor = abs(warmth) > 0.0001 || abs(tint) > 0.0001 || abs(vibrance) > 0.0001
            || abs(saturation) > 0.0001 || !hslMix.isIdentity || !colorGrading.isIdentity
        if hasColor {
            tags.append("Màu sắc & HSL")
        }

        let hasEffects = abs(clarity) > 0.0001 || abs(dehaze) > 0.0001 || abs(fade) > 0.0001
            || abs(grain) > 0.0001 || abs(vignette) > 0.0001 || abs(sharpness) > 0.0001
            || abs(definition) > 0.0001 || abs(noiseReduction) > 0.0001
        if hasEffects {
            tags.append("Hiệu ứng")
        }
        if skin.isActive {
            tags.append("Làm đẹp da")
        }

        if background.isActive {
            tags.append("Nền ảnh")
        }
        if !crop.isIdentity {
            tags.append("Cắt xén")
        }
        return tags
    }
}

