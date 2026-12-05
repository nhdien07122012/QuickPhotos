import SwiftUI

enum AppTheme {
    static let screenBackground = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let cardBorder = Color(uiColor: .separator).opacity(0.45)
    static let canvasBackground = Color(uiColor: .secondarySystemBackground)
    static let dialFill = Color(uiColor: .secondarySystemFill)
    static let dialSelectedFill = Color(uiColor: .tertiarySystemFill)
    static let dialBorder = Color.primary.opacity(0.20)
    static let dialSelectedBorder = Color.primary.opacity(0.85)
    static let curvePlotBackground = Color(uiColor: .tertiarySystemFill)

    static func cardSurface(cornerRadius: CGFloat = 14) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(cardBackground)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.8)
            }
    }
}
