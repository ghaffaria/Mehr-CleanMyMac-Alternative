import AppKit
import SwiftUI

enum ApolloButtonKind {
    case primary
    case secondary
    case sidebar
}

struct ApolloHoverCursor: ViewModifier {
    var enabled: Bool = true

    func body(content: Content) -> some View {
        content.onHover { inside in
            guard enabled else { return }
            if inside {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }
}

extension View {
    func apolloPointer(_ enabled: Bool = true) -> some View {
        modifier(ApolloHoverCursor(enabled: enabled))
    }
}

struct ApolloButton: View {
    let title: String
    var systemImage: String? = nil
    var kind: ApolloButtonKind = .secondary
    var enabled: Bool = true
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(foreground)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(stroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .apolloPointer(enabled)
        .onHover { hovering = enabled && $0 }
    }

    private var fill: Color {
        switch kind {
        case .primary:
            return hovering ? MacCareTheme.accentHover : MacCareTheme.accent
        case .secondary:
            return hovering ? MacCareTheme.accent : MacCareTheme.accentSoft
        case .sidebar:
            return hovering ? Color.white.opacity(0.12) : Color.clear
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary:
            return .white
        case .secondary:
            return hovering ? .white : MacCareTheme.accent
        case .sidebar:
            return .white
        }
    }

    private var stroke: Color {
        switch kind {
        case .primary:
            return .clear
        case .secondary:
            return MacCareTheme.accent.opacity(hovering ? 0 : 0.28)
        case .sidebar:
            return .clear
        }
    }
}

struct StartOverButton: View {
    let action: () -> Void

    var body: some View {
        ApolloButton(
            title: "Start Over",
            systemImage: "arrow.counterclockwise",
            kind: .secondary,
            action: action
        )
        .help("Start Over")
        .accessibilityLabel("Start Over")
    }
}

struct ApolloHoverRow<Content: View>: View {
    var selected: Bool = false
    var selectedFill: Color = MacCareTheme.rowHover
    var hoverFill: Color = MacCareTheme.canvasAlt
    @ViewBuilder var content: () -> Content
    @State private var hovering = false

    var body: some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? selectedFill : (hovering ? hoverFill : Color.clear))
            )
            .apolloPointer()
            .onHover { hovering = $0 }
    }
}

enum ApolloLandingMetrics {
    /// Shared Scan button inset. Every module landing screen uses this value
    /// so the circular Scan control sits at the same window coordinates.
    static let scanBottomPadding: CGFloat = 28
    static let contentBottomInset: CGFloat = 128
}

struct ApolloLandingScreen<Content: View>: View {
    let onScan: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(.bottom, ApolloLandingMetrics.contentBottomInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                ApolloScanButton(title: "Scan", action: onScan)
                    .padding(.bottom, ApolloLandingMetrics.scanBottomPadding)
            }
    }
}

struct ApolloScanButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 86, height: 86)
                .background(Circle().fill(hovering ? MacCareTheme.accentHover : MacCareTheme.accent))
                .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 2))
                .foregroundStyle(.white)
                .shadow(color: MacCareTheme.accent.opacity(hovering ? 0.42 : 0.22), radius: hovering ? 16 : 10)
                .scaleEffect(hovering ? 1.04 : 1)
        }
        .buttonStyle(.plain)
        .apolloPointer()
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
