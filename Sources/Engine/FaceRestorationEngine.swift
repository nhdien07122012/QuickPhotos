import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreML
import Foundation
import Vision

enum FaceRestorationError: LocalizedError {
    case modelNotDownloaded
    case downloadFailed(String)
    case compileFailed(String)
    case invalidSourceImage
    case noFacesDetected
    case predictionFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .modelNotDownloaded:
            return "Chưa tải mô hình phục hồi khuôn mặt GFPGAN. Hãy tải mô hình trước khi chạy."
        case .downloadFailed(let detail):
            return "Không thể tải mô hình GFPGAN: \(detail)"
        case .compileFailed(let detail):
            return "Không thể biên dịch mô hình GFPGAN trên thiết bị: \(detail)"
        case .invalidSourceImage:
            return "Không thể đọc dữ liệu ảnh đầu vào để phục hồi khuôn mặt."
        case .noFacesDetected:
            return "Không phát hiện khuôn mặt nào trong ảnh."
        case .predictionFailed(let detail):
            return "Lỗi khi phục hồi khuôn mặt bằng AI: \(detail)"
        case .cancelled:
            return "Đã hủy quá trình phục hồi khuôn mặt."
        }
    }
}

struct FaceRestorationResult: @unchecked Sendable {
    let image: CIImage
    let restoredFaceCount: Int
}

// MARK: - Model storage and on-demand download

private final class ModelDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let onBytes: @Sendable (Int64, Int64) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var task: URLSessionDownloadTask?
    private var session: URLSession?
    private var isCancelled = false
    private var isFinished = false
    private var storedError: Error?

    init(destination: URL, onBytes: @escaping @Sendable (Int64, Int64) -> Void) {
        self.destination = destination
        self.onBytes = onBytes
    }

    func start(url: URL) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            lock.lock()
            continuation = cont
            let cancelledEarly = isCancelled
            lock.unlock()

            if cancelledEarly {
                finish(with: FaceRestorationError.cancelled)
                return
            }

            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 60
            config.timeoutIntervalForResource = 3600
            let newSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            let newTask = newSession.downloadTask(with: url)

            lock.lock()
            session = newSession
            task = newTask
            let cancelledNow = isCancelled
            lock.unlock()

            if cancelledNow {
                newTask.cancel()
            }
            newTask.resume()
        }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let currentTask = task
        lock.unlock()
        currentTask?.cancel()
    }

    private func finish(with error: Error?) {
        lock.lock()
        if isFinished {
            lock.unlock()
            return
        }
        isFinished = true
        let cont = continuation
        continuation = nil
        let currentSession = session
        lock.unlock()

        currentSession?.finishTasksAndInvalidate()
        if let error {
            cont?.resume(throwing: error)
        } else {
            cont?.resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onBytes(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            lock.lock()
            storedError = FaceRestorationError.downloadFailed("Máy chủ trả về mã lỗi \(http.statusCode).")
            lock.unlock()
            return
        }
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: location, to: destination)
        } catch {
            lock.lock()
            storedError = FaceRestorationError.downloadFailed(error.localizedDescription)
            lock.unlock()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let pending = storedError
        let cancelled = isCancelled
        lock.unlock()

        if let error {
            let nsError = error as NSError
            if cancelled || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled) {
                finish(with: FaceRestorationError.cancelled)
            } else {
                finish(with: FaceRestorationError.downloadFailed(error.localizedDescription))
            }
            return
        }
        finish(with: pending)
    }
}

final class GFPGANModelManager: @unchecked Sendable {
    static let shared = GFPGANModelManager()

    static let manifestURL = URL(string: "https://huggingface.co/mlboydaisuke/GFPGAN-CoreML/resolve/main/GFPGAN.mlpackage/Manifest.json")!
    static let modelWeightsURL = URL(string: "https://huggingface.co/mlboydaisuke/GFPGAN-CoreML/resolve/main/GFPGAN.mlpackage/Data/com.apple.CoreML/model.mlmodel")!
    static let expectedModelBytes: Int64 = 337_392_296
    static let compiledModelName = "GFPGAN.mlmodelc"
    static let stagingPackageName = "GFPGAN.mlpackage"

