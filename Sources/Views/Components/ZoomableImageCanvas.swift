import SwiftUI

struct ZoomableImageCanvas: View {
    let image: UIImage?
    let isLoading: Bool
    @Binding var isComparingOriginal: Bool

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(white: 0.06)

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
                            Text("Ảnh gốc")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.black.opacity(0.75))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Spacer()
                        }
                        .padding(12)
                        Spacer()
                    }
                }

                if isLoading {
                    ProgressView("Đang tải ảnh...")
                        .padding(16)
                        .background(Color(white: 0.12).opacity(0.9))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
