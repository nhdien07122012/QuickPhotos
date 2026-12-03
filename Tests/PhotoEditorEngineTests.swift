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
