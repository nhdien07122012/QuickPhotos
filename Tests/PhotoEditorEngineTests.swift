import CoreImage
import ImageIO
import UIKit
import XCTest
@testable import QuickPhotos

final class PhotoEditorEngineTests: XCTestCase {
    private let engine = PhotoEditorEngine.shared

    func testEditParametersIdentityAndCodable() throws {
        let identity = EditParameters.identity
        XCTAssertTrue(identity.isIdentity)

        var params = EditParameters()
        params.exposure = 0.8
        params.contrast = 0.4
        params.warmth = -0.5
        params.vignette = 0.6
        XCTAssertFalse(params.isIdentity)

        let half = params.interpolated(amount: 0.5)
        XCTAssertEqual(half.exposure, 0.4, accuracy: 0.0001)
        XCTAssertEqual(half.contrast, 0.2, accuracy: 0.0001)
        XCTAssertEqual(half.warmth, -0.25, accuracy: 0.0001)
        XCTAssertEqual(half.vignette, 0.3, accuracy: 0.0001)

        let data = try JSONEncoder().encode(params)
        let decoded = try JSONDecoder().decode(EditParameters.self, from: data)
        XCTAssertEqual(decoded, params)
    }

    func testExposureBrightensAndDarkensPixel() throws {
        let base = makeSolidCIImage(red: 0.4, green: 0.4, blue: 0.4, width: 64, height: 64)
        let baseCG = try XCTUnwrap(engine.renderCGImage(from: base, parameters: .identity))
        let basePixel = sampleRGBA(in: baseCG, x: 32, y: 32)

        var brighterParams = EditParameters()
        brighterParams.exposure = 1.0
        let brighterCG = try XCTUnwrap(engine.renderCGImage(from: base, parameters: brighterParams))
        let brighterPixel = sampleRGBA(in: brighterCG, x: 32, y: 32)

        var darkerParams = EditParameters()
        darkerParams.exposure = -1.0
        let darkerCG = try XCTUnwrap(engine.renderCGImage(from: base, parameters: darkerParams))
        let darkerPixel = sampleRGBA(in: darkerCG, x: 32, y: 32)

        XCTAssertGreaterThan(brighterPixel.r, basePixel.r)
        XCTAssertLessThan(darkerPixel.r, basePixel.r)
    }

    func testWarmthShiftsColorTemperature() throws {
        let neutralGray = makeSolidCIImage(red: 0.5, green: 0.5, blue: 0.5, width: 64, height: 64)

        var warmParams = EditParameters()
        warmParams.warmth = 0.6
        let warmCG = try XCTUnwrap(engine.renderCGImage(from: neutralGray, parameters: warmParams))
        let warmPixel = sampleRGBA(in: warmCG, x: 32, y: 32)
        XCTAssertGreaterThan(warmPixel.r, warmPixel.b)

        var coolParams = EditParameters()
        coolParams.warmth = -0.6
        let coolCG = try XCTUnwrap(engine.renderCGImage(from: neutralGray, parameters: coolParams))
        let coolPixel = sampleRGBA(in: coolCG, x: 32, y: 32)
        XCTAssertGreaterThan(coolPixel.b, coolPixel.r)
    }

    func testVignetteDarkensCornersRelativeToCenter() throws {
        let bright = makeSolidCIImage(red: 0.8, green: 0.8, blue: 0.8, width: 120, height: 120)
        var params = EditParameters()
        params.vignette = 0.8

        let rendered = try XCTUnwrap(engine.renderCGImage(from: bright, parameters: params))
        let center = sampleRGBA(in: rendered, x: 60, y: 60)
        let corner = sampleRGBA(in: rendered, x: 2, y: 2)

        XCTAssertGreaterThan(center.r, corner.r)
    }

    func testProxyScalingMaintainsAspectRatio() {
        let wide = makeSolidCIImage(red: 0.5, green: 0.5, blue: 0.5, width: 2000, height: 1000)
        let proxy = engine.makeProxyImage(from: wide, maxDimension: 1400)

        XCTAssertLessThanOrEqual(proxy.extent.width, 1401)
        XCTAssertEqual(proxy.extent.width / proxy.extent.height, 2.0, accuracy: 0.02)
    }

