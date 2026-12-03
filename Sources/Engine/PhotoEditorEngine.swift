import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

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

    func apply(_ parameters: EditParameters, to inputImage: CIImage) -> CIImage {
        let targetExtent = inputImage.extent
        guard !parameters.isIdentity else {
            return inputImage
        }

        var current = inputImage

        if abs(parameters.exposure) > 0.0001 {
            let exposure = CIFilter.exposureAdjust()
            exposure.inputImage = current
            exposure.ev = Float(parameters.exposure)
            if let output = exposure.outputImage {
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

        if abs(parameters.contrast) > 0.0001 || abs(parameters.saturation) > 0.0001 {
            let colorControls = CIFilter.colorControls()
            colorControls.inputImage = current
            colorControls.contrast = Float(1.0 + parameters.contrast * 0.5)
            colorControls.saturation = Float(max(0.0, 1.0 + parameters.saturation))
            if let output = colorControls.outputImage {
                current = output
            }
        }

        if abs(parameters.warmth) > 0.0001 || abs(parameters.tint) > 0.0001 {
            let tempAndTint = CIFilter.temperatureAndTint()
            tempAndTint.inputImage = current
            // inputNeutral > 6500K làm ảnh ấm hơn khi map tới target 6500K; < 6500K làm ảnh lạnh hơn.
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

        if parameters.sharpness > 0.0001 {
            let sharpen = CIFilter.sharpenLuminance()
            sharpen.inputImage = current
            sharpen.sharpness = Float(parameters.sharpness * 1.2)
            if let output = sharpen.outputImage {
                current = output
            }
        }

        if parameters.vignette > 0.0001 {
            let vignette = CIFilter.vignette()
            vignette.inputImage = current
            vignette.intensity = Float(parameters.vignette * 1.8)
            vignette.radius = 1.5
            if let output = vignette.outputImage {
                current = output
            }
        }

        return current.cropped(to: targetExtent)
    }

    func renderCGImage(from ciImage: CIImage, parameters: EditParameters) -> CGImage? {
        let processed = apply(parameters, to: ciImage)
        let extent = processed.extent
        guard !extent.isEmpty else {
            return nil
        }
        return context.createCGImage(processed, from: extent, format: .RGBA8, colorSpace: srgbColorSpace)
    }

    func renderUIImage(from ciImage: CIImage, parameters: EditParameters) -> UIImage? {
        guard let cgImage = renderCGImage(from: ciImage, parameters: parameters) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    func exportImageData(
        from ciImage: CIImage,
        parameters: EditParameters,
        originalMetadata: [CFString: Any]?,
        format: ExportFormat = .heic,
        quality: Double = 0.92
    ) -> (data: Data, actualFormat: ExportFormat)? {
        autoreleasepool {
            guard let cgImage = renderCGImage(from: ciImage, parameters: parameters) else {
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
        result.sharpness = 0.15
        return result
    }
}
