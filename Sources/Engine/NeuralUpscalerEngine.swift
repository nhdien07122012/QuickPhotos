import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreML
import Foundation

enum AIUpscaleFactor: Int, CaseIterable, Identifiable, Codable, Sendable {
    case x2 = 2
    case x4 = 4

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .x2: return "2x (Nhanh & Nét)"
        case .x4: return "4x (Tối đa chi tiết)"
        }
    }

    var shortTitle: String {
        "\(rawValue)x"
    }

    var multiplier: CGFloat {
        CGFloat(rawValue)
    }
}

enum NeuralUpscalerError: LocalizedError {
    case modelNotFound
    case failedToLoadModel(String)
    case invalidSourceImage
    case invalidTensorShape
    case predictionFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .modelNotFound:
            return "Không tìm thấy mô hình AI Real-ESRGAN trong gói ứng dụng."
        case .failedToLoadModel(let detail):
            return "Không thể khởi tạo mô hình AI: \(detail)"
        case .invalidSourceImage:
            return "Không thể đọc dữ liệu ảnh đầu vào cho AI."
        case .invalidTensorShape:
            return "Định dạng dữ liệu đầu vào/đầu ra của mô hình CoreML không khớp."
        case .predictionFailed(let detail):
            return "Lỗi khi xử lý AI tái tạo điểm ảnh: \(detail)"
        case .cancelled:
            return "Đã hủy quá trình tăng chất lượng bằng AI."
        }
    }
}

final class NeuralUpscalerEngine: @unchecked Sendable {
    static let shared = NeuralUpscalerEngine()

    static let modelResourceName = "RealESRGAN-x4plus"
    static let maxOutputDimension: CGFloat = 4096.0
    static let tileSize = 256
    static let tilePad = 16
    static let nativeScale = 4

