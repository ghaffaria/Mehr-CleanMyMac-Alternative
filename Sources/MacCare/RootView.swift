import AppKit
import MacCareCore
import SwiftUI

struct RootView: View {
    @State private var module: AppModule = RootView.initialModule
    @State private var showSettings = CommandLine.arguments.contains("--settings")
    @State private var showAbout = CommandLine.arguments.contains("--about")
    @StateObject private var spaceLens = SpaceLensModel(home: RootView.initialHome)
    @StateObject private var hestia = HestiaModel(home: RootView.initialHome)
    @StateObject private var prometheus = PrometheusModel(home: RootView.initialHome)
    @StateObject private var demeter = DemeterModel(home: RootView.initialHome)
    @StateObject private var vayu = VayuModel(home: RootView.initialHome)
    @StateObject private var bahram = BahramModel(home: RootView.initialHome)
    @StateObject private var soroush = SoroushModel()
    @StateObject private var kaveh = KavehModel()
    @StateObject private var zurvan = ZurvanModel(home: RootView.initialHome)
    @StateObject private var settings = AppSettings.shared

    private static var initialHome: URL {
        if let index = CommandLine.arguments.firstIndex(of: "--home"),
           CommandLine.arguments.indices.contains(index + 1) {
            return URL(fileURLWithPath: CommandLine.arguments[index + 1])
        }
        return URL(fileURLWithPath: NSHomeDirectory())
    }

    private static var initialModule: AppModule {
        if CommandLine.arguments.contains("--hestia") {
            return .cleanup
        }
        if CommandLine.arguments.contains("--prometheus") {
            return .applications
        }
        if CommandLine.arguments.contains("--demeter") {
            return .myClutter
        }
        if CommandLine.arguments.contains("--vayu") || CommandLine.arguments.contains("--performance") {
            return .performance
        }
        if CommandLine.arguments.contains("--bahram") || CommandLine.arguments.contains("--protection") {
            return .protection
        }
        if CommandLine.arguments.contains("--zurvan") || CommandLine.arguments.contains("--activity") {
            return .myActivity
        }
        if CommandLine.arguments.contains("--soroush") || CommandLine.arguments.contains("--smartcare") {
            return .smartCare
        }
        if CommandLine.arguments.contains("--kaveh") || CommandLine.arguments.contains("--tools") {
            return .myTools
        }
        if CommandLine.arguments.contains("--khorshid") || CommandLine.arguments.contains("--spacelens") {
            return .spaceLens
        }
        return .smartCare
    }

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(
                selection: $module,
                collapsed: false,
                settingsSelected: showSettings,
                aboutSelected: showAbout,
                onSelect: {
                    showSettings = false
                    showAbout = false
                },
                onSettings: {
                    showAbout = false
                    showSettings = true
                },
                onAbout: {
                    showSettings = false
                    showAbout = true
                }
            )
            ZStack {
                MacCareTheme.canvas
                if showAbout {
                    AboutView()
                } else if showSettings {
                    SettingsView(settings: settings)
                } else {
                    content
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .apolloShowAbout)) { _ in
            showSettings = false
            showAbout = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .mehrOpenModule)) { notification in
            guard let raw = notification.object as? String, let next = AppModule(rawValue: raw) else { return }
            showSettings = false
            showAbout = false
            module = next
        }
        .onAppear {
            ActivityStore.shared.home = RootView.initialHome
            ReceiptStore.shared.home = RootView.initialHome
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MacCareTheme.canvas)
        .preferredColorScheme(.light)
        .foregroundStyle(MacCareTheme.textPrimary)
    }

    @ViewBuilder
    private var content: some View {
        switch module {
        case .smartCare:
            SoroushView(
                model: soroush,
                hestia: hestia,
                bahram: bahram,
                vayu: vayu,
                demeter: demeter,
                prometheus: prometheus,
                settings: settings
            )
        case .spaceLens:
            SpaceLensView(model: spaceLens)
        case .cleanup:
            HestiaView(model: hestia)
        case .applications:
            PrometheusView(model: prometheus)
        case .myClutter:
            DemeterView(model: demeter)
        case .performance:
            VayuView(model: vayu)
        case .protection:
            BahramView(model: bahram, settings: settings)
        case .myActivity:
            ZurvanView(model: zurvan)
        case .myTools:
            KavehView(model: kaveh, settings: settings)
        default:
            PlaceholderModuleView(module: module)
        }
    }
}

