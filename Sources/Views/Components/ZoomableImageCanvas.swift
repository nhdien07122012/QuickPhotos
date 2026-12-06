import SwiftUI

struct ZoomableImageCanvas: View {
    let image: UIImage?
    let isLoading: Bool
    var showTransparencyGrid: Bool = false
    @Binding var isComparingOriginal: Bool

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AppTheme.canvasBackground

                if showTransparencyGrid && image != nil {
                    TransparencyCheckerboardView()
                }

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .scaleEffect(scale)
                        .offset(offset)
                        .contentShape(Rectangle())
                        .gesture(
                            MagnifyGesture()
                                .onChanged { value in
                                    let next = lastScale * value.magnification
                                    scale = min(max(next, 1.0), 5.0)
                                }
                                .onEnded { _ in
                                    lastScale = scale
                                    if scale <= 1.01 {
                                        resetTransform()
                                    }
                                }
                        )
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 6)
                                .onChanged { value in
                                    guard scale > 1.01 else { return }
                                    offset = CGSize(
                                        width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    if scale > 1.01 {
                                        lastOffset = offset
                                    }
                                }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.easeOut(duration: 0.2)) {
                                resetTransform()
                            }
                        }
                        .onLongPressGesture(minimumDuration: 0.15, pressing: { pressing in
                            isComparingOriginal = pressing
                        }, perform: {})
                }

                if isComparingOriginal && image != nil {
                    VStack {
                        HStack {
                            Label("Ảnh gốc", systemImage: "eye")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .liquidGlassCapsule()
                            Spacer()
                        }
                        .padding(14)
                        Spacer()
                    }
                }

                if isLoading {
                    ProgressView("Đang tải ảnh...")
                        .padding(16)
                        .liquidGlassSurface(cornerRadius: 16)
                }
            }
        }
        .clipped()
    }

    private func resetTransform() {
        scale = 1.0
        lastScale = 1.0
        offset = .zero
        lastOffset = .zero
    }
}

private struct TransparencyCheckerboardView: View {
    var body: some View {
        Canvas { context, size in
            let cellSize: CGFloat = 14
            let rows = Int(ceil(size.height / cellSize))
            let cols = Int(ceil(size.width / cellSize))
            let altColor = Color.primary.opacity(0.08)

            for r in 0..<rows {
                for c in 0..<cols where (r + c).isMultiple(of: 2) {
                    let rect = CGRect(
                        x: CGFloat(c) * cellSize,
                        y: CGFloat(r) * cellSize,
                        width: cellSize,
                        height: cellSize
                    )
                    context.fill(Path(rect), with: .color(altColor))
                }
            }
        }
    }
}
