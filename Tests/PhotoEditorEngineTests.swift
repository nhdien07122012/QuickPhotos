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
        XCTAssertEqual(AdvancedSubTab.allCases.count, 4)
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

    func testReplicateCloudPayloadAndResponseParsing() throws {
        let imageBytes = Data([0xFF, 0xD8, 0xFF, 0x00, 0x10, 0x4A, 0x46])
        let body = ReplicateCloudEngine.buildMultipartFileBody(
            imageData: imageBytes,
            filename: "photo.jpg",
            mimeType: "image/jpeg",
            boundary: "TESTBOUNDARY"
        )
        let bodyText = String(data: body, encoding: .isoLatin1) ?? ""
        XCTAssertTrue(bodyText.contains("--TESTBOUNDARY\r\n"))
        XCTAssertTrue(bodyText.contains("name=\"content\""))
        XCTAssertTrue(bodyText.contains("filename=\"photo.jpg\""))
        XCTAssertTrue(bodyText.contains("Content-Type: image/jpeg"))
        XCTAssertTrue(bodyText.hasSuffix("--TESTBOUNDARY--\r\n"))
        XCTAssertNotNil(body.range(of: imageBytes))

        let codeFormerHigh = ReplicateCloudEngine.buildPredictionInput(
            imageURL: "https://example.com/a.jpg",
            options: CloudRestoreOptions(model: .codeFormer, fidelity: 1.7, upscaleFactor: 9)
        )
        XCTAssertEqual(codeFormerHigh["image"] as? String, "https://example.com/a.jpg")
        XCTAssertEqual(codeFormerHigh["codeformer_fidelity"] as? Double ?? -1.0, 1.0, accuracy: 0.0001)
        XCTAssertEqual(codeFormerHigh["upscale"] as? Int, 4)
        XCTAssertEqual(codeFormerHigh["face_upsample"] as? Bool, true)

        let codeFormerLow = ReplicateCloudEngine.buildPredictionInput(
            imageURL: "u",
            options: CloudRestoreOptions(model: .codeFormer, fidelity: -0.3, upscaleFactor: 0)
        )
        XCTAssertEqual(codeFormerLow["codeformer_fidelity"] as? Double ?? -1.0, 0.0, accuracy: 0.0001)
        XCTAssertEqual(codeFormerLow["upscale"] as? Int, 1)

        let clarityFaithful = ReplicateCloudEngine.buildPredictionInput(
            imageURL: "u",
            options: CloudRestoreOptions(model: .clarityUpscaler, fidelity: 1.0, upscaleFactor: 2)
        )
        XCTAssertEqual(clarityFaithful["creativity"] as? Double ?? -1.0, 0.15, accuracy: 0.0001)
        XCTAssertEqual(clarityFaithful["resemblance"] as? Double ?? -1.0, 1.0, accuracy: 0.0001)
        XCTAssertEqual(clarityFaithful["scale_factor"] as? Int, 2)
        XCTAssertEqual(clarityFaithful["output_format"] as? String, "png")

        let clarityCreative = ReplicateCloudEngine.buildPredictionInput(
            imageURL: "u",
            options: CloudRestoreOptions(model: .clarityUpscaler, fidelity: 0.0, upscaleFactor: 2)
        )
        XCTAssertEqual(clarityCreative["creativity"] as? Double ?? -1.0, 0.5, accuracy: 0.0001)
        XCTAssertEqual(clarityCreative["resemblance"] as? Double ?? -1.0, 0.5, accuracy: 0.0001)

        let singleOutput = Data("""
        {"id":"abc","status":"succeeded","output":"https://replicate.delivery/x/out.png"}
        """.utf8)
        let single = try ReplicateCloudEngine.parsePredictionStatus(from: singleOutput)
        XCTAssertEqual(single.id, "abc")
        XCTAssertTrue(single.isSucceeded)
        XCTAssertEqual(single.outputURLs, ["https://replicate.delivery/x/out.png"])

        let arrayOutput = Data("""
        {"id":"def","status":"succeeded","output":["https://replicate.delivery/y/1.png","https://replicate.delivery/y/2.png"]}
        """.utf8)
        let multi = try ReplicateCloudEngine.parsePredictionStatus(from: arrayOutput)
        XCTAssertEqual(multi.outputURLs.count, 2)
        XCTAssertEqual(multi.outputURLs.first, "https://replicate.delivery/y/1.png")

        let failedOutput = Data("""
        {"id":"zzz","status":"failed","error":"boom","output":null}
        """.utf8)
        let failed = try ReplicateCloudEngine.parsePredictionStatus(from: failedOutput)
        XCTAssertTrue(failed.isFailed)
        XCTAssertTrue(failed.isTerminal)
        XCTAssertEqual(failed.errorMessage, "boom")
        XCTAssertTrue(failed.outputURLs.isEmpty)

        let processing = try ReplicateCloudEngine.parsePredictionStatus(
            from: Data("{\"id\":\"p\",\"status\":\"processing\"}".utf8)
        )
        XCTAssertFalse(processing.isTerminal)

        XCTAssertThrowsError(try ReplicateCloudEngine.parsePredictionStatus(from: Data("{}".utf8)))
        XCTAssertEqual(AIEnhanceMode.allCases.count, 3)
    }

    func testKeychainTokenMaskingAndValidation() {
        XCTAssertEqual(KeychainTokenStore.maskToken("r8_abcdefgh1234"), "r8_****1234")
        XCTAssertEqual(KeychainTokenStore.maskToken(""), "")
        XCTAssertEqual(KeychainTokenStore.maskToken("abc"), "****")
        XCTAssertEqual(KeychainTokenStore.maskToken("  r8_abcdefgh1234  "), "r8_****1234")

        XCTAssertFalse(KeychainTokenStore.isPlausibleToken(""))
        XCTAssertFalse(KeychainTokenStore.isPlausibleToken("      "))
        XCTAssertFalse(KeychainTokenStore.isPlausibleToken("short"))
        XCTAssertTrue(KeychainTokenStore.isPlausibleToken("r8_validtoken"))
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
