import MacCareCore
import SwiftUI

struct SoroushView: View {
    @ObservedObject var model: SoroushModel
    @ObservedObject var hestia: HestiaModel
    @ObservedObject var bahram: BahramModel
    @ObservedObject var vayu: VayuModel
    @ObservedObject var demeter: DemeterModel
    @ObservedObject var prometheus: PrometheusModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                gaugeRow
                detailRow
                moduleSection
            }
            .padding(24)
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.28, green: 0.55, blue: 0.62),
                                Color(red: 0.22, green: 0.38, blue: 0.58)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 4) {
                Text("Soroush")
                    .font(.system(size: 32, weight: .semibold))
                Text("Smart Care · Live status of this Mac and the latest module results.")
                    .font(.system(size: 13))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            Spacer()
            HStack(spacing: 8) {
                Circle()
                    .fill(model.isLive ? Color(red: 0.28, green: 0.62, blue: 0.42) : MacCareTheme.textSecondary)
                    .frame(width: 8, height: 8)
                Text(model.isLive ? "Live" : "Paused")
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(MacCareTheme.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(MacCareTheme.hairline))
        }
    }

    private var gaugeRow: some View {
        HStack(alignment: .top, spacing: 12) {
            gaugeCard(
                title: "CPU",
                value: SoroushFormat.percent(model.snapshot.cpuUsage),
                detail: "Load \(String(format: "%.2f", model.snapshot.loadAverage))",
                ratio: model.snapshot.cpuUsage,
                tint: Color(red: 0.36, green: 0.52, blue: 0.82),
                history: model.snapshot.cpuHistory
            )
            memoryGauge
            gaugeCard(
                title: "Disk",
                value: SoroushFormat.percent(model.snapshot.diskRatio),
                detail: "\(ByteFormat.string(from: model.snapshot.diskFree)) free",
                ratio: model.snapshot.diskRatio,
                tint: Color(red: 0.82, green: 0.58, blue: 0.22),
                history: []
            )
            networkGauge
        }
    }

    private var detailRow: some View {
        HStack(alignment: .top, spacing: 12) {
            infoCard(
                "Thermal",
                model.snapshot.cpuTemperature.map { "\(Int($0.rounded()))°C" } ?? model.snapshot.thermalState,
                model.snapshot.cpuTemperature == nil ? "CPU temperature was not exposed. Thermal state: \(model.snapshot.thermalState)." : "CPU temperature · \(model.snapshot.thermalState)",
                "thermometer.medium"
            )
            infoCard(
                "Fans",
                model.snapshot.fans.isEmpty ? "Unavailable" : model.snapshot.fans.map { "\($0.rpm) rpm" }.joined(separator: "\n"),
                model.snapshot.fans.isEmpty ? "This Mac did not expose fan speed." : "\(model.snapshot.fans.count) fan(s)",
                "fan"
            )
            infoCard(
                "Power",
                model.snapshot.batteryPercent.map { "\($0)%" } ?? model.snapshot.powerSource,
                model.snapshot.batteryCharging ? "Charging · \(model.snapshot.powerSource)" : model.snapshot.powerSource,
                "bolt.fill"
            )
            infoCard("Uptime", SoroushFormat.uptime(model.snapshot.uptime), "\(model.snapshot.processCount) processes", "clock")
            infoCard(
                "Swap",
                ByteFormat.string(from: model.snapshot.swapUsed),
                "Memory pressure \(model.snapshot.memoryPressure)",
                "memorychip"
            )
        }
    }

    private var moduleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Module Status")
                .font(.system(size: 18, weight: .semibold))
            Text("These cards use the latest scan from this session. Soroush does not start a chained scan and does not delete anything.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                if settings.scanCleanupInSmartCare {
                    moduleCard(
                        title: "Anahita",
                        subtitle: hestia.result.items.isEmpty ? "Cleanup has not been scanned in this session." : "\(ByteFormat.string(from: hestia.result.totalSize)) of junk ready to review.",
                        symbol: "flame.fill",
                        module: .cleanup
                    )
                }
                moduleCard(
                    title: "Bahram",
                    subtitle: bahram.result.items.isEmpty ? "Protection has not been scanned in this session." : "\(bahram.result.warningCount) protection warning(s).",
                    symbol: "hand.raised.fill",
                    module: .protection
                )
                moduleCard(
                    title: "Vayu",
                    subtitle: vayu.result.items.isEmpty ? "Performance has not been scanned in this session." : "\(vayu.result.items.count) login and background items.",
                    symbol: "bolt.fill",
                    module: .performance
                )
                moduleCard(
                    title: "Zamyad",
                    subtitle: demeter.result.items.isEmpty ? "Clutter has not been scanned in this session." : "\(demeter.result.items.count) large, old, or duplicate files.",
                    symbol: "leaf.fill",
                    module: .myClutter
                )
                moduleCard(
                    title: "Jamshid",
                    subtitle: prometheus.result.apps.isEmpty ? "Applications have not been scanned in this session." : "\(prometheus.result.apps.count) apps, \(prometheus.result.unusedApps.count) unused.",
                    symbol: "wrench.and.screwdriver.fill",
                    module: .applications
                )
                moduleCard(
                    title: "Khorshid",
                    subtitle: "\(ByteFormat.string(from: model.snapshot.diskFree)) free on \(model.snapshot.diskName).",
                    symbol: "circle.circle.fill",
                    module: .spaceLens
                )
            }
        }
    }

    private var memoryGauge: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Memory")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MacCareTheme.textSecondary)
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(Color(red: 0.58, green: 0.46, blue: 0.78).opacity(0.14), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: CGFloat(min(max(model.snapshot.memoryRatio, 0), 1)))
                        .stroke(Color(red: 0.58, green: 0.46, blue: 0.78), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(SoroushFormat.percent(model.snapshot.memoryRatio))
                        .font(.system(size: 12, weight: .bold))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .padding(6)
                }
                .frame(width: 78, height: 78)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ByteFormat.string(from: model.snapshot.memoryUsed))
                        .font(.system(size: 12))
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .lineLimit(1)
                    Text("of \(ByteFormat.string(from: model.snapshot.memoryTotal))")
                        .font(.system(size: 12))
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private var networkGauge: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Network")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MacCareTheme.textSecondary)
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(Color(red: 0.28, green: 0.62, blue: 0.64).opacity(0.14), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: CGFloat(min((model.snapshot.networkInBps + model.snapshot.networkOutBps) / 12_000_000, 1)))
                        .stroke(Color(red: 0.28, green: 0.62, blue: 0.64), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(SoroushFormat.rate(model.snapshot.networkInBps + model.snapshot.networkOutBps))
                        .font(.system(size: 12, weight: .bold))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .padding(6)
                }
                .frame(width: 78, height: 78)
                VStack(alignment: .leading, spacing: 4) {
                    Text("↓ \(SoroushFormat.rate(model.snapshot.networkInBps))")
                        .font(.system(size: 12))
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .lineLimit(1)
                    Text("↑ \(SoroushFormat.rate(model.snapshot.networkOutBps))")
                        .font(.system(size: 12))
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .lineLimit(1)
                    sparkline(model.snapshot.networkHistory.map { min($0 / 12_000_000, 1) }, tint: Color(red: 0.28, green: 0.62, blue: 0.64))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private func gaugeCard(
        title: String,
        value: String,
        detail: String,
        ratio: Double,
        tint: Color,
        history: [Double]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MacCareTheme.textSecondary)
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(tint.opacity(0.14), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: CGFloat(min(max(ratio, 0), 1)))
                        .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(value)
                        .font(.system(size: 12, weight: .bold))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .padding(6)
                }
                .frame(width: 78, height: 78)
                VStack(alignment: .leading, spacing: 6) {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !history.isEmpty {
                        sparkline(history, tint: tint)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private func sparkline(_ values: [Double], tint: Color) -> some View {
        GeometryReader { geo in
            let maxValue = max(values.max() ?? 1, 0.01)
            Path { path in
                for (index, value) in values.enumerated() {
                    let x = geo.size.width * CGFloat(index) / CGFloat(max(values.count - 1, 1))
                    let y = geo.size.height * (1 - CGFloat(value / maxValue))
                    if index == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
            }
            .stroke(tint, lineWidth: 1.5)
        }
        .frame(height: 22)
    }

    private func infoCard(_ title: String, _ value: String, _ detail: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .foregroundStyle(MacCareTheme.accent)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(2)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(MacCareTheme.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private func moduleCard(title: String, subtitle: String, symbol: String, module: AppModule) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(MacCareTheme.accentSoft)
                Image(systemName: symbol)
                    .foregroundStyle(MacCareTheme.accent)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            Spacer()
            ApolloButton(title: "Open", kind: .primary) {
                NotificationCenter.default.post(name: .mehrOpenModule, object: module.rawValue)
            }
        }
        .padding(14)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }
}