struct SidebarView: View {
    @Binding var selection: AppModule
    var collapsed: Bool = false
    var settingsSelected: Bool = false
    var aboutSelected: Bool = false
    var onSelect: () -> Void = {}
    var onSettings: () -> Void = {}
    var onAbout: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: MythArt.appLogo)
                    .resizable()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                if !collapsed {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Mehr")
                            .font(.system(size: 15, weight: .semibold))
                        Text("MacBook Care v. \(AppInfo.version)")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    Spacer()
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, collapsed ? 8 : 12)
            .padding(.bottom, 12)
            .padding(.top, 8)

            ForEach(AppModule.allCases.filter { $0.showsInSidebar && $0.isPrimaryGroup }) { module in
                sidebarButton(module)
            }

            Spacer()

            ForEach(AppModule.allCases.filter { $0.showsInSidebar && !$0.isPrimaryGroup }) { module in
                sidebarButton(module)
            }

            SidebarItemButton(
                title: "About",
                subtitle: AppInfo.versionLabel,
                symbol: "info.circle.fill",
                selected: aboutSelected,
                collapsed: collapsed,
                action: onAbout
            )

            SidebarItemButton(
                title: "Settings",
                subtitle: "Preferences",
                symbol: "gearshape.fill",
                selected: settingsSelected,
                collapsed: collapsed,
                action: onSettings
            )
        }
        .padding(.horizontal, collapsed ? 8 : 10)
        .padding(.bottom, 16)
        .frame(width: collapsed ? 72 : MacCareTheme.sidebarWidth)
        .background(MacCareTheme.sidebar)
    }

    private func sidebarButton(_ module: AppModule) -> some View {
        SidebarItemButton(
            title: module.title,
            subtitle: module.functionTitle,
            symbol: module.symbol,
            tint: module.sidebarTint,
            selected: selection == module && !settingsSelected && !aboutSelected,
            collapsed: collapsed
        ) {
            selection = module
            onSelect()
        }
        .help("\(module.title) · \(module.functionTitle)")
    }
}

private struct SidebarItemButton: View {
    let title: String
    let subtitle: String
    let symbol: String
    var tint: Color? = nil

    let selected: Bool
    let collapsed: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(tint ?? .white.opacity(selected || hovering ? 1 : 0.78))
                    .frame(width: 18)
                if !collapsed {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 13, weight: selected || hovering ? .semibold : .regular))
                        Text(subtitle)
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                }
            }
            .foregroundStyle(.white.opacity(selected || hovering ? 1 : 0.78))
            .padding(.horizontal, collapsed ? 10 : 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(fill)
            )
        }
        .buttonStyle(.plain)
        .apolloPointer()
        .onHover { hovering = $0 }
    }

    private var fill: Color {
        if selected { return MacCareTheme.sidebarSelected }
        if hovering { return MacCareTheme.sidebarHover }
        return Color.white.opacity(0.04)
    }
}

struct PlaceholderModuleView: View {
    let module: AppModule

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: module.symbol)
                .font(.system(size: 42))
                .foregroundStyle(MacCareTheme.accent)
            Text(module.title)
                .font(.system(size: 34, weight: .semibold))
            Text(module.functionTitle)
                .foregroundStyle(MacCareTheme.textSecondary)
            Text("This module will be added in a later version. Soroush, Khorshid, Anahita, Bahram, Jamshid, Zamyad, Vayu, and Zurvan are ready now.")
                .foregroundStyle(MacCareTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