    private let lock = NSLock()
    private var cachedModel: MLModel?

    var baseDirectory: URL {
        let fm = FileManager.default
        let support = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fm.temporaryDirectory
        return support.appendingPathComponent("QuickPhotosModels", isDirectory: true)
    }

    var compiledModelURL: URL {
        baseDirectory.appendingPathComponent(Self.compiledModelName, isDirectory: true)
    }

    private var stagingPackageURL: URL {
        baseDirectory.appendingPathComponent(Self.stagingPackageName, isDirectory: true)
    }

    var isModelInstalled: Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: compiledModelURL.path, isDirectory: &isDir) && isDir.boolValue
    }

    var installedDiskSizeBytes: Int64 {
        guard isModelInstalled else { return 0 }
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileSizeKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: compiledModelURL,
            includingPropertiesForKeys: keys
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }

    func loadModel() throws -> MLModel {
        lock.lock()
        defer { lock.unlock() }
        if let cachedModel {
            return cachedModel
        }
        guard isModelInstalled else {
            throw FaceRestorationError.modelNotDownloaded
        }
        do {
            let config = MLModelConfiguration()
            config.computeUnits = .all
            let model = try MLModel(contentsOf: compiledModelURL, configuration: config)
            cachedModel = model
            return model
        } catch {
            throw FaceRestorationError.predictionFailed("Không thể khởi tạo mô hình GFPGAN (\(error.localizedDescription)).")
        }
    }

    func invalidateCache() {
        lock.lock()
        cachedModel = nil
        lock.unlock()
    }

    func deleteInstalledModel() throws {
        invalidateCache()
        let fm = FileManager.default
        if fm.fileExists(atPath: compiledModelURL.path) {
            try fm.removeItem(at: compiledModelURL)
        }
        if fm.fileExists(atPath: stagingPackageURL.path) {
            try fm.removeItem(at: stagingPackageURL)
        }
    }

    func downloadAndInstall(onProgress: @escaping @Sendable (Double, String) -> Void) async throws {
        let fm = FileManager.default
        let base = baseDirectory
        try fm.createDirectory(at: base, withIntermediateDirectories: true)

        let staging = stagingPackageURL
        if fm.fileExists(atPath: staging.path) {
            try? fm.removeItem(at: staging)
        }
        let weightsDir = staging.appendingPathComponent("Data/com.apple.CoreML", isDirectory: true)
        try fm.createDirectory(at: weightsDir, withIntermediateDirectories: true)
        let weightsFile = weightsDir.appendingPathComponent("model.mlmodel")
        let manifestFile = staging.appendingPathComponent("Manifest.json")

        defer {
            try? FileManager.default.removeItem(at: staging)
        }

        onProgress(0.0, "Đang chuẩn bị tải mô hình GFPGAN...")

        do {
            var manifestRequest = URLRequest(url: Self.manifestURL)
            manifestRequest.timeoutInterval = 60
            let (manifestData, manifestResponse) = try await URLSession.shared.data(for: manifestRequest)
            if let http = manifestResponse as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw FaceRestorationError.downloadFailed("Máy chủ trả về mã lỗi \(http.statusCode).")
            }
            try manifestData.write(to: manifestFile, options: .atomic)
        } catch let error as FaceRestorationError {
            throw error
        } catch is CancellationError {
            throw FaceRestorationError.cancelled
        } catch {
            if (error as NSError).code == NSURLErrorCancelled {
                throw FaceRestorationError.cancelled
            }
            throw FaceRestorationError.downloadFailed(error.localizedDescription)
        }

        let expected = Self.expectedModelBytes
        let delegate = ModelDownloadDelegate(destination: weightsFile) { written, total in
            let denominator = total > 0 ? total : expected
            let fraction = min(max(Double(written) / Double(max(denominator, 1)), 0.0), 1.0)
            let doneMB = Int(written / 1_048_576)
            let totalMB = Int(denominator / 1_048_576)
            onProgress(fraction * 0.90, "Đang tải mô hình GFPGAN (\(doneMB) / \(totalMB) MB)...")
        }

        try await withTaskCancellationHandler {
            try await delegate.start(url: Self.modelWeightsURL)
        } onCancel: {
            delegate.cancel()
        }

        if Task.isCancelled {
            throw FaceRestorationError.cancelled
        }

        onProgress(0.92, "Đang biên dịch mô hình CoreML trên iPhone...")

        let compiledTemp: URL
        do {
            compiledTemp = try await MLModel.compileModel(at: staging)
        } catch {
            throw FaceRestorationError.compileFailed(error.localizedDescription)
        }

        invalidateCache()
        let finalURL = compiledModelURL
        if fm.fileExists(atPath: finalURL.path) {
            try fm.removeItem(at: finalURL)
        }
        try fm.moveItem(at: compiledTemp, to: finalURL)

        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        var mutableBase = base
        try? mutableBase.setResourceValues(excluded)
        var mutableModel = finalURL
        try? mutableModel.setResourceValues(excluded)

        onProgress(1.0, "Đã cài đặt mô hình GFPGAN.")
    }
}