    func testMetadataSanitizerResetsOrientationAndKeepsExif() {
        let original: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFOrientation: 6,
                kCGImagePropertyTIFFMake: "Apple"
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:12:03 10:00:00"
            ],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 10.762622
            ]
        ]

        let sanitized = MetadataPreserver.sanitizedMetadata(from: original)
        XCTAssertEqual(sanitized[kCGImagePropertyOrientation] as? Int, 1)

        let tiff = sanitized[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        XCTAssertEqual(tiff?[kCGImagePropertyTIFFOrientation] as? Int, 1)
        XCTAssertEqual(tiff?[kCGImagePropertyTIFFMake] as? String, "Apple")

        let exif = sanitized[kCGImagePropertyExifDictionary] as? [CFString: Any]
        XCTAssertEqual(exif?[kCGImagePropertyExifDateTimeOriginal] as? String, "2026:12:03 10:00:00")

        let gps = sanitized[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        XCTAssertNotNil(gps?[kCGImagePropertyGPSLatitude])
    }

    func testExportImageDataProducesValidImage() throws {
        let base = makeSolidCIImage(red: 0.3, green: 0.6, blue: 0.8, width: 64, height: 64)
        let exported = try XCTUnwrap(
            engine.exportImageData(
                from: base,
                parameters: EditParameters(exposure: 0.2),
                originalMetadata: nil,
                format: .jpeg,
                quality: 0.9
            )
        )
        let uiImage = try XCTUnwrap(UIImage(data: exported.data))
        XCTAssertEqual(Int(uiImage.size.width), 64)
        XCTAssertEqual(Int(uiImage.size.height), 64)
    }

    func testBackwardsCompatibleCodableDefaults() throws {
        let legacyJSON = """
        {"exposure":0.5,"contrast":0.2,"highlights":0,"shadows":0,"warmth":0.3,"tint":0,"vibrance":0,"saturation":0,"sharpness":0,"vignette":0.1}
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(EditParameters.self, from: legacyJSON)
        XCTAssertEqual(decoded.exposure, 0.5, accuracy: 0.0001)
        XCTAssertEqual(decoded.warmth, 0.3, accuracy: 0.0001)
        XCTAssertEqual(decoded.vignette, 0.1, accuracy: 0.0001)
        XCTAssertTrue(decoded.hslMix.isIdentity)
        XCTAssertTrue(decoded.colorGrading.isIdentity)
        XCTAssertTrue(decoded.crop.isIdentity)
    }

    func testCropAspectRatioAndRotation() throws {
        let rectImage = makeSolidCIImage(red: 0.4, green: 0.6, blue: 0.8, width: 200, height: 100)
        var params = EditParameters()
        params.crop.aspectRatio = .square
        params.crop.quarterTurns = 1

        let rendered = try XCTUnwrap(engine.renderCGImage(from: rectImage, parameters: params))
        XCTAssertEqual(rendered.width, rendered.height)
    }

    func testHSLColorMixerAndColorGrading() throws {
        let redImage = makeSolidCIImage(red: 0.9, green: 0.15, blue: 0.15, width: 64, height: 64)
        let baseCG = try XCTUnwrap(engine.renderCGImage(from: redImage, parameters: .identity))
        let basePixel = sampleRGBA(in: baseCG, x: 32, y: 32)

        var params = EditParameters()
        params.hslMix.red = HSLAdjustment(hue: 0.0, saturation: -0.9, luminance: 0.0)
        let desaturatedCG = try XCTUnwrap(engine.renderCGImage(from: redImage, parameters: params))
        let desatPixel = sampleRGBA(in: desaturatedCG, x: 32, y: 32)

        let baseSpread = Int(basePixel.r) - Int(basePixel.b)
        let desatSpread = Int(desatPixel.r) - Int(desatPixel.b)
        XCTAssertLessThan(desatSpread, baseSpread)

        var gradingParams = EditParameters()
        gradingParams.colorGrading = ColorGradingParameters(
            shadowHue: 220,
            shadowSaturation: 0.9,
            highlightHue: 40,
            highlightSaturation: 0.0,
            balance: 0.0
        )
        let darkImage = makeSolidCIImage(red: 0.12, green: 0.12, blue: 0.12, width: 64, height: 64)
        let gradedCG = try XCTUnwrap(engine.renderCGImage(from: darkImage, parameters: gradingParams))
        let gradedPixel = sampleRGBA(in: gradedCG, x: 32, y: 32)
        XCTAssertGreaterThan(gradedPixel.b, gradedPixel.r)
    }

    func testFadeRaisesPureBlack() throws {
        let black = makeSolidCIImage(red: 0.0, green: 0.0, blue: 0.0, width: 64, height: 64)
        var params = EditParameters()
        params.fade = 0.8

        let fadedCG = try XCTUnwrap(engine.renderCGImage(from: black, parameters: params))
        let pixel = sampleRGBA(in: fadedCG, x: 32, y: 32)
        XCTAssertGreaterThan(pixel.r, 10)
    }

    func testHistogramComputation() {
        let image = makeSolidCIImage(red: 0.2, green: 0.5, blue: 0.8, width: 64, height: 64)
        let hist = engine.computeHistogram(from: image, binCount: 64)
        XCTAssertEqual(hist.red.count, 64)
        XCTAssertEqual(hist.green.count, 64)
        XCTAssertEqual(hist.blue.count, 64)
    }

    func testBasicAdjustmentControlCountAndOrder() {
        let basics = AdjustmentControl.basicControls
        XCTAssertEqual(basics.count, 15)
        XCTAssertEqual(basics.first, .exposure)
        XCTAssertEqual(basics.last, .vignette)
    }

    func testBrightnessAndBrillianceAdjustPixelLuminance() throws {
        let darkGray = makeSolidCIImage(red: 0.25, green: 0.25, blue: 0.25, width: 64, height: 64)
        let baseCG = try XCTUnwrap(engine.renderCGImage(from: darkGray, parameters: .identity))
        let basePixel = sampleRGBA(in: baseCG, x: 32, y: 32)

        var brightParams = EditParameters()
        brightParams.brightness = 0.6
        let brightCG = try XCTUnwrap(engine.renderCGImage(from: darkGray, parameters: brightParams))
        let brightPixel = sampleRGBA(in: brightCG, x: 32, y: 32)
        XCTAssertGreaterThan(brightPixel.r, basePixel.r)

        var brillianceParams = EditParameters()
        brillianceParams.brilliance = 0.7
        let brillianceCG = try XCTUnwrap(engine.renderCGImage(from: darkGray, parameters: brillianceParams))
        let brilliancePixel = sampleRGBA(in: brillianceCG, x: 32, y: 32)
        XCTAssertGreaterThan(brilliancePixel.r, basePixel.r)
    }

    func testDefinitionAndNegativeVignette() throws {
        let base = makeSolidCIImage(red: 0.45, green: 0.45, blue: 0.45, width: 120, height: 120)
        var params = EditParameters()
        params.definition = 0.6
        params.vignette = -0.8

        let rendered = try XCTUnwrap(engine.renderCGImage(from: base, parameters: params))
        let center = sampleRGBA(in: rendered, x: 60, y: 60)
        let corner = sampleRGBA(in: rendered, x: 2, y: 2)
        XCTAssertGreaterThan(corner.r, center.r)
    }

    func testBackgroundCodableDefaultsAndFiveTabs() throws {
        XCTAssertEqual(EditorTab.allCases.count, 5)
        XCTAssertEqual(EditorTab.allCases[3], .background)

        let legacyJSON = """
        {"exposure":0.4}
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(EditParameters.self, from: legacyJSON)
        XCTAssertTrue(decoded.background.isIdentity)
        XCTAssertEqual(decoded.background.mode, .original)
    }

    func testBackgroundSolidColorReplacesBackgroundAndPreservesSubject() throws {
        let base = makeSolidCIImage(red: 0.9, green: 0.1, blue: 0.1, width: 100, height: 100)
        let mask = makeCenteredMask(width: 100, height: 100, boxSize: 40)

        var params = EditParameters()
        params.background.mode = .solidColor
        params.background.edgeFeather = 0.0
        params.background.solidColor = RGBAColor(red: 0.1, green: 0.2, blue: 0.95)

        let rendered = try XCTUnwrap(engine.renderCGImage(from: base, parameters: params, subjectMask: mask))
        let subjectPixel = sampleRGBA(in: rendered, x: 50, y: 50)
        let bgPixel = sampleRGBA(in: rendered, x: 5, y: 5)

        XCTAssertGreaterThan(subjectPixel.r, subjectPixel.b)
        XCTAssertGreaterThan(bgPixel.b, bgPixel.r)
    }

    func testBackgroundTransparentMakesCornersTransparentAndExportsPNG() throws {
        let base = makeSolidCIImage(red: 0.8, green: 0.8, blue: 0.2, width: 100, height: 100)
        let mask = makeCenteredMask(width: 100, height: 100, boxSize: 40)

        var params = EditParameters()
        params.background.mode = .transparent
        params.background.edgeFeather = 0.0

        let rendered = try XCTUnwrap(engine.renderCGImage(from: base, parameters: params, subjectMask: mask))
        let subjectPixel = sampleRGBA(in: rendered, x: 50, y: 50)
        let bgPixel = sampleRGBA(in: rendered, x: 5, y: 5)

        XCTAssertEqual(subjectPixel.a, 255)
        XCTAssertEqual(bgPixel.a, 0)

        let exported = try XCTUnwrap(
            engine.exportImageData(
                from: base,
                parameters: params,
                originalMetadata: nil,
                format: .png,
                subjectMask: mask
            )
        )
        XCTAssertEqual(exported.actualFormat, .png)
        let pngImage = try XCTUnwrap(UIImage(data: exported.data)?.cgImage)
        let pngCorner = sampleRGBA(in: pngImage, x: 5, y: 5)
        XCTAssertEqual(pngCorner.a, 0)
    }

    func testBackgroundBlurAndDarkenKeepsSubjectSharpAndDarkensBackground() throws {
        let base = makeSolidCIImage(red: 0.75, green: 0.75, blue: 0.75, width: 100, height: 100)
        let mask = makeCenteredMask(width: 100, height: 100, boxSize: 40)

        var params = EditParameters()
        params.background.mode = .blur
        params.background.blurRadius = 0.5
        params.background.backgroundExposure = -1.2
        params.background.edgeFeather = 0.0

        let rendered = try XCTUnwrap(engine.renderCGImage(from: base, parameters: params, subjectMask: mask))
        let subjectPixel = sampleRGBA(in: rendered, x: 50, y: 50)
        let bgPixel = sampleRGBA(in: rendered, x: 5, y: 5)

        XCTAssertGreaterThan(subjectPixel.r, bgPixel.r)
    }

    func testAIUpscaleTargetSizeAndSubTabs() {
        XCTAssertEqual(AdvancedSubTab.allCases.count, 5)
        XCTAssertTrue(AdvancedSubTab.allCases.contains(.beauty))
        XCTAssertEqual(AdvancedSubTab.allCases.last, .enhance)

        let size2x = NeuralUpscalerEngine.targetOutputSize(for: CGSize(width: 800, height: 600), factor: .x2)
        XCTAssertEqual(Int(size2x.width), 1600)
        XCTAssertEqual(Int(size2x.height), 1200)

        let size4x = NeuralUpscalerEngine.targetOutputSize(for: CGSize(width: 500, height: 400), factor: .x4)
        XCTAssertEqual(Int(size4x.width), 2000)
        XCTAssertEqual(Int(size4x.height), 1600)

        let capped = NeuralUpscalerEngine.targetOutputSize(for: CGSize(width: 2000, height: 1500), factor: .x4)
        XCTAssertEqual(Int(capped.width), 4096)
        XCTAssertEqual(Int(capped.height), 3072)
    }

    func testRealESRGANCoreMLModelLoadsAndUpscales() throws {
        XCTAssertTrue(
            NeuralUpscalerEngine.shared.isModelAvailable,
            "RealESRGAN-x4plus.mlmodelc phải có mặt trong QuickPhotos.app bundle"
        )

        let small = makeSolidCIImage(red: 0.45, green: 0.65, blue: 0.85, width: 64, height: 64)
        var reportedProgress = false
        let upscaledCI = try NeuralUpscalerEngine.shared.upscale(ciImage: small, factor: .x2) { completed, total in
            if total > 0 && completed == total {
                reportedProgress = true
            }
        }

        XCTAssertTrue(reportedProgress)
        XCTAssertEqual(Int(upscaledCI.extent.width.rounded()), 128)
        XCTAssertEqual(Int(upscaledCI.extent.height.rounded()), 128)

        let rendered = try XCTUnwrap(engine.renderCGImage(from: upscaledCI, parameters: .identity))
        let pixel = sampleRGBA(in: rendered, x: 64, y: 64)
        XCTAssertGreaterThan(pixel.b, pixel.r)
    }

    func testGFPGANFaceAlignmentAndInverseRoundTrip() throws {
        let imageSize = CGSize(width: 1000, height: 800)
        let bbox = CGRect(x: 300, y: 250, width: 200, height: 240)
        let center = CGPoint(x: 400, y: 380)
        let halfEye: CGFloat = 45.0

        for angle in [0.0, 0.35, -0.5] as [CGFloat] {
            let dx = cos(angle) * halfEye
            let dy = sin(angle) * halfEye
            let left = CGPoint(x: center.x - dx, y: center.y - dy)
            let right = CGPoint(x: center.x + dx, y: center.y + dy)

            let transform = FaceRestorationEngine.computeAlignmentTransform(
                boundingBox: bbox,
                leftEye: left,
                rightEye: right,
                rollRadians: Double(angle),
                imageSize: imageSize
            )
            let mappedLeft = left.applying(transform)
            let mappedRight = right.applying(transform)
            XCTAssertEqual(mappedLeft.x, 193.0, accuracy: 0.01)
            XCTAssertEqual(mappedLeft.y, 272.0, accuracy: 0.01)
            XCTAssertEqual(mappedRight.x, 319.0, accuracy: 0.01)
            XCTAssertEqual(mappedRight.y, 272.0, accuracy: 0.01)

            let probe = CGPoint(x: 431.5, y: 402.25)
            let roundTrip = probe.applying(transform).applying(transform.inverted())
            XCTAssertEqual(roundTrip.x, probe.x, accuracy: 0.01)
            XCTAssertEqual(roundTrip.y, probe.y, accuracy: 0.01)

            let swapped = FaceRestorationEngine.computeAlignmentTransform(
                boundingBox: bbox,
                leftEye: right,
                rightEye: left,
                rollRadians: nil,
                imageSize: imageSize
            )
            let swappedLeft = left.applying(swapped)
            XCTAssertEqual(swappedLeft.x, 193.0, accuracy: 0.01)
            XCTAssertEqual(swappedLeft.y, 272.0, accuracy: 0.01)
        }

        let fallback = FaceRestorationEngine.computeAlignmentTransform(
            boundingBox: bbox,
            leftEye: nil,
            rightEye: nil,
            rollRadians: nil,
            imageSize: imageSize
        )
        let faceCenter = CGPoint(x: bbox.midX, y: bbox.midY + bbox.height * 0.06)
        let mappedCenter = faceCenter.applying(fallback)
        XCTAssertEqual(mappedCenter.x, 256.0, accuracy: 0.01)
        XCTAssertEqual(mappedCenter.y, 256.0, accuracy: 0.01)

        let side = max(bbox.width, bbox.height) * 1.95
        let edgePoint = CGPoint(x: faceCenter.x + side / 2.0, y: faceCenter.y)
        XCTAssertEqual(edgePoint.applying(fallback).x, 512.0, accuracy: 0.01)
    }

    func testFaceMaskCompositePreservesBackground() throws {
        let canvasRect = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let canvas = makeSolidCIImage(red: 0.2, green: 0.2, blue: 0.2, width: 1000, height: 1000)
        let restored = makeSolidCIImage(red: 1.0, green: 1.0, blue: 1.0, width: 512, height: 512)
        let transform = CGAffineTransform(translationX: 256.0 - 500.0, y: 256.0 - 500.0)

        let composed = FaceRestorationEngine.compositeRestoredFace(
            restored,
            onto: canvas,
            alignmentTransform: transform,
            strength: 1.0
        )

        let context = CIContext()
        let srgb = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let composedCG = try XCTUnwrap(context.createCGImage(composed, from: canvasRect, format: .RGBA8, colorSpace: srgb))
        let canvasCG = try XCTUnwrap(context.createCGImage(canvas, from: canvasRect, format: .RGBA8, colorSpace: srgb))

        let insideComposed = sampleRGBA(in: composedCG, x: 500, y: 500)
        let insideCanvas = sampleRGBA(in: canvasCG, x: 500, y: 500)
        XCTAssertGreaterThan(Int(insideComposed.r), Int(insideCanvas.r) + 100)

        let outsidePoints = [(50, 50), (950, 950), (50, 500), (950, 500), (500, 50), (500, 950)]
        for point in outsidePoints {
            let after = sampleRGBA(in: composedCG, x: point.0, y: point.1)
            let before = sampleRGBA(in: canvasCG, x: point.0, y: point.1)
            XCTAssertEqual(Int(after.r), Int(before.r), accuracy: 1)
            XCTAssertEqual(Int(after.g), Int(before.g), accuracy: 1)
            XCTAssertEqual(Int(after.b), Int(before.b), accuracy: 1)
        }
    }

    func testGeminiCloudPayloadAndResponseParsing() throws {
        XCTAssertEqual(GeminiCloudEngine.closestAspectRatio(for: CGSize(width: 3024, height: 4032)), "3:4")
        XCTAssertEqual(GeminiCloudEngine.closestAspectRatio(for: CGSize(width: 1920, height: 1080)), "16:9")
        XCTAssertEqual(GeminiCloudEngine.closestAspectRatio(for: CGSize(width: 1000, height: 1000)), "1:1")
        XCTAssertEqual(GeminiCloudEngine.closestAspectRatio(for: CGSize(width: 1200, height: 800)), "3:2")

        let flash31 = GeminiModelInfo(
            id: "gemini-3.1-flash-image-preview",
            displayName: "Gemini 3.1 Flash Image",
            description: "Image generation",
            isRecommendedImageModel: true
        )
        let pro3 = GeminiModelInfo(
            id: "gemini-3-pro-image-preview",
            displayName: "Gemini 3 Pro Image",
            description: "Image editing",
            isRecommendedImageModel: true
        )
        let flash25 = GeminiModelInfo(
            id: "gemini-2.5-flash-image",
            displayName: "Gemini 2.5 Flash Image",
            description: "Fast image model",
            isRecommendedImageModel: true
        )

        let flash31Payload = GeminiCloudEngine.buildRequestPayload(
            base64JPEG: "QUJD",
            aspectRatio: "3:4",
            options: GeminiRestoreOptions(model: flash31, fidelity: 0.85, imageSize: .k2)
        )
        let gen31 = try XCTUnwrap(flash31Payload["generationConfig"] as? [String: Any])
        XCTAssertEqual(gen31["responseModalities"] as? [String], ["TEXT", "IMAGE"])
        let cfg31 = try XCTUnwrap(gen31["imageConfig"] as? [String: Any])
        XCTAssertEqual(cfg31["aspectRatio"] as? String, "3:4")
        XCTAssertEqual(cfg31["imageSize"] as? String, "2K")

        let pro3Payload = GeminiCloudEngine.buildRequestPayload(
            base64JPEG: "QUJD",
            aspectRatio: "16:9",
            options: GeminiRestoreOptions(model: pro3, fidelity: 0.2, imageSize: .k4)
        )
        let cfgPro3 = try XCTUnwrap((pro3Payload["generationConfig"] as? [String: Any])?["imageConfig"] as? [String: Any])
        XCTAssertEqual(cfgPro3["imageSize"] as? String, "4K")

        let flash25Payload = GeminiCloudEngine.buildRequestPayload(
            base64JPEG: "QUJD",
            aspectRatio: "1:1",
            options: GeminiRestoreOptions(model: flash25, fidelity: 0.5, imageSize: .k2)
        )
        let cfg25 = try XCTUnwrap((flash25Payload["generationConfig"] as? [String: Any])?["imageConfig"] as? [String: Any])
        XCTAssertEqual(cfg25["aspectRatio"] as? String, "1:1")
        XCTAssertNil(cfg25["imageSize"])

        let fallbackNoConfigPayload = GeminiCloudEngine.buildRequestPayload(
            base64JPEG: "QUJD",
            aspectRatio: "1:1",
            options: GeminiRestoreOptions(model: flash31, fidelity: 0.5, imageSize: .k2),
            includeImageConfig: false
        )
        let fallbackGen = try XCTUnwrap(fallbackNoConfigPayload["generationConfig"] as? [String: Any])
        XCTAssertNil(fallbackGen["imageConfig"])

        let sampleBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let base64 = sampleBytes.base64EncodedString()
        let okJSON = Data("""
        {
          "candidates": [{
            "content": {
              "parts": [
                {"text": "Done"},
                {"inlineData": {"mimeType": "image/png", "data": "\(base64)"}}
              ]
            },
            "finishReason": "STOP"
          }]
        }
        """.utf8)
        let decoded = try GeminiCloudEngine.parseGenerateContentResponse(from: okJSON)
        XCTAssertEqual(decoded, sampleBytes)

        let promptBlockedJSON = Data("""
        {"promptFeedback": {"blockReason": "SAFETY"}}
        """.utf8)
        XCTAssertThrowsError(try GeminiCloudEngine.parseGenerateContentResponse(from: promptBlockedJSON)) { err in
            XCTAssertEqual(err as? GeminiCloudError, .safetyBlocked("SAFETY"))
        }

        let finishBlockedJSON = Data("""
        {"candidates": [{"content": {"parts": []}, "finishReason": "IMAGE_SAFETY"}]}
        """.utf8)
        XCTAssertThrowsError(try GeminiCloudEngine.parseGenerateContentResponse(from: finishBlockedJSON)) { err in
            XCTAssertEqual(err as? GeminiCloudError, .safetyBlocked("IMAGE_SAFETY"))
        }

        let textOnlyJSON = Data("""
        {"candidates": [{"content": {"parts": [{"text": "Cannot process"}]}, "finishReason": "STOP"}]}
        """.utf8)
        XCTAssertThrowsError(try GeminiCloudEngine.parseGenerateContentResponse(from: textOnlyJSON)) { err in
            XCTAssertEqual(err as? GeminiCloudError, .noImageReturned("Cannot process"))
        }

        let badKeyData = Data("""
        {"error":{"code":400,"message":"API key not valid. Please pass a valid API key.","details":[{"reason":"API_KEY_INVALID"}]}}
        """.utf8)
        XCTAssertEqual(GeminiCloudEngine.extractAPIError(from: badKeyData, statusCode: 400), .invalidAPIKey)
        XCTAssertEqual(GeminiCloudEngine.extractAPIError(from: Data(), statusCode: 429), .quotaExceeded)
        XCTAssertEqual(GeminiCloudEngine.extractAPIError(from: Data(), statusCode: 403), .unauthorized)
        XCTAssertEqual(AIEnhanceMode.allCases.count, 3)
    }

    func testGeminiListModelsParsingFilteringAndSorting() throws {
        let jsonData = Data("""
        {
          "models": [
            {
              "name": "models/imagen-3.0-generate-002",
              "displayName": "Imagen 3",
              "description": "Image generation",
              "supportedGenerationMethods": ["predict"]
            },
            {
              "name": "models/text-embedding-004",
              "displayName": "Embedding 004",
              "supportedGenerationMethods": ["embedContent"]
            },
            {
              "name": "models/gemini-2.5-flash-tts",
              "displayName": "Gemini 2.5 Flash TTS",
              "supportedGenerationMethods": ["generateContent"]
            },
            {
              "name": "models/gemini-2.5-flash",
              "displayName": "Gemini 2.5 Flash",
              "description": "Fast multimodal model",
              "supportedGenerationMethods": ["generateContent", "countTokens"]
            },
            {
              "name": "models/gemini-2.5-flash-image",
              "displayName": "Gemini 2.5 Flash Image",
              "description": "Native image generation",
              "supportedGenerationMethods": ["generateContent"]
            },
            {
              "name": "models/gemini-3-pro-image-preview",
              "displayName": "Gemini 3 Pro Image Preview",
              "description": "Pro image editing",
              "supportedGenerationMethods": ["generateContent"]
            },
            {
              "name": "models/gemini-3.1-flash-image-preview",
              "displayName": "Gemini 3.1 Flash Image Preview",
              "description": "Fast image editing",
              "supportedGenerationMethods": ["generateContent"]
            },
            {
              "name": "models/gemini-4.0-pro-image-preview",
              "displayName": "Gemini 4.0 Pro Image Preview",
              "description": "Future image editing",
              "supportedGenerationMethods": ["generateContent"]
            }
          ],
          "nextPageToken": "tok2"
        }
        """.utf8)

        let page = try GeminiCloudEngine.parseModelsPage(from: jsonData)
        XCTAssertEqual(page.nextPageToken, "tok2")

        let sorted = GeminiCloudEngine.sortModels(page.models + page.models)
        let ids = sorted.map(\.id)
        XCTAssertEqual(ids, [
            "gemini-4.0-pro-image-preview",
            "gemini-3.1-flash-image-preview",
            "gemini-3-pro-image-preview",
            "gemini-2.5-flash-image",
            "gemini-2.5-flash"
        ])

        XCTAssertFalse(ids.contains("imagen-3.0-generate-002"))
        XCTAssertFalse(ids.contains("text-embedding-004"))
        XCTAssertFalse(ids.contains("gemini-2.5-flash-tts"))

        XCTAssertTrue(sorted[0].supportsImageSize)
        XCTAssertTrue(sorted[1].supportsImageSize)
        XCTAssertTrue(sorted[2].supportsImageSize)
        XCTAssertFalse(sorted[3].supportsImageSize)
        XCTAssertFalse(sorted[4].supportsImageSize)
        XCTAssertTrue(sorted[0].isRecommendedImageModel)
        XCTAssertFalse(sorted[4].isRecommendedImageModel)
    }

    func testKeychainTokenMaskingAndValidation() {
        XCTAssertEqual(KeychainTokenStore.maskToken("AIzaSyDemo1234567890"), "AIza****7890")
        XCTAssertEqual(KeychainTokenStore.maskToken("r8_123456"), "r8_****3456")
        XCTAssertEqual(KeychainTokenStore.maskToken(""), "")
        XCTAssertEqual(KeychainTokenStore.maskToken("abc"), "****")
        XCTAssertEqual(KeychainTokenStore.maskToken("  AIzaSyDemo1234567890  "), "AIza****7890")

        XCTAssertFalse(KeychainTokenStore.isPlausibleToken(""))
        XCTAssertFalse(KeychainTokenStore.isPlausibleToken("      "))
        XCTAssertFalse(KeychainTokenStore.isPlausibleToken("short"))
        XCTAssertTrue(KeychainTokenStore.isPlausibleToken("AIzaValidKey12345"))
    }

    func testBatchCopyOptionsFilteringAndSummaryTags() {
        var params = EditParameters()
        params.exposure = 0.5
        params.warmth = 0.4
        params.vignette = 0.3
        params.crop.aspectRatio = .square
        params.background.mode = .blur

        let colorOnly = params.filtered(
            with: BatchCopyOptions(includeColorAndTone: true, includeBackground: false, includeCrop: false)
        )
        XCTAssertEqual(colorOnly.exposure, 0.5, accuracy: 0.0001)
        XCTAssertEqual(colorOnly.warmth, 0.4, accuracy: 0.0001)
        XCTAssertEqual(colorOnly.vignette, 0.3, accuracy: 0.0001)
        XCTAssertTrue(colorOnly.crop.isIdentity)
        XCTAssertFalse(colorOnly.background.isActive)

        let withBackground = params.filtered(
            with: BatchCopyOptions(includeColorAndTone: true, includeBackground: true, includeCrop: false)
        )
        XCTAssertTrue(withBackground.background.isActive)
        XCTAssertTrue(withBackground.crop.isIdentity)

        let cropOnly = params.filtered(
            with: BatchCopyOptions(includeColorAndTone: false, includeBackground: false, includeCrop: true)
        )
        XCTAssertEqual(cropOnly.exposure, 0.0, accuracy: 0.0001)
        XCTAssertFalse(cropOnly.hasColorOrToneEdits)
        XCTAssertEqual(cropOnly.crop.aspectRatio, .square)

        let tags = params.activeSummaryTags
        XCTAssertEqual(tags, ["Ánh sáng & Sắc độ", "Màu sắc & HSL", "Hiệu ứng", "Nền ảnh", "Cắt xén"])
    }

    func testBatchProcessorAppliesSameFilterToMultiplePhotos() throws {
        let gray1 = makeSolidCIImage(red: 0.4, green: 0.4, blue: 0.4, width: 80, height: 60)
        let gray2 = makeSolidCIImage(red: 0.4, green: 0.4, blue: 0.4, width: 60, height: 90)
        let cg1 = try XCTUnwrap(engine.renderCGImage(from: gray1, parameters: .identity))
        let cg2 = try XCTUnwrap(engine.renderCGImage(from: gray2, parameters: .identity))
        let data1 = try XCTUnwrap(UIImage(cgImage: cg1).jpegData(compressionQuality: 0.95))
        let data2 = try XCTUnwrap(UIImage(cgImage: cg2).jpegData(compressionQuality: 0.95))

        var filter = EditParameters()
        filter.exposure = 0.6
        filter.warmth = 0.7

        let out1 = try XCTUnwrap(BatchEditProcessor.processSinglePhotoData(data1, parameters: filter, format: .jpeg))
        let out2 = try XCTUnwrap(BatchEditProcessor.processSinglePhotoData(data2, parameters: filter, format: .jpeg))

        let img1 = try XCTUnwrap(UIImage(data: out1.data)?.cgImage)
        let img2 = try XCTUnwrap(UIImage(data: out2.data)?.cgImage)
        XCTAssertEqual(img1.width, 80)
        XCTAssertEqual(img1.height, 60)
        XCTAssertEqual(img2.width, 60)
        XCTAssertEqual(img2.height, 90)

        let p1 = sampleRGBA(in: img1, x: 40, y: 30)
        let p2 = sampleRGBA(in: img2, x: 30, y: 45)
        XCTAssertGreaterThan(p1.r, p1.b)
        XCTAssertGreaterThan(p2.r, p2.b)
        XCTAssertGreaterThan(p1.r, 120)
        XCTAssertGreaterThan(p2.r, 120)

        let thumb = try XCTUnwrap(BatchEditProcessor.renderPreviewThumbnail(from: data1, parameters: filter))
        XCTAssertGreaterThan(thumb.size.width, 0)
        XCTAssertGreaterThan(thumb.size.height, 0)
    }

    func testReferenceStyleAnalyzerExtractsWarmBWAndSplitToneLooks() throws {
        let warmFaded = makeSolidCIImage(red: 0.72, green: 0.56, blue: 0.42, width: 100, height: 100)
        let warmReport = ReferenceStyleAnalyzer.shared.analyze(ciImage: warmFaded)
        XCTAssertGreaterThan(warmReport.parameters.warmth, 0.08)
        XCTAssertGreaterThan(warmReport.parameters.fade, 0.03)
        XCTAssertTrue(warmReport.parameters.crop.isIdentity)
        XCTAssertFalse(warmReport.parameters.background.isActive)
        XCTAssertFalse(warmReport.palette.isEmpty)
        XCTAssertFalse(warmReport.styleSummary.isEmpty)

        let monoTop = makeSolidCIImage(red: 0.85, green: 0.85, blue: 0.85, width: 100, height: 50)
            .transformed(by: CGAffineTransform(translationX: 0, y: 50))
        let monoBottom = makeSolidCIImage(red: 0.15, green: 0.15, blue: 0.15, width: 100, height: 50)
        let monoImage = monoTop.composited(over: monoBottom).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        let monoReport = ReferenceStyleAnalyzer.shared.analyze(ciImage: monoImage)
        XCTAssertLessThanOrEqual(monoReport.parameters.saturation, -0.95)

        let coolShadow = makeSolidCIImage(red: 0.06, green: 0.14, blue: 0.24, width: 100, height: 50)
        let warmHigh = makeSolidCIImage(red: 0.96, green: 0.84, blue: 0.68, width: 100, height: 50)
            .transformed(by: CGAffineTransform(translationX: 0, y: 50))
        let splitImage = warmHigh.composited(over: coolShadow).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        let splitReport = ReferenceStyleAnalyzer.shared.analyze(ciImage: splitImage)
        XCTAssertGreaterThan(splitReport.parameters.colorGrading.shadowSaturation, 0.05)
        XCTAssertGreaterThan(splitReport.parameters.colorGrading.highlightSaturation, 0.05)
    }

    func testPresetBackupArchiveEncodeMergeAndFolderSync() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("QuickPhotosBackupTest-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let p1 = PhotoPreset(
            name: "Phim chiều ấm",
            parameters: EditParameters(exposure: 0.25, warmth: 0.35, fade: 0.15)
        )
        let p2 = PhotoPreset(
            name: "Chân dung nét",
            parameters: EditParameters(contrast: 0.20, clarity: 0.30)
        )

        let writtenURL = try PresetBackupManager.writeArchive(presets: [p1, p2], toFolder: tempRoot, createSubfolder: true)
        XCTAssertEqual(writtenURL.lastPathComponent, PresetBackupManager.backupFileName)
        XCTAssertEqual(writtenURL.deletingLastPathComponent().lastPathComponent, PresetBackupManager.defaultSubfolderName)
        XCTAssertTrue(fm.fileExists(atPath: writtenURL.path))

        let restoredFromParent = try PresetBackupManager.readArchive(fromFolder: tempRoot)
        let restoredFromSubfolder = try PresetBackupManager.readArchive(fromFolder: writtenURL.deletingLastPathComponent())
        XCTAssertEqual(restoredFromParent.count, 2)
        XCTAssertEqual(restoredFromSubfolder.count, 2)

        let storeFile = tempRoot.appendingPathComponent("LocalStore.json")
        let isolatedStore = PresetStore(fileURL: storeFile)

        let firstMerge = isolatedStore.mergeUserPresets(restoredFromParent)
        XCTAssertEqual(firstMerge.importedCount, 2)
        XCTAssertEqual(firstMerge.skippedDuplicateCount, 0)
        XCTAssertEqual(firstMerge.totalUserPresets, 2)

        let secondMerge = isolatedStore.mergeUserPresets(restoredFromParent)
        XCTAssertEqual(secondMerge.importedCount, 0)
        XCTAssertEqual(secondMerge.skippedDuplicateCount, 2)
        XCTAssertEqual(secondMerge.totalUserPresets, 2)

        let legacyData = try JSONEncoder().encode([p1])
        let legacyDecoded = try PresetBackupManager.decodePresets(from: legacyData)
        XCTAssertEqual(legacyDecoded.count, 1)
        XCTAssertEqual(legacyDecoded.first?.name, "Phim chiều ấm")
    }

    func testRasterizedProxyAndFastDraftRendering() throws {
        let neutral = makeSolidCIImage(red: 0.5, green: 0.5, blue: 0.5, width: 600, height: 300)
        let proxy = engine.rasterizeProxyImage(from: neutral, maxDimension: 200)
        XCTAssertEqual(proxy.extent.origin.x, 0, accuracy: 0.01)
        XCTAssertEqual(proxy.extent.origin.y, 0, accuracy: 0.01)
        XCTAssertEqual(proxy.extent.width, 200, accuracy: 1.0)
        XCTAssertEqual(proxy.extent.height, 100, accuracy: 1.0)

        var grading = ColorGradingParameters.identity
        grading.highlightHue = 40
        grading.highlightSaturation = 0.5

        let fastData = ColorCubeBuilder.cubeData(hsl: .identity, grading: grading, dimension: ColorCubeBuilder.fastDimension)
        XCTAssertEqual(fastData.count, 16 * 16 * 16 * 4 * MemoryLayout<Float>.size)

        let fullData = ColorCubeBuilder.cubeData(hsl: .identity, grading: grading)
        XCTAssertEqual(fullData.count, 24 * 24 * 24 * 4 * MemoryLayout<Float>.size)

        var params = EditParameters()
        params.warmth = 0.6
        params.noiseReduction = 0.5
        params.colorGrading = grading

        let fastCI = engine.apply(params, to: proxy, fastDraft: true)
        let fastCG = try XCTUnwrap(engine.renderCGImage(from: fastCI))
        let fastPixel = sampleRGBA(in: fastCG, x: 100, y: 50)
        XCTAssertGreaterThan(fastPixel.r, fastPixel.b)
    }

    func testMetalPreviewAspectFitRectCalculation() {
        let landscape = MetalImagePreviewView.aspectFitRect(
            imageSize: CGSize(width: 1600, height: 900),
            in: CGSize(width: 1000, height: 1000)
        )
        XCTAssertEqual(landscape.width, 1000, accuracy: 0.01)
        XCTAssertEqual(landscape.height, 562.5, accuracy: 0.01)
        XCTAssertEqual(landscape.origin.x, 0, accuracy: 0.01)
        XCTAssertEqual(landscape.origin.y, 218.75, accuracy: 0.01)

        let portrait = MetalImagePreviewView.aspectFitRect(
            imageSize: CGSize(width: 900, height: 1600),
            in: CGSize(width: 1000, height: 1000)
        )
        XCTAssertEqual(portrait.height, 1000, accuracy: 0.01)
        XCTAssertEqual(portrait.width, 562.5, accuracy: 0.01)
        XCTAssertEqual(portrait.origin.x, 218.75, accuracy: 0.01)
        XCTAssertEqual(portrait.origin.y, 0, accuracy: 0.01)

        let square = MetalImagePreviewView.aspectFitRect(
            imageSize: CGSize(width: 500, height: 500),
            in: CGSize(width: 1000, height: 600)
        )
        XCTAssertEqual(square.width, 600, accuracy: 0.01)
        XCTAssertEqual(square.height, 600, accuracy: 0.01)
        XCTAssertEqual(square.origin.x, 200, accuracy: 0.01)
        XCTAssertEqual(square.origin.y, 0, accuracy: 0.01)
    }

    func testPhotoLibraryBrowserGridHelpers() {
        XCTAssertEqual(PhotoLibraryBrowser.gridColumnsCount(for: 390), 3)
        XCTAssertEqual(PhotoLibraryBrowser.gridColumnsCount(for: 430), 3)
        XCTAssertEqual(PhotoLibraryBrowser.gridColumnsCount(for: 768), 4)
        XCTAssertEqual(PhotoLibraryBrowser.filterSummaryText(count: 42, filter: .recent), "42 ảnh gần đây")
        XCTAssertEqual(PhotoLibraryBrowser.filterSummaryText(count: 5, filter: .favorites), "5 ảnh yêu thích")
        XCTAssertEqual(PhotoLibraryFilter.allCases.count, 2)
    }

    func testSkinRetouchCodableMaskingAndRendering() throws {
        let legacyJSON = """
        {"exposure":0.2}
        """.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(EditParameters.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.skin, .identity)
        XCTAssertFalse(decodedLegacy.skin.isActive)
        XCTAssertTrue(decodedLegacy.skin.protectEyesAndLips)

        var params = EditParameters()
        params.skin = SkinRetouchParameters(smoothness: 0.6, whitening: 0.8, rosy: 0.4, protectEyesAndLips: true)
        let encoded = try JSONEncoder().encode(params)
        let decoded = try JSONDecoder().decode(EditParameters.self, from: encoded)
        XCTAssertEqual(decoded.skin, params.skin)
        XCTAssertTrue(decoded.activeSummaryTags.contains("Làm đẹp da"))

        let half = params.interpolated(amount: 0.5)
        XCTAssertEqual(half.skin.smoothness, 0.3, accuracy: 0.0001)
        XCTAssertEqual(half.skin.whitening, 0.4, accuracy: 0.0001)
        XCTAssertEqual(half.skin.rosy, 0.2, accuracy: 0.0001)
        XCTAssertTrue(half.skin.protectEyesAndLips)

        XCTAssertGreaterThan(SkinRetouchMaskBuilder.skinProbability(r: 0.88, g: 0.72, b: 0.60), 0.7)
        XCTAssertGreaterThan(SkinRetouchMaskBuilder.skinProbability(r: 0.76, g: 0.54, b: 0.42), 0.7)
        XCTAssertLessThan(SkinRetouchMaskBuilder.skinProbability(r: 0.20, g: 0.55, b: 0.92), 0.1)
        XCTAssertLessThan(SkinRetouchMaskBuilder.skinProbability(r: 0.20, g: 0.65, b: 0.25), 0.1)
        XCTAssertLessThan(SkinRetouchMaskBuilder.skinProbability(r: 0.75, g: 0.75, b: 0.75), 0.1)

        // Brighten skin subject only; preserve background outside subject mask
        let skinImage = makeSolidCIImage(red: 0.76, green: 0.54, blue: 0.42, width: 100, height: 100)
        let baseCG = try XCTUnwrap(engine.renderCGImage(from: skinImage, parameters: .identity))
        let basePixel = sampleRGBA(in: baseCG, x: 50, y: 50)
        let subjectMask = makeCenteredMask(width: 100, height: 100, boxSize: 40)

        var whitenParams = EditParameters()
        whitenParams.skin = SkinRetouchParameters(smoothness: 0.0, whitening: 0.85, rosy: 0.0, protectEyesAndLips: true)
        let whitenedCG = try XCTUnwrap(
            engine.renderCGImage(from: skinImage, parameters: whitenParams, subjectMask: subjectMask)
        )
        let insidePixel = sampleRGBA(in: whitenedCG, x: 50, y: 50)
        let outsidePixel = sampleRGBA(in: whitenedCG, x: 5, y: 5)
        XCTAssertGreaterThan(Int(insidePixel.r), Int(basePixel.r) + 5)
        XCTAssertGreaterThan(Int(insidePixel.g), Int(basePixel.g) + 5)
        XCTAssertGreaterThan(Int(insidePixel.b), Int(basePixel.b) + 5)
        XCTAssertEqual(Int(outsidePixel.r), Int(basePixel.r), accuracy: 2)
        XCTAssertEqual(Int(outsidePixel.g), Int(basePixel.g), accuracy: 2)
        XCTAssertEqual(Int(outsidePixel.b), Int(basePixel.b), accuracy: 2)

        // Blue sky must remain unchanged even with full-white subject mask
        let blueSky = makeSolidCIImage(red: 0.20, green: 0.55, blue: 0.92, width: 100, height: 100)
        let fullMask = makeSolidCIImage(red: 1.0, green: 1.0, blue: 1.0, width: 100, height: 100)
        let baseBlueCG = try XCTUnwrap(engine.renderCGImage(from: blueSky, parameters: .identity))
        let baseBlue = sampleRGBA(in: baseBlueCG, x: 50, y: 50)
        let retouchedBlueCG = try XCTUnwrap(
            engine.renderCGImage(from: blueSky, parameters: whitenParams, subjectMask: fullMask)
        )
        let afterBlue = sampleRGBA(in: retouchedBlueCG, x: 50, y: 50)
        XCTAssertEqual(Int(afterBlue.r), Int(baseBlue.r), accuracy: 3)
        XCTAssertEqual(Int(afterBlue.g), Int(baseBlue.g), accuracy: 3)
        XCTAssertEqual(Int(afterBlue.b), Int(baseBlue.b), accuracy: 3)

        // Eye/lip protection mask keeps protected center unchanged while brightening surrounding skin
        let excludedBox = [
            CGPoint(x: 0.35, y: 0.35),
            CGPoint(x: 0.65, y: 0.35),
            CGPoint(x: 0.65, y: 0.65),
            CGPoint(x: 0.35, y: 0.65)
        ]
        let protectionMask = try XCTUnwrap(
            SkinRetouchMaskBuilder.buildExclusionMask(
                imageSize: CGSize(width: 100, height: 100),
                normalizedExcludedPolygons: [excludedBox]
            )
        )
        let protectedCG = try XCTUnwrap(
            engine.renderCGImage(
                from: skinImage,
                parameters: whitenParams,
                subjectMask: fullMask,
                skinProtectionMask: protectionMask
            )
        )
        let protectedCenter = sampleRGBA(in: protectedCG, x: 50, y: 50)
        let unprotectedSkin = sampleRGBA(in: protectedCG, x: 15, y: 15)
        XCTAssertEqual(Int(protectedCenter.r), Int(basePixel.r), accuracy: 2)
        XCTAssertEqual(Int(protectedCenter.g), Int(basePixel.g), accuracy: 2)
        XCTAssertEqual(Int(protectedCenter.b), Int(basePixel.b), accuracy: 2)
        XCTAssertGreaterThan(Int(unprotectedSkin.r), Int(basePixel.r) + 5)
    }

    private func makeCenteredMask(width: Int, height: Int, boxSize: Int) -> CIImage {
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        let black = CIImage(color: .black).cropped(to: rect)
        let box = CGRect(
            x: (width - boxSize) / 2,
            y: (height - boxSize) / 2,
            width: boxSize,
            height: boxSize
        )
        let white = CIImage(color: .white).cropped(to: box)
        return white.composited(over: black).cropped(to: rect)
    }

    private func makeSolidCIImage(red: CGFloat, green: CGFloat, blue: CGFloat, width: Int, height: Int) -> CIImage {
        CIImage(color: CIColor(red: red, green: green, blue: blue, alpha: 1.0))
            .cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
    }

    private func sampleRGBA(in cgImage: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let width = cgImage.width
        let height = cgImage.height
        var rawData = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let ctx = CGContext(
            data: &rawData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        )
        ctx?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let clampedX = min(max(x, 0), width - 1)
        let clampedY = min(max(y, 0), height - 1)
        let index = (clampedY * width + clampedX) * 4
        return (rawData[index], rawData[index + 1], rawData[index + 2], rawData[index + 3])
    }
}
