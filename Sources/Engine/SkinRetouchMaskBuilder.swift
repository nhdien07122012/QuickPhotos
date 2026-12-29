import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Vision

enum SkinRetouchMaskBuilder {
    static let cubeDimension = 32

    private static let cachedSkinCubeData: Data = buildSkinCubeData(dimension: cubeDimension)

    static func skinProbability(r: Double, g: Double, b: Double) -> Double {
        let crClamped = min(max(r, 0.0), 1.0)
        let cgClamped = min(max(g, 0.0), 1.0)
        let cbClamped = min(max(b, 0.0), 1.0)

        let r255 = crClamped * 255.0
        let g255 = cgClamped * 255.0
        let b255 = cbClamped * 255.0

        let y = 0.299 * r255 + 0.587 * g255 + 0.114 * b255
        let cb = 128.0 - 0.168736 * r255 - 0.331264 * g255 + 0.5 * b255
        let cr = 128.0 + 0.5 * r255 - 0.418688 * g255 - 0.081312 * b255

        let wCb = smoothRange(x: cb, low: 77.0, high: 127.0, feather: 12.0)
        let wCr = smoothRange(x: cr, low: 133.0, high: 175.0, feather: 12.0)
        let wY = smoothstep(edge0: 32.0, edge1: 68.0, x: y)
        let wRG = smoothstep(edge0: -4.0, edge1: 12.0, x: r255 - g255)
        let wRB = smoothstep(edge0: 4.0, edge1: 22.0, x: r255 - b255)

        let maxC = max(crClamped, max(cgClamped, cbClamped))
        let minC = min(crClamped, min(cgClamped, cbClamped))
        let sat = maxC > 0.0001 ? (maxC - minC) / maxC : 0.0
        let wSat = smoothstep(edge0: 0.06, edge1: 0.16, x: sat) * (1.0 - smoothstep(edge0: 0.68, edge1: 0.88, x: sat))

        return min(max(wCb * wCr * wY * wRG * wRB * wSat, 0.0), 1.0)
    }

    static func skinColorMask(for ciImage: CIImage, colorSpace: CGColorSpace) -> CIImage {
        let extent = ciImage.extent
        guard !extent.isEmpty else {
            return CIImage(color: .black).cropped(to: extent)
        }

        let cubeFilter = CIFilter.colorCubeWithColorSpace()
        cubeFilter.inputImage = ciImage
        cubeFilter.cubeDimension = Float(cubeDimension)
        cubeFilter.cubeData = cachedSkinCubeData
        cubeFilter.colorSpace = colorSpace
        return cubeFilter.outputImage?.cropped(to: extent) ?? CIImage(color: .black).cropped(to: extent)
    }

    static func generateFeatureProtectionMaskWithCount(for ciImage: CIImage) -> (mask: CIImage?, faceCount: Int) {
        let extent = ciImage.extent
        guard !extent.isEmpty else { return (nil, 0) }

        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(ciImage: ciImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return (nil, 0)
        }

        guard let faces = request.results, !faces.isEmpty else {
            return (nil, 0)
        }

        var polygons: [[CGPoint]] = []
        let unitSize = CGSize(width: 1.0, height: 1.0)

        for face in faces {
            guard let landmarks = face.landmarks else { continue }
            if let leftEye = landmarks.leftEye {
                let pts = expandedPolygon(leftEye.pointsInImage(imageSize: unitSize), scale: 1.30)
                if pts.count >= 3 { polygons.append(pts) }
            }
            if let rightEye = landmarks.rightEye {
                let pts = expandedPolygon(rightEye.pointsInImage(imageSize: unitSize), scale: 1.30)
                if pts.count >= 3 { polygons.append(pts) }
            }
            if let leftEyebrow = landmarks.leftEyebrow {
                let pts = expandedPolygon(leftEyebrow.pointsInImage(imageSize: unitSize), scale: 1.30)
                if pts.count >= 3 { polygons.append(pts) }
            }
            if let rightEyebrow = landmarks.rightEyebrow {
                let pts = expandedPolygon(rightEyebrow.pointsInImage(imageSize: unitSize), scale: 1.30)
                if pts.count >= 3 { polygons.append(pts) }
            }
            if let outerLips = landmarks.outerLips {
                let pts = expandedPolygon(outerLips.pointsInImage(imageSize: unitSize), scale: 1.18)
                if pts.count >= 3 { polygons.append(pts) }
            }
        }

        guard let mask = buildExclusionMask(imageSize: extent.size, normalizedExcludedPolygons: polygons) else {
            return (nil, faces.count)
        }

        if extent.origin != .zero {
            let shifted = mask.transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
                .cropped(to: extent)
            return (shifted, faces.count)
        }
        return (mask, faces.count)
    }