// MARK: - Face restoration engine

final class FaceRestorationEngine: @unchecked Sendable {
    static let shared = FaceRestorationEngine()

    static let tileSize: CGFloat = 512.0
    static let maxFaces = 12
    static let detectionMaxDimension: CGFloat = 2400.0
    static let templateLeftEye = CGPoint(x: 193.0, y: 272.0)
    static let templateRightEye = CGPoint(x: 319.0, y: 272.0)
    static let templateEyeDistance: CGFloat = 126.0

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
        GFPGANModelManager.shared.isModelInstalled
    }

    // MARK: Alignment

    static func computeAlignmentTransform(
        boundingBox: CGRect,
        leftEye: CGPoint?,
        rightEye: CGPoint?,
        rollRadians: Double?,
        imageSize: CGSize
    ) -> CGAffineTransform {
        let maxDim = max(boundingBox.width, boundingBox.height)

        if let leftEye, let rightEye {
            var e1 = leftEye
            var e2 = rightEye
            if abs(rollRadians ?? 0.0) <= Double.pi / 2.0, e1.x > e2.x {
                swap(&e1, &e2)
            }
            let dx = e2.x - e1.x
            let dy = e2.y - e1.y
            let eyeDist = hypot(dx, dy)
            if eyeDist >= maxDim * 0.14, eyeDist > 0.0001 {
                let eyeCenter = CGPoint(x: (e1.x + e2.x) / 2.0, y: (e1.y + e2.y) / 2.0)
                let angle = atan2(dy, dx)
                let rawScale = templateEyeDistance / eyeDist
                let lower = tileSize / (maxDim * 3.0)
                let upper = tileSize / (maxDim * 1.35)
                let s = min(max(rawScale, lower), upper)
                return CGAffineTransform(translationX: -eyeCenter.x, y: -eyeCenter.y)
                    .concatenating(CGAffineTransform(rotationAngle: -angle))
                    .concatenating(CGAffineTransform(scaleX: s, y: s))
                    .concatenating(CGAffineTransform(translationX: 256.0, y: 272.0))
            }
        }

        let side = max(maxDim * 1.95, 1.0)
        let center = CGPoint(x: boundingBox.midX, y: boundingBox.midY + boundingBox.height * 0.06)
        let s = tileSize / side
        return CGAffineTransform(translationX: -center.x, y: -center.y)
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: 256.0, y: 256.0))
    }

    // MARK: Mask and compositing

    static func makeSoftFaceMask(size: Int = 512, strength: Double = 1.0) -> CIImage {
        let level = CGFloat(min(max(strength, 0.0), 1.0))
        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        let space = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return CIImage(color: .black).cropped(to: rect)
        }
        ctx.setFillColor(gray: 0.0, alpha: 1.0)
        ctx.fill(rect)
        ctx.setFillColor(gray: level, alpha: 1.0)
        ctx.fillEllipse(in: rect.insetBy(dx: 56, dy: 56))

        guard let cg = ctx.makeImage() else {
            return CIImage(color: .black).cropped(to: rect)
        }
        let raw = CIImage(cgImage: cg, options: [.colorSpace: NSNull()])
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = raw.clampedToExtent()
        blur.radius = 24
        return (blur.outputImage ?? raw).cropped(to: rect)
    }

    static func compositeRestoredFace(
        _ restoredFace: CIImage,
        onto canvas: CIImage,
        alignmentTransform: CGAffineTransform,
        strength: Double
    ) -> CIImage {
        let inverse = alignmentTransform.inverted()
        let warpedRestored = restoredFace.transformed(by: inverse)
        let warpedMask = makeSoftFaceMask(size: Int(tileSize), strength: strength).transformed(by: inverse)

        let blackBase = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: canvas.extent)
        let fullMask = warpedMask.composited(over: blackBase).cropped(to: canvas.extent)

        let blend = CIFilter.blendWithMask()
        blend.inputImage = warpedRestored
        blend.backgroundImage = canvas
        blend.maskImage = fullMask
        return (blend.outputImage ?? canvas).cropped(to: canvas.extent)
    }

    // MARK: Restoration

    func restoreFaces(
        in ciImage: CIImage,
        strength: Double = 0.85,
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) throws -> FaceRestorationResult {
        let model = try GFPGANModelManager.shared.loadModel()
        let desc = model.modelDescription
        let inputName = desc.inputDescriptionsByName.keys.first ?? "x_1"
        let outputName = desc.outputDescriptionsByName.keys.first ?? "activation_out"

        let normalizedCI = normalizeOrigin(of: ciImage)
        let fullSize = normalizedCI.extent.size
        guard fullSize.width > 0, fullSize.height > 0 else {
            throw FaceRestorationError.invalidSourceImage
        }

        let observations = try detectFaces(in: normalizedCI)
        guard !observations.isEmpty else {
            throw FaceRestorationError.noFacesDetected
        }

        let sorted = observations
            .sorted { $0.boundingBox.width * $0.boundingBox.height > $1.boundingBox.width * $1.boundingBox.height }
            .prefix(Self.maxFaces)
        let faces = Array(sorted)
        let totalFaces = faces.count
        onProgress?(0, totalFaces)

        let tileRect = CGRect(x: 0, y: 0, width: Self.tileSize, height: Self.tileSize)
        let clamped = normalizedCI.clampedToExtent()
        var workingCanvas = normalizedCI
        var processedCount = 0

        for (index, face) in faces.enumerated() {
            if Task.isCancelled {
                throw FaceRestorationError.cancelled
            }

            let box = VNImageRectForNormalizedRect(face.boundingBox, Int(fullSize.width), Int(fullSize.height))
            let leftEye = Self.eyeCenter(of: face, preferLeft: true, in: box)
            let rightEye = Self.eyeCenter(of: face, preferLeft: false, in: box)
            let transform = Self.computeAlignmentTransform(
                boundingBox: box,
                leftEye: leftEye,
                rightEye: rightEye,
                rollRadians: face.roll?.doubleValue,
                imageSize: fullSize
            )

            try autoreleasepool {
                let patch = clamped.transformed(by: transform).cropped(to: tileRect)
                guard let patchCG = ciContext.createCGImage(
                    patch,
                    from: tileRect,
                    format: .RGBA8,
                    colorSpace: srgbColorSpace
                ) else {
                    throw FaceRestorationError.invalidSourceImage
                }

                let outputProvider: MLFeatureProvider
                do {
                    let featureValue = try MLFeatureValue(
                        cgImage: patchCG,
                        pixelsWide: Int(Self.tileSize),
                        pixelsHigh: Int(Self.tileSize),
                        pixelFormatType: kCVPixelFormatType_32BGRA
                    )
                    let provider = try MLDictionaryFeatureProvider(dictionary: [inputName: featureValue])
                    outputProvider = try model.prediction(from: provider)
                } catch {
                    throw FaceRestorationError.predictionFailed(error.localizedDescription)
                }

                guard let outBuffer = outputProvider.featureValue(for: outputName)?.imageBufferValue else {
                    throw FaceRestorationError.predictionFailed("Định dạng đầu ra của mô hình không phải là ảnh.")
                }

                var restoredCI = CIImage(cvPixelBuffer: outBuffer, options: [.colorSpace: srgbColorSpace])
                restoredCI = normalizeOrigin(of: restoredCI)
                let outW = restoredCI.extent.width
                let outH = restoredCI.extent.height
                if outW > 0, outH > 0, abs(outW - Self.tileSize) > 0.5 || abs(outH - Self.tileSize) > 0.5 {
                    restoredCI = restoredCI.transformed(
                        by: CGAffineTransform(scaleX: Self.tileSize / outW, y: Self.tileSize / outH)
                    )
                }

                guard let restoredCG = ciContext.createCGImage(
                    restoredCI,
                    from: tileRect,
                    format: .RGBA8,
                    colorSpace: srgbColorSpace
                ) else {
                    throw FaceRestorationError.predictionFailed("Không thể đọc ảnh khuôn mặt đã phục hồi.")
                }

                let restoredFace = CIImage(cgImage: restoredCG)
                workingCanvas = Self.compositeRestoredFace(
                    restoredFace,
                    onto: workingCanvas,
                    alignmentTransform: transform,
                    strength: strength
                )
            }

            processedCount += 1
            onProgress?(index + 1, totalFaces)
        }

        guard processedCount > 0 else {
            throw FaceRestorationError.noFacesDetected
        }

        let extent = normalizedCI.extent
        guard let finalCG = ciContext.createCGImage(
            workingCanvas,
            from: extent,
            format: .RGBA8,
            colorSpace: srgbColorSpace
        ) else {
            throw FaceRestorationError.predictionFailed("Không thể tổng hợp ảnh đầu ra.")
        }

        return FaceRestorationResult(
            image: normalizeOrigin(of: CIImage(cgImage: finalCG)),
            restoredFaceCount: processedCount
        )
    }

    // MARK: Helpers

    private func detectFaces(in image: CIImage) throws -> [VNFaceObservation] {
        let extent = image.extent
        let longest = max(extent.width, extent.height)
        var detectionCI = image
        if longest > Self.detectionMaxDimension {
            let scale = Self.detectionMaxDimension / longest
            detectionCI = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }
        let detectionExtent = detectionCI.extent
        guard let detectionCG = ciContext.createCGImage(
            detectionCI,
            from: detectionExtent,
            format: .RGBA8,
            colorSpace: srgbColorSpace
        ) else {
            throw FaceRestorationError.invalidSourceImage
        }

        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: detectionCG, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw FaceRestorationError.predictionFailed("Không thể dò khuôn mặt (\(error.localizedDescription)).")
        }
        return request.results ?? []
    }

    private static func eyeCenter(of face: VNFaceObservation, preferLeft: Bool, in box: CGRect) -> CGPoint? {
        guard let landmarks = face.landmarks else { return nil }
        let pupil = preferLeft ? landmarks.leftPupil : landmarks.rightPupil
        let contour = preferLeft ? landmarks.leftEye : landmarks.rightEye
        let region = (pupil?.pointCount ?? 0) > 0 ? pupil : contour
        guard let points = region?.normalizedPoints, !points.isEmpty else { return nil }
        let meanX = points.reduce(0.0) { $0 + CGFloat($1.x) } / CGFloat(points.count)
        let meanY = points.reduce(0.0) { $0 + CGFloat($1.y) } / CGFloat(points.count)
        return CGPoint(x: box.minX + meanX * box.width, y: box.minY + meanY * box.height)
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
