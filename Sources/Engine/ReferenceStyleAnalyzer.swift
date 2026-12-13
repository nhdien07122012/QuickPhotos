import CoreGraphics
import CoreImage
import Foundation

struct StyleMetric: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let valueText: String
}

struct StyleAnalysisReport: Equatable, Sendable {
    let parameters: EditParameters
    let suggestedName: String
    let styleSummary: String
    let metrics: [StyleMetric]
    let palette: [RGBAColor]
}

final class ReferenceStyleAnalyzer: @unchecked Sendable {
    static let shared = ReferenceStyleAnalyzer()

    private let context: CIContext
    private let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    init() {
        self.context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            .cacheIntermediates: false
        ])
    }

    func analyze(data: Data) -> StyleAnalysisReport? {
        guard let sourceCI = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            return nil
        }
        return analyze(ciImage: sourceCI)
    }

    func analyze(ciImage: CIImage) -> StyleAnalysisReport {
        autoreleasepool {
            let normalized = normalizeOrigin(of: ciImage)
            let extent = normalized.extent
            guard extent.width > 0, extent.height > 0 else {
                return StyleAnalysisReport(
                    parameters: .identity,
                    suggestedName: "Bộ lọc mới",
                    styleSummary: "Không đủ dữ liệu điểm ảnh để phân tích.",
                    metrics: [],
                    palette: []
                )
            }

            let maxDim: CGFloat = 180.0
            let longest = max(extent.width, extent.height)
            let scale = min(maxDim / longest, 1.0)
            let targetW = max(16, Int((extent.width * scale).rounded()))
            let targetH = max(16, Int((extent.height * scale).rounded()))
            let scaledCI = normalized.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

            var rgba = [UInt8](repeating: 0, count: targetW * targetH * 4)
            context.render(
                scaledCI,
                toBitmap: &rgba,
                rowBytes: targetW * 4,
                bounds: CGRect(x: 0, y: 0, width: targetW, height: targetH),
                format: .RGBA8,
                colorSpace: srgb
            )

            return computeReport(from: rgba, width: targetW, height: targetH)
        }
    }

    // MARK: - Core analysis

    private func computeReport(from rgba: [UInt8], width: Int, height: Int) -> StyleAnalysisReport {
        let count = width * height
        guard count > 0 else {
            return StyleAnalysisReport(parameters: .identity, suggestedName: "Bộ lọc mới", styleSummary: "", metrics: [], palette: [])
        }

        var lums = [Double]()
        lums.reserveCapacity(count)
        var sats = [Double]()
        sats.reserveCapacity(count)

        var neutralR = 0.0
        var neutralG = 0.0
        var neutralB = 0.0
        var neutralWeight = 0.0

        var midR = 0.0
        var midG = 0.0
        var midB = 0.0
        var midCount = 0.0

        var shadowCastX = 0.0
        var shadowCastY = 0.0
        var shadowWeight = 0.0

        var highlightCastX = 0.0
        var highlightCastY = 0.0
        var highlightWeight = 0.0

        var centerLumSum = 0.0
        var centerCount = 0.0
        var cornerLumSum = 0.0
        var cornerCount = 0.0

        var channelCount = [Double](repeating: 0, count: HSLColorChannel.allCases.count)
        var channelSatSum = [Double](repeating: 0, count: HSLColorChannel.allCases.count)
        var channelValSum = [Double](repeating: 0, count: HSLColorChannel.allCases.count)
        var channelHueOffsetSum = [Double](repeating: 0, count: HSLColorChannel.allCases.count)

        var shadowSwatch = (r: 0.0, g: 0.0, b: 0.0, n: 0.0)
        var midSwatch = (r: 0.0, g: 0.0, b: 0.0, n: 0.0)
        var highSwatch = (r: 0.0, g: 0.0, b: 0.0, n: 0.0)

        let inv255 = 1.0 / 255.0
        let cx = Double(width - 1) * 0.5
        let cy = Double(height - 1) * 0.5
        let maxRadius = max(hypot(cx, cy), 1.0)

        for y in 0..<height {
            for x in 0..<width {
                let idx = (y * width + x) * 4
                let r = Double(rgba[idx]) * inv255
                let g = Double(rgba[idx + 1]) * inv255
                let b = Double(rgba[idx + 2]) * inv255

                let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                let (h, s, v) = rgbToHSV(r: r, g: g, b: b)
                lums.append(lum)
                sats.append(s)

                let radiusNorm = hypot(Double(x) - cx, Double(y) - cy) / maxRadius
                if radiusNorm < 0.45 {
                    centerLumSum += lum
                    centerCount += 1.0
                } else if radiusNorm > 0.76 {
                    cornerLumSum += lum
                    cornerCount += 1.0
                }

                if lum > 0.14 && lum < 0.86 {
                    midR += r
                    midG += g
                    midB += b
                    midCount += 1.0
                    if s < 0.42 {
                        let w = max(0.1, 1.0 - s * 2.0)
                        neutralR += r * w
                        neutralG += g * w
                        neutralB += b * w
                        neutralWeight += w
                    }
                }

                if lum < 0.30 {
                    shadowSwatch.r += r
                    shadowSwatch.g += g
                    shadowSwatch.b += b
                    shadowSwatch.n += 1.0
                    let avg = (r + g + b) / 3.0
                    let chroma = max(r, max(g, b)) - min(r, min(g, b))
                    if chroma > 0.008 {
                        let angle = h * 2.0 * Double.pi
                        let w = chroma * (1.0 - lum / 0.35)
                        shadowCastX += cos(angle) * w
                        shadowCastY += sin(angle) * w
                        shadowWeight += w
                    }
                    _ = avg
                } else if lum < 0.68 {
                    midSwatch.r += r
                    midSwatch.g += g
                    midSwatch.b += b
                    midSwatch.n += 1.0
                } else {
                    highSwatch.r += r
                    highSwatch.g += g
                    highSwatch.b += b
                    highSwatch.n += 1.0
                    let chroma = max(r, max(g, b)) - min(r, min(g, b))
                    if chroma > 0.008 {
                        let angle = h * 2.0 * Double.pi
                        let w = chroma * ((lum - 0.62) / 0.38)
                        highlightCastX += cos(angle) * w
                        highlightCastY += sin(angle) * w
                        highlightWeight += w
                    }
                }

                if s > 0.12 {
                    let hueDeg = h * 360.0
                    for (cIdx, channel) in HSLColorChannel.allCases.enumerated() {
                        let w = channelWeight(hueDeg: hueDeg, centerDeg: channel.centerHueDegrees)
                        if w > 0.05 {
                            channelCount[cIdx] += w
                            channelSatSum[cIdx] += s * w
                            channelValSum[cIdx] += v * w
                            var diffDeg = hueDeg - channel.centerHueDegrees
                            if diffDeg > 180.0 { diffDeg -= 360.0 }
                            if diffDeg < -180.0 { diffDeg += 360.0 }
                            channelHueOffsetSum[cIdx] += diffDeg * w
                        }
                    }
                }
            }
        }

        let sortedLums = lums.sorted()
        let sortedSats = sats.sorted()
        let p2 = percentile(sortedLums, 0.02)
        let p10 = percentile(sortedLums, 0.10)
        let p50 = percentile(sortedLums, 0.50)
        let p90 = percentile(sortedLums, 0.90)
        let p98 = percentile(sortedLums, 0.98)
        let meanLum = sortedLums.reduce(0.0, +) / Double(count)
        let meanSat = sortedSats.reduce(0.0, +) / Double(count)
        let p75Sat = percentile(sortedSats, 0.75)

        let isMonochrome = meanSat < 0.04 && p75Sat < 0.07

        var params = EditParameters.identity

        // 1. Tone & Fade
        if p2 > 0.045 {
            params.fade = clamp((p2 - 0.045) / 0.18, min: 0.0, max: 0.55)
        }
        if p2 < 0.018 && p10 < 0.11 {
            params.blacks = clamp(-((0.11 - p10) * 2.2), min: -0.45, max: 0.0)
        } else if p10 > 0.18 && params.fade < 0.12 {
            params.blacks = clamp((p10 - 0.16) * 1.4, min: 0.0, max: 0.35)
        }

        let spread = max(p90 - p10, 0.05)
        let contrastRaw = (spread - 0.56) * 1.15
        params.contrast = clamp(contrastRaw, min: -0.35, max: 0.55)

        let exposureRaw = (meanLum - 0.48) * 1.35
        params.exposure = clamp(exposureRaw, min: -0.60, max: 0.60)

        if p10 > 0.16 && p50 > 0.42 && params.fade < 0.15 {
            params.shadows = clamp((p10 - 0.14) * 1.2, min: 0.0, max: 0.45)
        }
        if p98 < 0.90 && p90 < 0.80 {
            params.highlights = clamp(-((0.82 - p90) * 1.4), min: -0.45, max: 0.0)
        } else if p98 > 0.97 && p90 > 0.85 {
            params.whites = clamp((p90 - 0.84) * 1.3, min: 0.0, max: 0.35)
        }

        // 2. White Balance, Saturation & Color Grading
        if isMonochrome {
            params.saturation = -1.0
        } else {
            let wbR: Double
            let wbG: Double
            let wbB: Double
            if neutralWeight > Double(count) * 0.03 {
                wbR = neutralR / neutralWeight
                wbG = neutralG / neutralWeight
                wbB = neutralB / neutralWeight
            } else if midCount > 0 {
                wbR = midR / midCount
                wbG = midG / midCount
                wbB = midB / midCount
            } else {
                wbR = 0.5
                wbG = 0.5
                wbB = 0.5
            }

            let warmDelta = (wbR - wbB) / max(wbR + wbG + wbB, 0.15)
            params.warmth = clamp(warmDelta * 2.2, min: -0.55, max: 0.55)

            let tintDelta = ((wbR + wbB) * 0.5 - wbG) / max(wbR + wbG + wbB, 0.15)
            params.tint = clamp(tintDelta * 1.8, min: -0.45, max: 0.45)

            let satDelta = (meanSat - 0.32) * 1.35
            params.saturation = clamp(satDelta, min: -0.60, max: 0.45)
            if p75Sat > 0.48 {
                params.vibrance = clamp((p75Sat - 0.45) * 0.85, min: 0.0, max: 0.40)
            }

            // Split toning shadows & highlights
            var grading = ColorGradingParameters.identity
            let totalShadowPixels = max(shadowSwatch.n, 1.0)
            let totalHighlightPixels = max(highSwatch.n, 1.0)
            let shadowMag = hypot(shadowCastX, shadowCastY) / totalShadowPixels
            let highlightMag = hypot(highlightCastX, highlightCastY) / totalHighlightPixels

            if shadowMag > 0.035 && shadowSwatch.n > Double(count) * 0.03 {
                var deg = atan2(shadowCastY, shadowCastX) * 180.0 / Double.pi
                if deg < 0 { deg += 360.0 }
                grading.shadowHue = deg
                grading.shadowSaturation = clamp((shadowMag - 0.02) * 2.2, min: 0.0, max: 0.65)
            }
            if highlightMag > 0.035 && highSwatch.n > Double(count) * 0.03 {
                var deg = atan2(highlightCastY, highlightCastX) * 180.0 / Double.pi
                if deg < 0 { deg += 360.0 }
                grading.highlightHue = deg
                grading.highlightSaturation = clamp((highlightMag - 0.02) * 2.2, min: 0.0, max: 0.65)
            }
            params.colorGrading = grading

            // Subtle 6-channel HSL extraction from dominant chromatic channels
            var hsl = HSLColorMix.identity
            let minChannelPresence = Double(count) * 0.025
            for (cIdx, channel) in HSLColorChannel.allCases.enumerated() {
                let presence = channelCount[cIdx]
                guard presence >= minChannelPresence else { continue }
                let chMeanSat = channelSatSum[cIdx] / presence
                let chMeanVal = channelValSum[cIdx] / presence
                let chHueOffset = channelHueOffsetSum[cIdx] / presence

                let hueAdj = clamp(chHueOffset / 45.0, min: -0.45, max: 0.45)
                let satAdj = clamp((chMeanSat - 0.45) * 0.75, min: -0.45, max: 0.45)
                let lumAdj = clamp((chMeanVal - 0.55) * 0.65, min: -0.35, max: 0.35)
                hsl[channel] = HSLAdjustment(hue: hueAdj, saturation: satAdj, luminance: lumAdj)
            }
            params.hslMix = hsl
        }

        // 3. Vignette & Clarity
        if centerCount > 0 && cornerCount > 0 {
            let centerAvg = centerLumSum / centerCount
            let cornerAvg = cornerLumSum / cornerCount
            let drop = centerAvg - cornerAvg
            if drop > 0.09 {
                params.vignette = clamp((drop - 0.08) * 1.8, min: 0.0, max: 0.55)
            }
        }

        let clarityEdge = estimateLocalDetail(rgba: rgba, width: width, height: height)
        if clarityEdge > 0.085 {
            params.clarity = clamp((clarityEdge - 0.08) * 2.2, min: 0.0, max: 0.35)
        } else if clarityEdge < 0.035 && params.fade > 0.08 {
            params.clarity = -0.10
        }

        params.crop = .identity
        params.background = .identity

        // 4. Swatches, suggested Vietnamese name, summary & metrics
        let palette = buildPalette(
            shadow: shadowSwatch,
            mid: midSwatch,
            high: highSwatch,
            isMonochrome: isMonochrome
        )
        let (suggestedName, summary) = describeStyle(params: params, isMonochrome: isMonochrome)
        let metrics = buildMetrics(params: params, isMonochrome: isMonochrome)

        return StyleAnalysisReport(
            parameters: params,
            suggestedName: suggestedName,
            styleSummary: summary,
            metrics: metrics,
            palette: palette
        )
    }

    // MARK: - Description & Swatches

    private func buildPalette(
        shadow: (r: Double, g: Double, b: Double, n: Double),
        mid: (r: Double, g: Double, b: Double, n: Double),
        high: (r: Double, g: Double, b: Double, n: Double),
        isMonochrome: Bool
    ) -> [RGBAColor] {
        func swatch(from tuple: (r: Double, g: Double, b: Double, n: Double), fallback: Double) -> RGBAColor {
            guard tuple.n > 0 else {
                return RGBAColor(red: fallback, green: fallback, blue: fallback)
            }
            var r = tuple.r / tuple.n
            var g = tuple.g / tuple.n
            var b = tuple.b / tuple.n
            if isMonochrome {
                let gray = 0.2126 * r + 0.7152 * g + 0.0722 * b
                r = gray; g = gray; b = gray
            }
            return RGBAColor(red: r, green: g, blue: b)
        }

        let dark = swatch(from: shadow, fallback: 0.18)
        let middle = swatch(from: mid, fallback: 0.50)
        let bright = swatch(from: high, fallback: 0.85)
        return [dark, middle, bright]
    }

    private func describeStyle(params: EditParameters, isMonochrome: Bool) -> (String, String) {
        if isMonochrome {
            let name = params.contrast > 0.15 ? "Đen trắng tương phản" : "Đen trắng dịu nhẹ"
            return (name, "Tông đơn sắc, ưu tiên độ tương phản và sắc độ sáng tối.")
        }

        var parts: [String] = []
        if params.warmth > 0.10 {
            parts.append("tông ấm")
        } else if params.warmth < -0.10 {
            parts.append("tông lạnh")
        } else {
            parts.append("cân bằng trắng trung tính")
        }

        if params.fade > 0.08 {
            parts.append("phim mờ nhẹ")
        } else if params.contrast > 0.14 {
            parts.append("tương phản rõ")
        }

        if params.saturation > 0.12 || params.vibrance > 0.12 {
            parts.append("màu rực rỡ")
        } else if params.saturation < -0.15 {
            parts.append("màu dịu nhẹ")
        }

        let name: String
        if params.fade > 0.10 && params.warmth > 0.08 {
            name = "Phim ấm cổ điển"
        } else if params.warmth < -0.10 && params.contrast > 0.08 {
            name = "Điện ảnh tông lạnh"
        } else if params.exposure > 0.10 && params.saturation <= 0.10 {
            name = "Trong trẻo sáng dịu"
        } else if params.warmth > 0.12 && (params.saturation > 0.10 || params.vibrance > 0.10) {
            name = "Hoàng hôn rực ấm"
        } else if params.vignette > 0.15 {
            name = "Chân dung chiều sâu"
        } else {
            name = "Bộ lọc từ ảnh mẫu"
        }

        let summary = "Phong cách " + parts.joined(separator: ", ") + "."
        return (name, summary)
    }

    private func buildMetrics(params: EditParameters, isMonochrome: Bool) -> [StyleMetric] {
        func signedPercent(_ value: Double) -> String {
            let pct = Int((value * 100).rounded())
            return pct > 0 ? "+\(pct)" : "\(pct)"
        }

        var list = [
            StyleMetric(id: "exp", title: "Phơi sáng", valueText: String(format: "%+.2f EV", params.exposure)),
            StyleMetric(id: "con", title: "Tương phản", valueText: signedPercent(params.contrast)),
            StyleMetric(id: "wb", title: "Độ ấm", valueText: isMonochrome ? "Đen trắng" : signedPercent(params.warmth)),
            StyleMetric(id: "sat", title: "Bão hòa", valueText: signedPercent(params.saturation))
        ]
        if params.fade > 0.02 {
            list.append(StyleMetric(id: "fade", title: "Phai phim", valueText: signedPercent(params.fade)))
        }
        return list
    }

    // MARK: - Math helpers

    private func estimateLocalDetail(rgba: [UInt8], width: Int, height: Int) -> Double {
        guard width > 4, height > 4 else { return 0.0 }
        var sum = 0.0
        var samples = 0.0
        let inv255 = 1.0 / 255.0

        for y in stride(from: 1, to: height - 1, by: 2) {
            for x in stride(from: 1, to: width - 1, by: 2) {
                let cIdx = (y * width + x) * 4
                let rIdx = (y * width + (x + 1)) * 4
                let dIdx = ((y + 1) * width + x) * 4

                let lumC = (0.2126 * Double(rgba[cIdx]) + 0.7152 * Double(rgba[cIdx + 1]) + 0.0722 * Double(rgba[cIdx + 2])) * inv255
                let lumR = (0.2126 * Double(rgba[rIdx]) + 0.7152 * Double(rgba[rIdx + 1]) + 0.0722 * Double(rgba[rIdx + 2])) * inv255
                let lumD = (0.2126 * Double(rgba[dIdx]) + 0.7152 * Double(rgba[dIdx + 1]) + 0.0722 * Double(rgba[dIdx + 2])) * inv255

                sum += abs(lumC - lumR) + abs(lumC - lumD)
                samples += 2.0
            }
        }
        return samples > 0 ? (sum / samples) : 0.0
    }

    private func percentile(_ sorted: [Double], _ q: Double) -> Double {
        guard !sorted.isEmpty else { return 0.0 }
        let idx = min(max(Int(Double(sorted.count - 1) * q), 0), sorted.count - 1)
        return sorted[idx]
    }

    private func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.min(Swift.max(value, lower), upper)
    }

    private func channelWeight(hueDeg: Double, centerDeg: Double) -> Double {
        var diff = abs(hueDeg - centerDeg)
        if diff > 180.0 { diff = 360.0 - diff }
        let width = 38.0
        guard diff < width else { return 0.0 }
        let t = diff / width
        return 0.5 * (1.0 + cos(t * Double.pi))
    }

    private func rgbToHSV(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxV = max(r, max(g, b))
        let minV = min(r, min(g, b))
        let delta = maxV - minV
        let v = maxV
        let s = maxV > 0.0001 ? (delta / maxV) : 0.0
        var h = 0.0
        if delta > 0.0001 {
            if maxV == r {
                h = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
            } else if maxV == g {
                h = (b - r) / delta + 2.0
            } else {
                h = (r - g) / delta + 4.0
            }
            h /= 6.0
            if h < 0 { h += 1.0 }
        }
        return (h, s, v)
    }

    private func normalizeOrigin(of image: CIImage) -> CIImage {
        let extent = image.extent
        guard !extent.isEmpty else { return image }
        if extent.origin.x == 0 && extent.origin.y == 0 {
            return image
        }
        return image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }
}
