import AppKit
import SwiftUI

enum MacCareTheme {
    static let sidebarWidth: CGFloat = 240

    static let canvas = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let canvasAlt = Color(red: 0.93, green: 0.94, blue: 0.95)
    static let surface = Color.white
    static let sidebar = Color(red: 0.16, green: 0.20, blue: 0.24)
    static let sidebarSelected = Color.white.opacity(0.12)
    static let accent = Color(red: 0.78, green: 0.32, blue: 0.58)
    static let accentHover = Color(red: 0.66, green: 0.22, blue: 0.48)
    static let accentSoft = Color(red: 0.93, green: 0.82, blue: 0.89)
    static let sidebarHover = Color.white.opacity(0.10)
    static let icon = Color(red: 0.28, green: 0.55, blue: 0.62)
    static let card = Color.white
    static let textPrimary = Color(red: 0.13, green: 0.15, blue: 0.18)
    static let textSecondary = Color(red: 0.42, green: 0.45, blue: 0.50)
    static let panel = Color.white
    static let hairline = Color.black.opacity(0.08)
    static let rowHover = Color(red: 0.95, green: 0.93, blue: 0.96)
    static let categorySelected = Color(red: 0.90, green: 0.86, blue: 0.93)

    static let spaceLensTop = canvas
    static let spaceLensBottom = canvasAlt

    static let bubblePalette: [Color] = [
        Color(red: 0.28, green: 0.62, blue: 0.64),
        Color(red: 0.82, green: 0.58, blue: 0.22),
        Color(red: 0.36, green: 0.52, blue: 0.82),
        Color(red: 0.82, green: 0.42, blue: 0.40),
        Color(red: 0.46, green: 0.64, blue: 0.36),
        Color(red: 0.58, green: 0.46, blue: 0.78),
        Color(red: 0.30, green: 0.62, blue: 0.78),
        Color(red: 0.84, green: 0.52, blue: 0.30)
    ]

    static let sunburstPalette: [Color] = bubblePalette
}

struct FileIconView: View {
    let path: String
    var size: CGFloat = 28

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

enum AppModule: String, CaseIterable, Identifiable {
    case smartCare
    case cleanup
    case protection
    case performance
    case applications
    case myClutter
    case spaceLens
    case cloudCleanup
    case myTools
    case myActivity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartCare: return "Soroush"
        case .cleanup: return "Anahita"
        case .protection: return "Bahram"
        case .performance: return "Vayu"
        case .applications: return "Jamshid"
        case .myClutter: return "Zamyad"
        case .spaceLens: return "Khorshid"
        case .cloudCleanup: return "Tir"
        case .myTools: return "Kaveh"
        case .myActivity: return "Zurvan"
        }
    }

    var functionTitle: String {
        switch self {
        case .smartCare: return "Smart Care"
        case .cleanup: return "Cleanup"
        case .protection: return "Protection"
        case .performance: return "Performance"
        case .applications: return "Applications"
        case .myClutter: return "My Clutter"
        case .spaceLens: return "Space Lens"
        case .cloudCleanup: return "Cloud Cleanup"
        case .myTools: return "My Tools"
        case .myActivity: return "My Activity"
        }
    }

    var symbol: String {
        switch self {
        case .smartCare: return "desktopcomputer"
        case .cleanup: return "flame.fill"
        case .protection: return "hand.raised.fill"
        case .performance: return "bolt.fill"
        case .applications: return "wrench.and.screwdriver.fill"
        case .myClutter: return "leaf.fill"
        case .spaceLens: return "circle.circle.fill"
        case .cloudCleanup: return "cloud.fill"
        case .myTools: return "wrench.and.screwdriver.fill"
        case .myActivity: return "chart.bar.fill"
        }
    }

    var heroResource: String {
        switch self {
        case .smartCare: return "hero-soroush"
        case .cleanup: return "hero-anahita"
        case .protection: return "hero-bahram"
        case .performance: return "hero-vayu"
        case .applications: return "hero-jamshid"
        case .myClutter: return "hero-zamyad"
        case .spaceLens: return "hero-khorshid"
        case .cloudCleanup: return "hero-tir"
        case .myTools: return "hero-kaveh"
        case .myActivity: return "hero-zurvan"
        }
    }

    var isPrimaryGroup: Bool {
        switch self {
        case .myTools, .myActivity:
            return false
        default:
            return true
        }
    }

    var sidebarTint: Color {
        switch self {
        case .smartCare: return Color(red: 0.38, green: 0.72, blue: 0.78)
        case .cleanup: return Color(red: 0.42, green: 0.72, blue: 0.58)
        case .protection: return Color(red: 0.90, green: 0.46, blue: 0.50)
        case .performance: return Color(red: 0.96, green: 0.70, blue: 0.28)
        case .applications: return Color(red: 0.62, green: 0.76, blue: 0.92)
        case .myClutter: return Color(red: 0.62, green: 0.78, blue: 0.52)
        case .spaceLens: return Color(red: 0.98, green: 0.78, blue: 0.32)
        case .cloudCleanup: return Color(red: 0.46, green: 0.68, blue: 0.92)
        case .myTools: return Color(red: 0.62, green: 0.74, blue: 0.86)
        case .myActivity: return Color(red: 0.86, green: 0.48, blue: 0.72)
        }
    }

    var showsInSidebar: Bool {
        switch self {
        case .cloudCleanup:
            return false
        default:
            return true
        }
    }
}
