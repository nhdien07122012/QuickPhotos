import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

struct HistogramData: Equatable, Sendable {
    let red: [Float]
    let green: [Float]
    let blue: [Float]

    static let empty = HistogramData(red: [], green: [], blue: [])
}

final class PhotoEditorEngine: @unchecked Sendable {
    static let shared = PhotoEditorEngine()

    private let context: CIContext
    private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    init() {
        let options: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB) ?? CGColorSpaceCreateDeviceRGB(),
            .cacheIntermediates: false
        ]
        if let metalDevice = MTLCreateSystemDefaultDevice() {
            self.context = CIContext(mtlDevice: metalDevice, options: options)
        } else {
            self.context = CIContext(options: options)
        }
    }

    func makeSourceCIImage(from data: Data) -> CIImage? {
        CIImage(data: data, options: [.applyOrientationProperty: true])
    }

    func makeProxyImage(from ciImage: CIImage, maxDimension: CGFloat = 1400) -> CIImage {
        let extent = ciImage.extent
        let longestSide = max(extent.width, extent.height)
        guard longestSide > maxDimension, longestSide > 0 else {
            return ciImage
        }

        let scale = maxDimension / longestSide
        let filter = CIFilter.lanczosScaleTransform()
        filter.inputImage = ciImage
        filter.scale = Float(scale)
        filter.aspectRatio = 1.0
        return filter.outputImage ?? ciImage
    }

    func rasterizeProxyImage(from ciImage: CIImage, maxDimension: CGFloat = 1400) -> CIImage {
        autoreleasepool {
            let scaled = normalizeOrigin(of: makeProxyImage(from: ciImage, maxDimension: maxDimension))
            let extent = scaled.extent
            guard !extent.isEmpty,
                  let cgImage = context.createCGImage(scaled, from: extent, format: .RGBA8, colorSpace: srgbColorSpace) else {
                return scaled
            }
            return normalizeOrigin(of: CIImage(cgImage: cgImage))
        }
    }

    func apply(
        _ parameters: EditParameters,
        to inputImage: CIImage,
        subjectMask: CIImage? = nil,
        skinProtectionMask: CIImage? = nil,
        fastDraft: Bool = false
    ) -> CIImage {
        var current = applyCropTransform(parameters.crop, to: inputImage)
        let targetExtent = current.extent

        guard !parameters.isIdentity else {
            return current
        }

        if abs(parameters.exposure) > 0.0001 {
            let exposure = CIFilter.exposureAdjust()
            exposure.inputImage = current
            exposure.ev = Float(parameters.exposure)
            if let output = exposure.outputImage {
                current = output
            }
        }

        if abs(parameters.brilliance) > 0.0001 {
            let hs = CIFilter.highlightShadowAdjust()
            hs.inputImage = current
            hs.shadowAmount = Float(parameters.brilliance * 0.45)
            hs.highlightAmount = parameters.brilliance > 0
                ? Float(max(0.55, 1.0 - parameters.brilliance * 0.25))
                : 1.0
            if let output = hs.outputImage {
                current = output
            }

            let midControls = CIFilter.colorControls()
            midControls.inputImage = current
            midControls.brightness = Float(parameters.brilliance * 0.12)
            midControls.contrast = Float(1.0 + parameters.brilliance * 0.14)
            if let output = midControls.outputImage {
                current = output
            }
        }

        if abs(parameters.highlights) > 0.0001 || abs(parameters.shadows) > 0.0001 {
            let highlightShadow = CIFilter.highlightShadowAdjust()
            highlightShadow.inputImage = current
            highlightShadow.shadowAmount = Float(parameters.shadows)
            highlightShadow.highlightAmount = parameters.highlights < 0 ? Float(1.0 + parameters.highlights) : 1.0
            if let output = highlightShadow.outputImage {
                current = output
            }

            if parameters.highlights > 0.0001 {
                let toneCurve = CIFilter.toneCurve()
                toneCurve.inputImage = current
                toneCurve.point0 = CGPoint(x: 0.0, y: 0.0)
                toneCurve.point1 = CGPoint(x: 0.25, y: 0.25)
                toneCurve.point2 = CGPoint(x: 0.5, y: 0.5)
                toneCurve.point3 = CGPoint(x: 0.75, y: min(0.95, 0.75 + parameters.highlights * 0.14))
                toneCurve.point4 = CGPoint(x: 1.0, y: 1.0)
                if let output = toneCurve.outputImage {
                    current = output
                }
            }
        }

        // Hợp nhất Điểm trắng, Điểm đen, Đường cong sắc độ và Phai màu phim (Fade) qua CIToneCurve
        if abs(parameters.whites) > 0.0001 ||
            abs(parameters.blacks) > 0.0001 ||
            abs(parameters.curveShadows) > 0.0001 ||
            abs(parameters.curveMidtones) > 0.0001 ||
            abs(parameters.curveHighlights) > 0.0001 ||
            parameters.fade > 0.0001 {
            let y0 = min(max(parameters.fade * 0.18 + max(0.0, parameters.blacks) * 0.06, 0.0), 0.25)
            let x0 = min(max(parameters.blacks < 0 ? (-parameters.blacks * 0.12) : 0.0, 0.0), 0.18)

            let y4 = min(max(1.0 + min(0.0, parameters.whites) * 0.12, 0.78), 1.0)
            let x4 = min(max(parameters.whites > 0 ? (1.0 - parameters.whites * 0.12) : 1.0, 0.82), 1.0)

            let y1 = min(max(0.25 + parameters.curveShadows * 0.14 + parameters.blacks * 0.08 + parameters.fade * 0.10, y0 + 0.02), 0.55)
            let y2 = min(max(0.50 + parameters.curveMidtones * 0.18, y1 + 0.03), 0.82)
            let y3 = min(max(0.75 + parameters.curveHighlights * 0.14 + parameters.whites * 0.08, y2 + 0.03), y4 - 0.02)

            let toneCurve = CIFilter.toneCurve()
            toneCurve.inputImage = current
            toneCurve.point0 = CGPoint(x: x0, y: y0)
            toneCurve.point1 = CGPoint(x: 0.25, y: y1)
            toneCurve.point2 = CGPoint(x: 0.50, y: y2)
            toneCurve.point3 = CGPoint(x: 0.75, y: y3)
            toneCurve.point4 = CGPoint(x: x4, y: y4)
            if let output = toneCurve.outputImage {
                current = output
            }
        }

        if abs(parameters.dehaze) > 0.0001 {
            let dehazeControls = CIFilter.colorControls()
            dehazeControls.inputImage = current
            dehazeControls.contrast = Float(1.0 + parameters.dehaze * 0.28)
            dehazeControls.brightness = Float(-parameters.dehaze * 0.06)
            dehazeControls.saturation = Float(max(0.2, 1.0 + parameters.dehaze * 0.22))
            if let output = dehazeControls.outputImage {
                current = output
            }
        }

        if abs(parameters.contrast) > 0.0001 ||
            abs(parameters.brightness) > 0.0001 ||
            abs(parameters.saturation) > 0.0001 {
            let colorControls = CIFilter.colorControls()
            colorControls.inputImage = current
            colorControls.contrast = Float(1.0 + parameters.contrast * 0.5)
            colorControls.brightness = Float(parameters.brightness * 0.35)
            colorControls.saturation = Float(max(0.0, 1.0 + parameters.saturation))
            if let output = colorControls.outputImage {
                current = output
            }
        }

        if abs(parameters.warmth) > 0.0001 || abs(parameters.tint) > 0.0001 {
            let tempAndTint = CIFilter.temperatureAndTint()
            tempAndTint.inputImage = current
            tempAndTint.neutral = CIVector(x: 6500.0 + parameters.warmth * 2500.0, y: parameters.tint * 100.0)
            tempAndTint.targetNeutral = CIVector(x: 6500.0, y: 0.0)
            if let output = tempAndTint.outputImage {
                current = output
            }
        }

        if abs(parameters.vibrance) > 0.0001 {
            let vibrance = CIFilter.vibrance()
            vibrance.inputImage = current
            vibrance.amount = Float(parameters.vibrance)
            if let output = vibrance.outputImage {
                current = output
            }
        }

        if !parameters.hslMix.isIdentity || !parameters.colorGrading.isIdentity {
            let cubeDimension = fastDraft ? ColorCubeBuilder.fastDimension : ColorCubeBuilder.dimension
            let cubeData = ColorCubeBuilder.cubeData(
                hsl: parameters.hslMix,
                grading: parameters.colorGrading,
                dimension: cubeDimension
            )
            let cubeFilter = CIFilter.colorCubeWithColorSpace()
            cubeFilter.inputImage = current
            cubeFilter.cubeDimension = Float(cubeDimension)
            cubeFilter.cubeData = cubeData
            cubeFilter.colorSpace = srgbColorSpace
            if let output = cubeFilter.outputImage {
                current = output
            }
        }

        if parameters.skin.isActive {
            current = applySkinRetouch(
                parameters.skin,
                to: current.cropped(to: targetExtent),
                rawSubjectMask: subjectMask,
                rawProtectionMask: skinProtectionMask,
                crop: parameters.crop,
                fastDraft: fastDraft
            )
        }

        if abs(parameters.clarity) > 0.0001 {
            let unsharp = CIFilter.unsharpMask()
            unsharp.inputImage = current
            unsharp.radius = 28.0
            unsharp.intensity = Float(parameters.clarity * 0.55)
            if let output = unsharp.outputImage {
                current = output
            }
        }

        if !fastDraft && parameters.noiseReduction > 0.0001 {
            let nr = CIFilter.noiseReduction()
            nr.inputImage = current
            nr.noiseLevel = Float(parameters.noiseReduction * 0.05)
            nr.sharpness = 0.4
            if let output = nr.outputImage {
                current = output
            }
        }

        if parameters.sharpness > 0.0001 {
            let sharpen = CIFilter.sharpenLuminance()
            sharpen.inputImage = current
            sharpen.sharpness = Float(parameters.sharpness * 1.2)
            if let output = sharpen.outputImage {
                current = output
            }
        }

        if parameters.definition > 0.0001 {
            let defMask = CIFilter.unsharpMask()
            defMask.inputImage = current
            defMask.radius = 12.0
            defMask.intensity = Float(parameters.definition * 0.65)
            if let output = defMask.outputImage {
                current = output
            }
        }

        if abs(parameters.vignette) > 0.0001 {
            let vignette = CIFilter.vignette()
            vignette.inputImage = current
            vignette.intensity = Float(parameters.vignette * 1.8)
            vignette.radius = 1.5
            if let output = vignette.outputImage {
                current = output
            }
        }

        if parameters.grain > 0.0001, let grained = applyFilmGrain(to: current, extent: targetExtent, amount: parameters.grain) {
            current = grained
        }

        current = current.cropped(to: targetExtent)

        if parameters.background.isActive, let subjectMask {
            current = applyBackground(
                parameters.background,
                to: current,
                rawMask: subjectMask,
                crop: parameters.crop
            )
        }

        return current
    }

    func applyBackground(
        _ bg: BackgroundEditParameters,
        to editedImage: CIImage,
        rawMask: CIImage,
        crop: CropTransform
    ) -> CIImage {
        let targetExtent = editedImage.extent
        guard bg.isActive, !targetExtent.isEmpty else {
            return editedImage
        }

        var mask = alignMask(rawMask, crop: crop, to: targetExtent)

        let longestSide = max(targetExtent.width, targetExtent.height)
        let resolutionScale = max(longestSide / 1400.0, 0.25)

        if bg.edgeFeather > 0.001 {
            let feather = CIFilter.gaussianBlur()
            feather.inputImage = mask.clampedToExtent()
            feather.radius = Float(bg.edgeFeather * 6.0 * resolutionScale)
            if let softened = feather.outputImage {
                mask = softened.cropped(to: targetExtent)
            }
        }

        let backgroundImage: CIImage
        switch bg.mode {
        case .original:
            return editedImage

        case .blur:
            var bgCurrent = editedImage
            if abs(bg.backgroundExposure) > 0.001 {
                let exposure = CIFilter.exposureAdjust()
                exposure.inputImage = bgCurrent
                exposure.ev = Float(bg.backgroundExposure)
                if let output = exposure.outputImage {
                    bgCurrent = output
                }
            }
            if abs(bg.backgroundSaturation) > 0.001 {
                let colorControls = CIFilter.colorControls()
                colorControls.inputImage = bgCurrent
                colorControls.saturation = Float(max(0.0, 1.0 + bg.backgroundSaturation))
                if let output = colorControls.outputImage {
                    bgCurrent = output
                }
            }
            if bg.blurRadius > 0.001 {
                let blur = CIFilter.gaussianBlur()
                blur.inputImage = bgCurrent.clampedToExtent()
                blur.radius = Float(bg.blurRadius * 36.0 * resolutionScale)
                if let blurred = blur.outputImage {
                    bgCurrent = blurred.cropped(to: targetExtent)
                }
            }
            backgroundImage = bgCurrent

        case .transparent:
            backgroundImage = CIImage(color: .clear).cropped(to: targetExtent)

        case .solidColor:
            backgroundImage = CIImage(color: bg.solidColor.ciColor).cropped(to: targetExtent)
        }

        let blend = CIFilter.blendWithMask()
        blend.inputImage = editedImage
        blend.backgroundImage = backgroundImage
        blend.maskImage = mask
        return blend.outputImage?.cropped(to: targetExtent) ?? editedImage
    }

    private func alignMask(_ rawMask: CIImage, crop: CropTransform, to targetExtent: CGRect) -> CIImage {
        var mask = applyCropTransform(crop, to: rawMask)
        if !mask.extent.isEmpty && mask.extent.size != targetExtent.size {
            let sx = targetExtent.width / mask.extent.width
            let sy = targetExtent.height / mask.extent.height
            mask = mask.transformed(
                by: CGAffineTransform(scaleX: sx, y: sy)
            )
        }
        return normalizeOrigin(of: mask).cropped(to: targetExtent)
    }

    private func applySkinRetouch(
        _ skin: SkinRetouchParameters,
        to image: CIImage,
        rawSubjectMask: CIImage?,
        rawProtectionMask: CIImage?,
        crop: CropTransform,
        fastDraft: Bool
    ) -> CIImage {
        let targetExtent = image.extent
        guard skin.isActive, !targetExtent.isEmpty else {
            return image
        }

        let longestSide = max(targetExtent.width, targetExtent.height)
        let resScale = max(longestSide / 1400.0, 0.25)

        var skinMask = SkinRetouchMaskBuilder.skinColorMask(for: image, colorSpace: srgbColorSpace)

        let maskBlur = CIFilter.gaussianBlur()
        maskBlur.inputImage = skinMask.clampedToExtent()
        maskBlur.radius = Float(2.2 * resScale)
        if let softened = maskBlur.outputImage {
            skinMask = softened.cropped(to: targetExtent)
        }

        if let rawSubjectMask {
            let alignedSubject = alignMask(rawSubjectMask, crop: crop, to: targetExtent)
            let multiply = CIFilter.multiplyCompositing()
            multiply.inputImage = alignedSubject
            multiply.backgroundImage = skinMask
            if let combined = multiply.outputImage {
                skinMask = combined.cropped(to: targetExtent)
            }
        }

        if skin.protectEyesAndLips, let rawProtectionMask {
            let alignedProtection = alignMask(rawProtectionMask, crop: crop, to: targetExtent)
            let multiply = CIFilter.multiplyCompositing()
            multiply.inputImage = alignedProtection
            multiply.backgroundImage = skinMask
            if let combined = multiply.outputImage {
                skinMask = combined.cropped(to: targetExtent)
            }
        }

        skinMask = skinMask.cropped(to: targetExtent)

        var retouched = image

        if skin.smoothness > 0.0001 {
            let s = min(max(skin.smoothness, 0.0), 1.0)
            var smoothed = retouched

            if !fastDraft {
                let nr = CIFilter.noiseReduction()
                nr.inputImage = smoothed
                nr.noiseLevel = Float(0.015 + s * 0.035)
                nr.sharpness = 0.25
                if let output = nr.outputImage {
                    smoothed = output
                }
            }

            let blur = CIFilter.gaussianBlur()
            blur.inputImage = smoothed.clampedToExtent()
            blur.radius = fastDraft
                ? Float((3.0 + s * 7.5) * resScale)
                : Float((3.0 + s * 8.5) * resScale)
            if let blurred = blur.outputImage {
                smoothed = blurred.cropped(to: targetExtent)
            }

            let alphaScale = CIFilter.colorMatrix()
            alphaScale.inputImage = smoothed
            alphaScale.aVector = CIVector(x: 0, y: 0, z: 0, w: CGFloat(s * 0.72))
            if let blendedSource = alphaScale.outputImage {
                let over = CIFilter.sourceOverCompositing()
                over.inputImage = blendedSource
                over.backgroundImage = retouched
                if let combined = over.outputImage {
                    retouched = combined.cropped(to: targetExtent)
                }
            }

            if !fastDraft {
                let textureRestore = CIFilter.unsharpMask()
                textureRestore.inputImage = retouched
                textureRestore.radius = Float(1.5 * resScale)
                textureRestore.intensity = Float(s * 0.10)
                if let output = textureRestore.outputImage {
                    retouched = output.cropped(to: targetExtent)
                }
            }
        }

        if skin.whitening > 0.0001 {
            let w = min(max(skin.whitening, 0.0), 1.0)

            let gamma = CIFilter.gammaAdjust()
            gamma.inputImage = retouched
            gamma.power = Float(1.0 - w * 0.26)
            if let output = gamma.outputImage {
                retouched = output
            }

            let controls = CIFilter.colorControls()
            controls.inputImage = retouched
            controls.saturation = Float(1.0 - w * 0.16)
            controls.brightness = Float(w * 0.035)
            controls.contrast = Float(1.0 - w * 0.04)
            if let output = controls.outputImage {
                retouched = output
            }

            let coolShift = CIFilter.colorMatrix()
            coolShift.inputImage = retouched
            coolShift.bVector = CIVector(x: 0, y: 0, z: CGFloat(1.0 + w * 0.045), w: 0)
            if let output = coolShift.outputImage {
                retouched = output
            }
        }

        if skin.rosy > 0.0001 {
            let r = min(max(skin.rosy, 0.0), 1.0)
            let rosyMatrix = CIFilter.colorMatrix()
            rosyMatrix.inputImage = retouched
            rosyMatrix.rVector = CIVector(x: CGFloat(1.0 + r * 0.055), y: 0, z: 0, w: 0)
            rosyMatrix.gVector = CIVector(x: 0, y: CGFloat(1.0 - r * 0.015), z: 0, w: 0)
            rosyMatrix.bVector = CIVector(x: 0, y: 0, z: CGFloat(1.0 + r * 0.018), w: 0)
            if let output = rosyMatrix.outputImage {
                retouched = output
            }
        }

        let blend = CIFilter.blendWithMask()
        blend.inputImage = retouched.cropped(to: targetExtent)
        blend.backgroundImage = image
        blend.maskImage = skinMask
        return blend.outputImage?.cropped(to: targetExtent) ?? image
    }

    func applyCropTransform(_ crop: CropTransform, to inputImage: CIImage) -> CIImage {
        guard !crop.isIdentity else {
            return normalizeOrigin(of: inputImage)
        }

        var image = normalizeOrigin(of: inputImage)
        var extent = image.extent

        if crop.flipHorizontal {
            let t = CGAffineTransform(translationX: extent.width, y: 0).scaledBy(x: -1, y: 1)
            image = normalizeOrigin(of: image.transformed(by: t))
            extent = image.extent
        }

        if crop.flipVertical {
            let t = CGAffineTransform(translationX: 0, y: extent.height).scaledBy(x: 1, y: -1)
            image = normalizeOrigin(of: image.transformed(by: t))
            extent = image.extent
        }

        let turns = ((crop.quarterTurns % 4) + 4) % 4
        if turns > 0 {
            let angle = CGFloat(turns) * (.pi / 2.0)
            image = normalizeOrigin(of: image.transformed(by: CGAffineTransform(rotationAngle: -angle)))
            extent = image.extent
        }

        if abs(crop.straightenDegrees) > 0.01 {
            let rad = CGFloat(crop.straightenDegrees) * .pi / 180.0
            let w = extent.width
            let h = extent.height
            let cx = extent.midX
            let cy = extent.midY
            let sinA = abs(sin(rad))
            let cosA = abs(cos(rad))
            // Hệ số zoom vừa đủ để không lộ góc đen khi xoay nghiêng
            let scaleX = (w * cosA + h * sinA) / max(w, 1)
            let scaleY = (w * sinA + h * cosA) / max(h, 1)
            let safeScale = max(scaleX, scaleY)

            let transform = CGAffineTransform(translationX: cx, y: cy)
                .rotated(by: -rad)
                .scaledBy(x: safeScale, y: safeScale)
                .translatedBy(x: -cx, y: -cy)
            image = image.transformed(by: transform).cropped(to: extent)
            image = normalizeOrigin(of: image)
            extent = image.extent
        }

        if let targetRatio = crop.aspectRatio.numericRatio, targetRatio > 0, extent.height > 0 {
            let currentRatio = extent.width / extent.height
            var cropRect = extent
            if currentRatio > targetRatio {
                let newWidth = extent.height * targetRatio
                cropRect.origin.x += (extent.width - newWidth) * 0.5
                cropRect.size.width = newWidth
            } else if currentRatio < targetRatio {
                let newHeight = extent.width / targetRatio
                cropRect.origin.y += (extent.height - newHeight) * 0.5
                cropRect.size.height = newHeight
            }
            image = normalizeOrigin(of: image.cropped(to: cropRect.integral))
        }

        return image
    }

    func renderCGImage(from processedCIImage: CIImage) -> CGImage? {
        let extent = processedCIImage.extent
        guard !extent.isEmpty else {
            return nil
        }
        return context.createCGImage(processedCIImage, from: extent, format: .RGBA8, colorSpace: srgbColorSpace)
    }

    func renderCGImage(
        from ciImage: CIImage,
        parameters: EditParameters,
        subjectMask: CIImage? = nil,
        skinProtectionMask: CIImage? = nil
    ) -> CGImage? {
        let processed = apply(
            parameters,
            to: ciImage,
            subjectMask: subjectMask,
            skinProtectionMask: skinProtectionMask
        )
        return renderCGImage(from: processed)
    }

    func renderUIImage(
        from ciImage: CIImage,
        parameters: EditParameters,
        subjectMask: CIImage? = nil,
        skinProtectionMask: CIImage? = nil
    ) -> UIImage? {
        guard let cgImage = renderCGImage(
            from: ciImage,
            parameters: parameters,
            subjectMask: subjectMask,
            skinProtectionMask: skinProtectionMask
        ) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    func renderPresetThumbnail(from proxyCIImage: CIImage, parameters: EditParameters, size: CGFloat = 120) -> UIImage? {
        let thumbSource = makeProxyImage(from: proxyCIImage, maxDimension: size)
        var thumbParams = parameters
        thumbParams.crop = .identity
        return renderUIImage(from: thumbSource, parameters: thumbParams)
    }

    func computeHistogram(from ciImage: CIImage, binCount: Int = 64) -> HistogramData {
        let extent = ciImage.extent
        guard !extent.isEmpty, binCount > 4 else { return .empty }

        let filter = CIFilter.areaHistogram()
        filter.inputImage = ciImage
        filter.extent = extent
        filter.count = binCount
        filter.scale = 1.0
        guard let histImage = filter.outputImage else { return .empty }

        var buffer = [Float](repeating: 0, count: binCount * 4)
        context.render(
            histImage,
            toBitmap: &buffer,
            rowBytes: binCount * 4 * MemoryLayout<Float>.size,
            bounds: CGRect(x: 0, y: 0, width: binCount, height: 1),
            format: .RGBAf,
            colorSpace: srgbColorSpace
        )

        var rBins = [Float](repeating: 0, count: binCount)
        var gBins = [Float](repeating: 0, count: binCount)
        var bBins = [Float](repeating: 0, count: binCount)
        var maxPeak: Float = 0.0001

        for i in 0..<binCount {
            let r = buffer[i * 4]
            let g = buffer[i * 4 + 1]
            let b = buffer[i * 4 + 2]
            rBins[i] = r
            gBins[i] = g
            bBins[i] = b
            maxPeak = max(maxPeak, r, g, b)
        }

        for i in 0..<binCount {
            rBins[i] = min(max(rBins[i] / maxPeak, 0), 1)
            gBins[i] = min(max(gBins[i] / maxPeak, 0), 1)
            bBins[i] = min(max(bBins[i] / maxPeak, 0), 1)
        }

        return HistogramData(red: rBins, green: gBins, blue: bBins)
    }

    func exportImageData(
        from ciImage: CIImage,
        parameters: EditParameters,
        originalMetadata: [CFString: Any]?,
        format: ExportFormat = .heic,
        quality: Double = 0.92,
        subjectMask: CIImage? = nil,
        skinProtectionMask: CIImage? = nil
    ) -> (data: Data, actualFormat: ExportFormat)? {
        autoreleasepool {
            guard let cgImage = renderCGImage(
                from: ciImage,
                parameters: parameters,
                subjectMask: subjectMask,
                skinProtectionMask: skinProtectionMask
            ) else {
                return nil
            }
            return MetadataPreserver.encodeImage(
                cgImage,
                metadata: originalMetadata,
                format: format,
                quality: quality
            )
        }
    }

    func autoEnhanceParameters(for ciImage: CIImage) -> EditParameters {
        let extent = ciImage.extent
        guard !extent.isEmpty else {
            return .identity
        }

        let areaAverage = CIFilter.areaAverage()
        areaAverage.inputImage = ciImage
        areaAverage.extent = extent
        guard let avgImage = areaAverage.outputImage else {
            return .identity
        }

        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(
            avgImage,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: srgbColorSpace
        )

        let r = Double(pixel[0]) / 255.0
        let g = Double(pixel[1]) / 255.0
        let b = Double(pixel[2]) / 255.0
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b

        var result = EditParameters()
        let exposureDelta = (0.48 - luminance) * 1.15
        result.exposure = min(max(exposureDelta, -0.65), 0.75)
        result.contrast = 0.16
        result.highlights = luminance > 0.58 ? -0.22 : -0.08
        result.shadows = luminance < 0.42 ? 0.28 : 0.14
        result.vibrance = 0.22
        result.clarity = 0.12
        result.sharpness = 0.15
        return result
    }

    private func normalizeOrigin(of image: CIImage) -> CIImage {
        let extent = image.extent
        guard !extent.isEmpty else { return image }
        if extent.origin.x == 0 && extent.origin.y == 0 {
            return image
        }
        return image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }

    private func applyFilmGrain(to image: CIImage, extent: CGRect, amount: Double) -> CIImage? {
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else {
            return nil
        }
        let croppedNoise = noise.cropped(to: extent)
        let monochrome = CIFilter.colorControls()
        monochrome.inputImage = croppedNoise
        monochrome.saturation = 0.0
        monochrome.contrast = 1.4
        guard let grayNoise = monochrome.outputImage else { return nil }

        let alphaScale = CIFilter.colorMatrix()
        alphaScale.inputImage = grayNoise
        alphaScale.aVector = CIVector(x: 0, y: 0, z: 0, w: CGFloat(amount * 0.14))
        guard let fadedNoise = alphaScale.outputImage else { return nil }

        let blend = CIFilter.softLightBlendMode()
        blend.inputImage = fadedNoise
        blend.backgroundImage = image
        return blend.outputImage
    }
}