    static func generateFeatureProtectionMask(for ciImage: CIImage) -> CIImage? {
        generateFeatureProtectionMaskWithCount(for: ciImage).mask
    }

    static func buildExclusionMask(imageSize: CGSize, normalizedExcludedPolygons: [[CGPoint]]) -> CIImage? {
        guard imageSize.width > 1, imageSize.height > 1, !normalizedExcludedPolygons.isEmpty else {
            return nil
        }

        let maxCanvasSide: CGFloat = 1024.0
        let longestSide = max(imageSize.width, imageSize.height)
        let canvasScale = longestSide > maxCanvasSide ? (maxCanvasSide / longestSide) : 1.0
        let canvasWidth = max(Int((imageSize.width * canvasScale).rounded()), 1)
        let canvasHeight = max(Int((imageSize.height * canvasScale).rounded()), 1)

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let context = CGContext(
            data: nil,
            width: canvasWidth,
            height: canvasHeight,
            bitsPerComponent: 8,
            bytesPerRow: canvasWidth * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        let w = CGFloat(canvasWidth)
        let h = CGFloat(canvasHeight)

        // Nen trang = 1.0 (cho phep lam dep da)
        context.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))

        // Vung den = 0.0 (bao ve mat, chan may va moi)
        context.setFillColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
        context.setStrokeColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.setLineWidth(max(2.0, min(w, h) * 0.012))

        for polygon in normalizedExcludedPolygons where polygon.count >= 3 {
            let path = CGMutablePath()
            let first = CGPoint(x: polygon[0].x * w, y: polygon[0].y * h)
            path.move(to: first)
            for point in polygon.dropFirst() {
                path.addLine(to: CGPoint(x: point.x * w, y: point.y * h))
            }
            path.closeSubpath()
            context.addPath(path)
            context.drawPath(using: .fillStroke)
        }

        guard let cgMask = context.makeImage() else {
            return nil
        }

        var maskCI = CIImage(cgImage: cgMask)
        let targetRect = CGRect(origin: .zero, size: imageSize)
        if maskCI.extent.width > 0 && maskCI.extent.height > 0 &&
            (abs(maskCI.extent.width - imageSize.width) > 0.5 || abs(maskCI.extent.height - imageSize.height) > 0.5) {
            maskCI = maskCI.transformed(
                by: CGAffineTransform(
                    scaleX: imageSize.width / maskCI.extent.width,
                    y: imageSize.height / maskCI.extent.height
                )
            )
        }

        let blurRadius = Float(max(1.5, min(imageSize.width, imageSize.height) * 0.008))
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = maskCI.clampedToExtent()
        blur.radius = blurRadius
        return blur.outputImage?.cropped(to: targetRect) ?? maskCI.cropped(to: targetRect)
    }

    private static func buildSkinCubeData(dimension n: Int) -> Data {
        var floats = [Float]()
        floats.reserveCapacity(n * n * n * 4)

        for bIdx in 0..<n {
            let b = Double(bIdx) / Double(n - 1)
            for gIdx in 0..<n {
                let g = Double(gIdx) / Double(n - 1)
                for rIdx in 0..<n {
                    let r = Double(rIdx) / Double(n - 1)
                    let p = Float(skinProbability(r: r, g: g, b: b))
                    floats.append(p)
                    floats.append(p)
                    floats.append(p)
                    floats.append(1.0)
                }
            }
        }

        return floats.withUnsafeBytes { Data($0) }
    }

    private static func expandedPolygon(_ points: [CGPoint], scale: CGFloat) -> [CGPoint] {
        guard !points.isEmpty else { return [] }
        let sumX = points.reduce(CGFloat(0)) { $0 + $1.x }
        let sumY = points.reduce(CGFloat(0)) { $0 + $1.y }
        let cx = sumX / CGFloat(points.count)
        let cy = sumY / CGFloat(points.count)
        return points.map { point in
            CGPoint(
                x: min(max(cx + (point.x - cx) * scale, 0.0), 1.0),
                y: min(max(cy + (point.y - cy) * scale, 0.0), 1.0)
            )
        }
    }

    private static func smoothstep(edge0: Double, edge1: Double, x: Double) -> Double {
        guard edge1 != edge0 else { return x >= edge1 ? 1.0 : 0.0 }
        let t = min(max((x - edge0) / (edge1 - edge0), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    private static func smoothRange(x: Double, low: Double, high: Double, feather: Double) -> Double {
        let lowerEdge = smoothstep(edge0: low - feather, edge1: low, x: x)
        let upperEdge = 1.0 - smoothstep(edge0: high, edge1: high + feather, x: x)
        return lowerEdge * upperEdge
    }
}
