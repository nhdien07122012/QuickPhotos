import SwiftUI

struct FloatingGlassMenuBar: View {
    @Binding var selectedTab: EditorTab
    let onSelect: (EditorTab) -> Void

    var body: some View {
        LiquidGlassGroup(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(EditorTab.allCases) { tab in
                        let isSelected = selectedTab == tab
                        Button {
                            onSelect(tab)
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: tab.symbolName)
                                    .font(.system(size: 16, weight: isSelected ? .semibold : .medium))
                                Text(tab.title)
                                    .font(.caption2.weight(isSelected ? .semibold : .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? Color.white : Color.secondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(Color.accentColor.opacity(0.32))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
            }
        }
        .liquidGlassCapsule(interactive: true)
        .padding(.horizontal, 12)
    }
}
