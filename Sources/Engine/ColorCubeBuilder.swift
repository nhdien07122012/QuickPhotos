import Foundation

enum ColorCubeBuilder {
    static let dimension = 24
    static let fastDimension = 16

    private struct CacheKey: Hashable {
        let hsl: HSLColorMix
        let grading: ColorGradingParameters
        let dimension: Int
    }

    private static let lock = NSLock()
    private static var cache: [CacheKey: Data] = [:]

    static func cubeData(
        hsl: HSLColorMix,
        grading: ColorGradingParameters,
        dimension: Int = ColorCubeBuilder.dimension
    ) -> Data {
        let safeDim = max(dimension, 8)
        let key = CacheKey(hsl: hsl, grading: grading, dimension: safeDim)
        lock.lock()
        if let existing = cache[key] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        let data = buildCubeData(hsl: hsl, grading: grading, dimension: safeDim)

        lock.lock()
        if cache.count > 24 {
            cache.removeAll()
        }
        cache[key] = data
        lock.unlock()
        return data
    }

    private static func buildCubeData(hsl: HSLColorMix, grading: ColorGradingParameters, dimension n: Int) -> Data {
        var floats = [Float]()
        floats.reserveCapacity(n * n * n * 4)

        let hasHSL = !hsl.isIdentity
        let hasGrading = !grading.isIdentity
        let shadowColor = hsvToRGB(h: grading.shadowHue / 360.0, s: 1.0, v: 1.0)
        let highlightColor = hsvToRGB(h: grading.highlightHue / 360.0, s: 1.0, v: 1.0)
        let splitPivot = 0.5 - grading.balance * 0.25

        for bIdx in 0..<n {
            let b = Double(bIdx) / Double(n - 1)
            for gIdx in 0..<n {
                let g = Double(gIdx) / Double(n - 1)
                for rIdx in 0..<n {
                    let r = Double(rIdx) / Double(n - 1)

                    var outR = r
                    var outG = g
                    var outB = b

                    if hasHSL {
                        var (h, s, v) = rgbToHSV(r: outR, g: outG, b: outB)
                        if s > 0.02 {
                            let hueDeg = h * 360.0
                            var dHue = 0.0
                            var dSat = 0.0
                            var dLum = 0.0

                            for channel in HSLColorChannel.allCases {
                                let adj = hsl[channel]
                                if adj.isIdentity { continue }
                                let w = channelWeight(hueDeg: hueDeg, centerDeg: channel.centerHueDegrees)
                                if w > 0.001 {
                                    dHue += adj.hue * w
                                    dSat += adj.saturation * w
                                    dLum += adj.luminance * w
                                }
                            }

                            let satGate = min(max((s - 0.02) / 0.15, 0.0), 1.0)
                            h = (h + (dHue * 30.0 / 360.0) * satGate).truncatingRemainder(dividingBy: 1.0)
                            if h < 0 { h += 1.0 }
                            s = min(max(s * (1.0 + dSat * 0.85), 0.0), 1.0)
                            v = min(max(v + dLum * 0.28 * satGate * (0.3 + 0.7 * (1.0 - abs(2.0 * v - 1.0))), 0.0), 1.0)
                            (outR, outG, outB) = hsvToRGB(h: h, s: s, v: v)
                        }
                    }

                    if hasGrading {
                        let lum = 0.2126 * outR + 0.7152 * outG + 0.0722 * outB
                        let shadowWeight = max(0.0, min(1.0, (splitPivot - lum) / max(splitPivot, 0.1)))
                        let highlightWeight = max(0.0, min(1.0, (lum - splitPivot) / max(1.0 - splitPivot, 0.1)))

                        let sAmt = grading.shadowSaturation * 0.35 * shadowWeight
                        let hAmt = grading.highlightSaturation * 0.35 * highlightWeight

                        outR = outR * (1.0 - sAmt) + shadowColor.0 * (lum * 0.8 + 0.2) * sAmt
                        outG = outG * (1.0 - sAmt) + shadowColor.1 * (lum * 0.8 + 0.2) * sAmt
                        outB = outB * (1.0 - sAmt) + shadowColor.2 * (lum * 0.8 + 0.2) * sAmt

                        outR = outR * (1.0 - hAmt) + highlightColor.0 * (lum * 0.7 + 0.3) * hAmt
                        outG = outG * (1.0 - hAmt) + highlightColor.1 * (lum * 0.7 + 0.3) * hAmt
                        outB = outB * (1.0 - hAmt) + highlightColor.2 * (lum * 0.7 + 0.3) * hAmt
                    }

                    floats.append(Float(min(max(outR, 0.0), 1.0)))
                    floats.append(Float(min(max(outG, 0.0), 1.0)))
                    floats.append(Float(min(max(outB, 0.0), 1.0)))
                    floats.append(1.0)
                }
            }
        }

        return floats.withUnsafeBytes { Data($0) }
    }

    private static func channelWeight(hueDeg: Double, centerDeg: Double) -> Double {
        var diff = abs(hueDeg - centerDeg)
        if diff > 180.0 { diff = 360.0 - diff }
        let width = 38.0
        guard diff < width else { return 0.0 }
        let t = diff / width
        return 0.5 * (1.0 + cos(t * Double.pi))
    }

    private static func rgbToHSV(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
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

    private static func hsvToRGB(h: Double, s: Double, v: Double) -> (Double, Double, Double) {
        if s <= 0.0001 { return (v, v, v) }
        let sector = (h * 6.0).truncatingRemainder(dividingBy: 6.0)
        let i = Int(floor(sector))
        let f = sector - Double(i)
        let p = v * (1.0 - s)
        let q = v * (1.0 - s * f)
        let t = v * (1.0 - s * (1.0 - f))
        switch i {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }
}