    private let lock = NSLock()
    private var cachedModel: MLModel?
    private let ciContext: CIContext
    private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    init() {
        let options: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            .cacheIntermediates: false
        ]
        self.ciContext = CIContext(options: options)
    }

    var isModelAvailable: Bool {
        Bundle.main.url(forResource: Self.modelResourceName, withExtension: "mlmodelc") != nil
    }

    static func targetOutputSize(for size: CGSize, factor: AIUpscaleFactor) -> CGSize {
        guard size.width > 0, size.height > 0 else { return size }
        let desiredW = size.width * factor.multiplier
        let desiredH = size.height * factor.multiplier
        let longestDesired = max(desiredW, desiredH)
        if longestDesired <= maxOutputDimension {
            return CGSize(width: desiredW.rounded(), height: desiredH.rounded())
        }
        let clampScale = maxOutputDimension / longestDesired
        return CGSize(
            width: max(1, (desiredW * clampScale).rounded()),
            height: max(1, (desiredH * clampScale).rounded())
        )
    }

    func upscale(
        ciImage: CIImage,
        factor: AIUpscaleFactor,
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) throws -> CIImage {
        let model = try loadModel()
        let desc = model.modelDescription
        guard let inputName = desc.inputDescriptionsByName.keys.first,
              let outputName = desc.outputDescriptionsByName.keys.first else {
            throw NeuralUpscalerError.invalidTensorShape
        }

        let inputDesc = desc.inputDescriptionsByName[inputName]
        let isImageInput = inputDesc?.type == .image
        let inputDataType = inputDesc?.multiArrayConstraint?.dataType ?? .float16

        let normalizedInput = normalizeOrigin(of: ciImage)
        let originalSize = normalizedInput.extent.size
        guard originalSize.width > 0, originalSize.height > 0 else {
            throw NeuralUpscalerError.invalidSourceImage
        }

        let targetFinalSize = Self.targetOutputSize(for: originalSize, factor: factor)
        // Giới hạn kích thước đầu vào để bản 4x AI nằm gọn trong trần 4096px
        let maxInputForNative4x = Self.maxOutputDimension / CGFloat(Self.nativeScale)
        let longestOrig = max(originalSize.width, originalSize.height)
        let workingCI: CIImage
        if longestOrig > maxInputForNative4x {
            let preScale = maxInputForNative4x / longestOrig
            workingCI = scaleCIImage(normalizedInput, scaleX: preScale, scaleY: preScale)
        } else {
            workingCI = normalizedInput
        }

        let workExtent = workingCI.extent
        let srcW = max(1, Int(workExtent.width.rounded()))
        let srcH = max(1, Int(workExtent.height.rounded()))
        guard let srcCG = ciContext.createCGImage(workingCI, from: workExtent, format: .RGBA8, colorSpace: srgbColorSpace),
              let srcRGBA = extractRGBA8(from: srcCG, width: srcW, height: srcH) else {
            throw NeuralUpscalerError.invalidSourceImage
        }

        let dstW = srcW * Self.nativeScale
        let dstH = srcH * Self.nativeScale
        var dstRGBA = [UInt8](repeating: 255, count: dstW * dstH * 4)

        let step = Self.tileSize - 2 * Self.tilePad
        let cols = max(1, Int(ceil(Double(srcW) / Double(step))))
        let rows = max(1, Int(ceil(Double(srcH) / Double(step))))
        let totalTiles = cols * rows
        var completedTiles = 0
        onProgress?(0, totalTiles)

        for row in 0..<rows {
            for col in 0..<cols {
                if Task.isCancelled {
                    throw NeuralUpscalerError.cancelled
                }

                let coreX = col * step
                let coreY = row * step
                let coreW = min(step, srcW - coreX)
                let coreH = min(step, srcH - coreY)
                if coreW <= 0 || coreH <= 0 { continue }

                let patchOriginX = coreX - Self.tilePad
                let patchOriginY = coreY - Self.tilePad

                try autoreleasepool {
                    let outputProvider: MLFeatureProvider
                    if isImageInput {
                        let patchImage = makePaddedCGImage(
                            from: srcRGBA,
                            srcW: srcW,
                            srcH: srcH,
                            originX: patchOriginX,
                            originY: patchOriginY,
                            patchSize: Self.tileSize
                        )
                        guard let patchCG = patchImage else {
                            throw NeuralUpscalerError.invalidSourceImage
                        }
                        let featureValue = try MLFeatureValue(cgImage: patchCG, pixelsWide: Self.tileSize, pixelsHigh: Self.tileSize, pixelFormatType: kCVPixelFormatType_32BGRA)
                        let provider = try MLDictionaryFeatureProvider(dictionary: [inputName: featureValue])
                        outputProvider = try model.prediction(from: provider)
                    } else {
                        let inputArray = try buildInputMultiArray(
                            from: srcRGBA,
                            srcW: srcW,
                            srcH: srcH,
                            originX: patchOriginX,
                            originY: patchOriginY,
                            patchSize: Self.tileSize,
                            dataType: inputDataType
                        )
                        let provider = try MLDictionaryFeatureProvider(
                            dictionary: [inputName: MLFeatureValue(multiArray: inputArray)]
                        )
                        outputProvider = try model.prediction(from: provider)
                    }

                    guard let outFeature = outputProvider.featureValue(for: outputName) else {
                        throw NeuralUpscalerError.invalidTensorShape
                    }

                    if let outArray = outFeature.multiArrayValue {
                        try copyCorePatchFromMultiArray(
                            outArray,
                            into: &dstRGBA,
                            dstW: dstW,
                            dstH: dstH,
                            coreX: coreX,
                            coreY: coreY,
                            coreW: coreW,
                            coreH: coreH,
                            pad: Self.tilePad
                        )
                    } else if let outBuffer = outFeature.imageBufferValue {
                        try copyCorePatchFromPixelBuffer(
                            outBuffer,
                            into: &dstRGBA,
                            dstW: dstW,
                            dstH: dstH,
                            coreX: coreX,
                            coreY: coreY,
                            coreW: coreW,
                            coreH: coreH,
                            pad: Self.tilePad
                        )
                    } else {
                        throw NeuralUpscalerError.invalidTensorShape
                    }
                }

                completedTiles += 1
                onProgress?(completedTiles, totalTiles)
            }
        }

        guard let upscaledCG = makeCGImage(from: dstRGBA, width: dstW, height: dstH) else {
            throw NeuralUpscalerError.predictionFailed("Không thể tổng hợp ảnh đầu ra.")
        }

        let full4xCI = normalizeOrigin(of: CIImage(cgImage: upscaledCG))
        if abs(CGFloat(dstW) - targetFinalSize.width) > 1.5 || abs(CGFloat(dstH) - targetFinalSize.height) > 1.5 {
            let sx = targetFinalSize.width / CGFloat(dstW)
            let sy = targetFinalSize.height / CGFloat(dstH)
            return normalizeOrigin(of: scaleCIImage(full4xCI, scaleX: sx, scaleY: sy))
        }
        return full4xCI
    }

    private func loadModel() throws -> MLModel {
        lock.lock()
        defer { lock.unlock() }
        if let cachedModel {
            return cachedModel
        }
        guard let modelURL = Bundle.main.url(forResource: Self.modelResourceName, withExtension: "mlmodelc") else {
            throw NeuralUpscalerError.modelNotFound
        }
        do {
            let config = MLModelConfiguration()
            config.computeUnits = .all
            let model = try MLModel(contentsOf: modelURL, configuration: config)
            self.cachedModel = model
            return model
        } catch {
            throw NeuralUpscalerError.failedToLoadModel(error.localizedDescription)
        }
    }

    private func buildInputMultiArray(
        from srcRGBA: [UInt8],
        srcW: Int,
        srcH: Int,
        originX: Int,
        originY: Int,
        patchSize: Int,
        dataType: MLMultiArrayDataType
    ) throws -> MLMultiArray {
        let shape: [NSNumber] = [1, 3, NSNumber(value: patchSize), NSNumber(value: patchSize)]
        let array = try MLMultiArray(shape: shape, dataType: dataType)
        let strides = array.strides.map { $0.intValue }
        guard strides.count >= 4 else {
            throw NeuralUpscalerError.invalidTensorShape
        }
        let cStride = strides[1]
        let yStride = strides[2]
        let xStride = strides[3]

        let inv255: Float = 1.0 / 255.0

        switch dataType {
        case .float16:
            #if arch(arm64)
            let ptr = array.dataPointer.assumingMemoryBound(to: Float16.self)
            for py in 0..<patchSize {
                let sy = min(max(originY + py, 0), srcH - 1)
                for px in 0..<patchSize {
                    let sx = min(max(originX + px, 0), srcW - 1)
                    let idx = (sy * srcW + sx) * 4
                    let base = py * yStride + px * xStride
                    ptr[base] = Float16(Float(srcRGBA[idx]) * inv255)
                    ptr[cStride + base] = Float16(Float(srcRGBA[idx + 1]) * inv255)
                    ptr[2 * cStride + base] = Float16(Float(srcRGBA[idx + 2]) * inv255)
                }
            }
            #else
            let ptr = array.dataPointer.assumingMemoryBound(to: UInt16.self)
            for py in 0..<patchSize {
                let sy = min(max(originY + py, 0), srcH - 1)
                for px in 0..<patchSize {
                    let sx = min(max(originX + px, 0), srcW - 1)
                    let idx = (sy * srcW + sx) * 4
                    let base = py * yStride + px * xStride
                    ptr[base] = floatToHalfBits(Float(srcRGBA[idx]) * inv255)
                    ptr[cStride + base] = floatToHalfBits(Float(srcRGBA[idx + 1]) * inv255)
                    ptr[2 * cStride + base] = floatToHalfBits(Float(srcRGBA[idx + 2]) * inv255)
                }
            }
            #endif

        case .float32:
            let ptr = array.dataPointer.assumingMemoryBound(to: Float.self)
            for py in 0..<patchSize {
                let sy = min(max(originY + py, 0), srcH - 1)
                for px in 0..<patchSize {
                    let sx = min(max(originX + px, 0), srcW - 1)
                    let idx = (sy * srcW + sx) * 4
                    let base = py * yStride + px * xStride
                    ptr[base] = Float(srcRGBA[idx]) * inv255
                    ptr[cStride + base] = Float(srcRGBA[idx + 1]) * inv255
                    ptr[2 * cStride + base] = Float(srcRGBA[idx + 2]) * inv255
                }
            }

        default:
            for py in 0..<patchSize {
                let sy = min(max(originY + py, 0), srcH - 1)
                for px in 0..<patchSize {
                    let sx = min(max(originX + px, 0), srcW - 1)
                    let idx = (sy * srcW + sx) * 4
                    array[[0, 0, NSNumber(value: py), NSNumber(value: px)]] = NSNumber(value: Float(srcRGBA[idx]) * inv255)
                    array[[0, 1, NSNumber(value: py), NSNumber(value: px)]] = NSNumber(value: Float(srcRGBA[idx + 1]) * inv255)
                    array[[0, 2, NSNumber(value: py), NSNumber(value: px)]] = NSNumber(value: Float(srcRGBA[idx + 2]) * inv255)
                }
            }
        }

        return array
    }

    private func copyCorePatchFromMultiArray(
        _ array: MLMultiArray,
        into dstRGBA: inout [UInt8],
        dstW: Int,
        dstH: Int,
        coreX: Int,
        coreY: Int,
        coreW: Int,
        coreH: Int,
        pad: Int
    ) throws {
        let strides = array.strides.map { $0.intValue }
        let shape = array.shape.map { $0.intValue }
        guard shape.count >= 4, strides.count >= 4 else {
            throw NeuralUpscalerError.invalidTensorShape
        }

        let cStride = strides[1]
        let yStride = strides[2]
        let xStride = strides[3]

        let scale = Self.nativeScale
        let outCoreW = coreW * scale
        let outCoreH = coreH * scale
        let outPad = pad * scale
        let dstStartX = coreX * scale
        let dstStartY = coreY * scale

        switch array.dataType {
        case .float16:
            #if arch(arm64)
            let ptr = array.dataPointer.assumingMemoryBound(to: Float16.self)
            for oy in 0..<outCoreH {
                let dy = dstStartY + oy
                if dy >= dstH { break }
                let sy = outPad + oy
                for ox in 0..<outCoreW {
                    let dx = dstStartX + ox
                    if dx >= dstW { break }
                    let sx = outPad + ox
                    let srcBase = sy * yStride + sx * xStride
                    let dstIdx = (dy * dstW + dx) * 4
                    dstRGBA[dstIdx] = clampByte(Float(ptr[srcBase]) * 255.0)
                    dstRGBA[dstIdx + 1] = clampByte(Float(ptr[cStride + srcBase]) * 255.0)
                    dstRGBA[dstIdx + 2] = clampByte(Float(ptr[2 * cStride + srcBase]) * 255.0)
                    dstRGBA[dstIdx + 3] = 255
                }
            }
            #else
            let ptr = array.dataPointer.assumingMemoryBound(to: UInt16.self)
            for oy in 0..<outCoreH {
                let dy = dstStartY + oy
                if dy >= dstH { break }
                let sy = outPad + oy
                for ox in 0..<outCoreW {
                    let dx = dstStartX + ox
                    if dx >= dstW { break }
                    let sx = outPad + ox
                    let srcBase = sy * yStride + sx * xStride
                    let dstIdx = (dy * dstW + dx) * 4
                    dstRGBA[dstIdx] = clampByte(halfBitsToFloat(ptr[srcBase]) * 255.0)
                    dstRGBA[dstIdx + 1] = clampByte(halfBitsToFloat(ptr[cStride + srcBase]) * 255.0)
                    dstRGBA[dstIdx + 2] = clampByte(halfBitsToFloat(ptr[2 * cStride + srcBase]) * 255.0)
                    dstRGBA[dstIdx + 3] = 255
                }
            }
            #endif

        case .float32:
            let ptr = array.dataPointer.assumingMemoryBound(to: Float.self)
            for oy in 0..<outCoreH {
                let dy = dstStartY + oy
                if dy >= dstH { break }
                let sy = outPad + oy
                for ox in 0..<outCoreW {
                    let dx = dstStartX + ox
                    if dx >= dstW { break }
                    let sx = outPad + ox
                    let srcBase = sy * yStride + sx * xStride
                    let dstIdx = (dy * dstW + dx) * 4
                    dstRGBA[dstIdx] = clampByte(ptr[srcBase] * 255.0)
                    dstRGBA[dstIdx + 1] = clampByte(ptr[cStride + srcBase] * 255.0)
                    dstRGBA[dstIdx + 2] = clampByte(ptr[2 * cStride + srcBase] * 255.0)
                    dstRGBA[dstIdx + 3] = 255
                }
            }

        default:
            for oy in 0..<outCoreH {
                let dy = dstStartY + oy
                if dy >= dstH { break }
                let sy = outPad + oy
                for ox in 0..<outCoreW {
                    let dx = dstStartX + ox
                    if dx >= dstW { break }
                    let sx = outPad + ox
                    let r = array[[0, 0, NSNumber(value: sy), NSNumber(value: sx)]].floatValue
                    let g = array[[0, 1, NSNumber(value: sy), NSNumber(value: sx)]].floatValue
                    let b = array[[0, 2, NSNumber(value: sy), NSNumber(value: sx)]].floatValue
                    let dstIdx = (dy * dstW + dx) * 4
                    dstRGBA[dstIdx] = clampByte(r * 255.0)
                    dstRGBA[dstIdx + 1] = clampByte(g * 255.0)
                    dstRGBA[dstIdx + 2] = clampByte(b * 255.0)
                    dstRGBA[dstIdx + 3] = 255
                }
            }
        }
    }

    private func copyCorePatchFromPixelBuffer(
        _ buffer: CVPixelBuffer,
        into dstRGBA: inout [UInt8],
        dstW: Int,
        dstH: Int,
        coreX: Int,
        coreY: Int,
        coreW: Int,
        coreH: Int,
        pad: Int
    ) throws {
        let outCI = CIImage(cvPixelBuffer: buffer)
        let width = Int(outCI.extent.width)
        let height = Int(outCI.extent.height)
        guard let cg = ciContext.createCGImage(outCI, from: outCI.extent, format: .RGBA8, colorSpace: srgbColorSpace),
              let patchBytes = extractRGBA8(from: cg, width: width, height: height) else {
            throw NeuralUpscalerError.invalidTensorShape
        }

        let scale = Self.nativeScale
        let outCoreW = coreW * scale
        let outCoreH = coreH * scale
        let outPad = pad * scale
        let dstStartX = coreX * scale
        let dstStartY = coreY * scale

        for oy in 0..<outCoreH {
            let dy = dstStartY + oy
            let sy = outPad + oy
            if dy >= dstH || sy >= height { break }
            for ox in 0..<outCoreW {
                let dx = dstStartX + ox
                let sx = outPad + ox
                if dx >= dstW || sx >= width { break }
                let sIdx = (sy * width + sx) * 4
                let dIdx = (dy * dstW + dx) * 4
                dstRGBA[dIdx] = patchBytes[sIdx]
                dstRGBA[dIdx + 1] = patchBytes[sIdx + 1]
                dstRGBA[dIdx + 2] = patchBytes[sIdx + 2]
                dstRGBA[dIdx + 3] = 255
            }
        }
    }

    private func makePaddedCGImage(
        from srcRGBA: [UInt8],
        srcW: Int,
        srcH: Int,
        originX: Int,
        originY: Int,
        patchSize: Int
    ) -> CGImage? {
        var patch = [UInt8](repeating: 255, count: patchSize * patchSize * 4)
        for py in 0..<patchSize {
            let sy = min(max(originY + py, 0), srcH - 1)
            for px in 0..<patchSize {
                let sx = min(max(originX + px, 0), srcW - 1)
                let sIdx = (sy * srcW + sx) * 4
                let pIdx = (py * patchSize + px) * 4
                patch[pIdx] = srcRGBA[sIdx]
                patch[pIdx + 1] = srcRGBA[sIdx + 1]
                patch[pIdx + 2] = srcRGBA[sIdx + 2]
                patch[pIdx + 3] = 255
            }
        }
        return makeCGImage(from: patch, width: patchSize, height: patchSize)
    }

    private func extractRGBA8(from cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: srgbColorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }

    private func makeCGImage(from rgba: [UInt8], width: Int, height: Int) -> CGImage? {
        let data = Data(rgba)
        guard let provider = CGDataProvider(data: data as CFData) else {
            return nil
        }
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: srgbColorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    private func normalizeOrigin(of image: CIImage) -> CIImage {
        let extent = image.extent
        guard !extent.isEmpty else { return image }
        if extent.origin.x == 0 && extent.origin.y == 0 {
            return image
        }
        return image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }

    private func scaleCIImage(_ image: CIImage, scaleX: CGFloat, scaleY: CGFloat) -> CIImage {
        let filter = CIFilter.lanczosScaleTransform()
        filter.inputImage = image
        filter.scale = Float(scaleY)
        filter.aspectRatio = Float(scaleX / max(scaleY, 0.0001))
        return filter.outputImage ?? image
    }

    @inline(__always)
    private func clampByte(_ value: Float) -> UInt8 {
        if value <= 0.0 { return 0 }
        if value >= 255.0 { return 255 }
        return UInt8(value.rounded())
    }

    private func floatToHalfBits(_ value: Float) -> UInt16 {
        let bits = value.bitPattern
        let sign = UInt16((bits >> 16) & 0x8000)
        let exp = Int((bits >> 23) & 0xFF) - 127 + 15
        let mantissa = bits & 0x7FFFFF
        if exp <= 0 {
            return sign
        }
        if exp >= 31 {
            return sign | 0x7C00
        }
        return sign | UInt16(exp << 10) | UInt16(mantissa >> 13)
    }

    private func halfBitsToFloat(_ half: UInt16) -> Float {
        let sign = UInt32(half & 0x8000) << 16
        let exp = UInt32((half >> 10) & 0x1F)
        let mantissa = UInt32(half & 0x03FF)
        if exp == 0 {
            if mantissa == 0 {
                return Float(bitPattern: sign)
            }
            var m = mantissa
            var e: UInt32 = 113
            while (m & 0x0400) == 0 {
                m <<= 1
                e -= 1
            }
            m &= 0x03FF
            return Float(bitPattern: sign | (e << 23) | (m << 13))
        }
        if exp == 31 {
            return Float(bitPattern: sign | 0x7F800000 | (mantissa << 13))
        }
        let fExp = (exp + 112) << 23
        return Float(bitPattern: sign | fExp | (mantissa << 13))
    }
}
