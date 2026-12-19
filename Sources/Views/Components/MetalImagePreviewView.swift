import CoreImage
import Metal
import MetalKit
import SwiftUI

struct MetalImagePreviewView: UIViewRepresentable {
    let ciImage: CIImage?

    nonisolated static func aspectFitRect(imageSize: CGSize, in containerSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else {
            return .zero
        }
        let scale = min(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
        let targetW = imageSize.width * scale
        let targetH = imageSize.height * scale
        let originX = (containerSize.width - targetW) * 0.5
        let originY = (containerSize.height - targetH) * 0.5
        return CGRect(x: originX, y: originY, width: targetW, height: targetH)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.delegate = context.coordinator
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.framebufferOnly = false
        view.isOpaque = false
        view.layer.isOpaque = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.colorPixelFormat = .bgra8Unorm
        view.contentMode = .redraw
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.currentImage = ciImage
        uiView.setNeedsDisplay()
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        let device: MTLDevice?
        private let commandQueue: MTLCommandQueue?
        private let ciContext: CIContext?
        private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var currentImage: CIImage?

        override init() {
            let mtlDevice = MTLCreateSystemDefaultDevice()
            self.device = mtlDevice
            if let mtlDevice, let queue = mtlDevice.makeCommandQueue() {
                self.commandQueue = queue
                self.ciContext = CIContext(
                    mtlCommandQueue: queue,
                    options: [
                        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB) ?? CGColorSpaceCreateDeviceRGB(),
                        .cacheIntermediates: true
                    ]
                )
            } else {
                self.commandQueue = nil
                self.ciContext = nil
            }
            super.init()
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            view.setNeedsDisplay()
        }

        func draw(in view: MTKView) {
            guard let ciContext,
                  let commandQueue,
                  let drawable = view.currentDrawable,
                  let commandBuffer = commandQueue.makeCommandBuffer() else {
                return
            }

            let drawableSize = view.drawableSize
            guard drawableSize.width > 0, drawableSize.height > 0 else { return }
            let drawableBounds = CGRect(origin: .zero, size: drawableSize)

            autoreleasepool {
                let clearBackground = CIImage(color: .clear).cropped(to: drawableBounds)
                let outputImage: CIImage

                if let image = currentImage, !image.extent.isEmpty {
                    let ext = image.extent
                    let normalized = (ext.origin.x == 0 && ext.origin.y == 0)
                        ? image
                        : image.transformed(by: CGAffineTransform(translationX: -ext.origin.x, y: -ext.origin.y))

                    let fitRect = MetalImagePreviewView.aspectFitRect(imageSize: ext.size, in: drawableSize)
                    let sx = fitRect.width / max(ext.width, 1.0)
                    let sy = fitRect.height / max(ext.height, 1.0)
                    let fitted = normalized.transformed(
                        by: CGAffineTransform(scaleX: sx, y: sy)
                            .concatenating(CGAffineTransform(translationX: fitRect.origin.x, y: fitRect.origin.y))
                    )
                    outputImage = fitted.composited(over: clearBackground).cropped(to: drawableBounds)
                } else {
                    outputImage = clearBackground
                }

                let destination = CIRenderDestination(
                    width: Int(drawableSize.width),
                    height: Int(drawableSize.height),
                    pixelFormat: view.colorPixelFormat,
                    commandBuffer: commandBuffer,
                    mtlTextureProvider: { () -> MTLTexture in
                        drawable.texture
                    }
                )
                destination.colorSpace = srgbColorSpace
                destination.isFlipped = true
                _ = try? ciContext.startTask(toRender: outputImage, to: destination)
                commandBuffer.present(drawable)
                commandBuffer.commit()
            }
        }
    }
}
