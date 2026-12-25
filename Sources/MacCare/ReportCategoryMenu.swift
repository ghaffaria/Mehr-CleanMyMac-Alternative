import SwiftUI

struct ReportCategorySidebar<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                content()
            }
            .padding(16)
        }
        .background(MacCareTheme.canvas)
    }
}

struct ReportCategoryGroup<Content: View>: View {
    let title: String
    let summary: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
            Text(summary)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            content()
        }
    }
}

struct ReportCategoryButton: View {
    let title: String
    let detail: String
    let symbol: String
    var tint: Color = MacCareTheme.icon
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ApolloHoverRow(
                selected: selected,
                selectedFill: MacCareTheme.categorySelected,
                hoverFill: MacCareTheme.accentSoft
            ) {
                HStack(spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: 16))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(tint)
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(MacCareTheme.textSecondary)
                    }
                    Spacer()
                }
                .padding(10)
            }
        }
        .buttonStyle(.plain)
    }
}
