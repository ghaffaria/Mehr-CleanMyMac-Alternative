import MacCareCore
import SwiftUI

struct ZurvanView: View {
    @ObservedObject var model: ZurvanModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                summaryStrip
                HStack(alignment: .top, spacing: 14) {
                    healthCard
                    storageCard
                    timeCard
                }
                recommendationsSection
                receiptSection
                historySection
            }
            .padding(24)
        }
        .onAppear { model.refresh() }
        .alert("Put this item back?", isPresented: Binding(
            get: { model.pendingPutBack != nil },
            set: { if !$0 { model.pendingPutBack = nil } }
        )) {
            Button("Cancel", role: .cancel) { model.pendingPutBack = nil }
            Button("Put Back") { model.confirmPutBack() }
        } message: {
            Text(model.pendingPutBack.map { "Mehr will move \($0.name) from Trash back to \($0.originalPath). Nothing is overwritten." } ?? "")
        }
        .alert(model.infoTitle ?? "About this number", isPresented: Binding(
            get: { model.infoTitle != nil },
            set: { if !$0 { model.infoTitle = nil } }
        )) {
            Button("OK", role: .cancel) { model.infoTitle = nil }
        } message: {
            Text(model.infoText ?? "")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.78, green: 0.32, blue: 0.58),
                                Color(red: 0.42, green: 0.38, blue: 0.78)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 4) {
                Text("Zurvan")
                    .font(.system(size: 32, weight: .semibold))
                Text("My Activity · Real scans, cleanups, and maintenance on this Mac.")
                    .font(.system(size: 13))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            Spacer()
            ApolloButton(title: "Export CSV", systemImage: "square.and.arrow.up", kind: .secondary) {
                model.exportCSV()
            }
        }
    }

    private var summaryStrip: some View {
        HStack(spacing: 10) {
            summaryChip("Scans", "\(model.scanCount)", "magnifyingglass", Color(red: 0.28, green: 0.55, blue: 0.62))
            summaryChip("Cleanups", "\(model.cleanupCount)", "trash", Color(red: 0.78, green: 0.32, blue: 0.58))
            summaryChip("Maintenance", "\(model.maintenanceCount)", "wrench.and.screwdriver", Color(red: 0.82, green: 0.58, blue: 0.22))
            summaryChip(
                "Last activity",
                model.lastActivity.map { ZurvanFormat.relative($0) } ?? "None yet",
                "clock",
                Color(red: 0.36, green: 0.52, blue: 0.82)
            )
        }
    }

    private func summaryChip(_ title: String, _ value: String, _ symbol: String, _ tint: Color) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(tint.opacity(0.14))
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(value)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MacCareTheme.textPrimary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private var healthCard: some View {
        metricCard(tint: healthTint) {
            cardHeader("Mac Health", "heart.fill", healthTint) {
                infoButton(
                    title: "Mac Health",
                    text: "Mehr estimates health from free disk space on the startup volume. Excellent means more than 25% is free. Critical means less than 4% is free."
                )
            }

            HStack(alignment: .center, spacing: 14) {
                healthRing
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.health.title)
                        .font(.system(size: 26, weight: .semibold))
                    if let volume = model.volume {
                        Text(volume.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(MacCareTheme.textSecondary)
                        Text("\(ByteFormat.string(from: volume.availableBytes)) free")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(healthTint)
                    }
                }
                Spacer(minLength: 0)
            }

            if let volume = model.volume {
                ProgressView(value: Double(volume.usedBytes), total: Double(max(volume.totalBytes, 1)))
                    .tint(healthTint)
                Text("\(ByteFormat.string(from: volume.usedBytes)) of \(ByteFormat.string(from: volume.totalBytes)) used")
                    .font(.system(size: 12))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
        }
    }

    private var healthRing: some View {
        let used = 1 - model.freeRatio
        return ZStack {
            Circle()
                .stroke(healthTint.opacity(0.14), lineWidth: 8)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(used, 0), 1)))
                .stroke(healthTint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((model.freeRatio * 100).rounded()))%")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MacCareTheme.textPrimary)
        }
        .frame(width: 72, height: 72)
        .help("Free space on the startup volume")
    }

    private var storageCard: some View {
        metricCard(tint: Color(red: 0.28, green: 0.55, blue: 0.62)) {
            cardHeader("Local Storage Cleaned", "internaldrive.fill", Color(red: 0.28, green: 0.55, blue: 0.62)) {
                infoButton(
                    title: "Local Storage Cleaned",
                    text: "This total counts only items Mehr moved to Trash after you confirmed. Scans are not included."
                )
            }
            Text(ByteFormat.string(from: model.cleanedBytes))
                .font(.system(size: 28, weight: .semibold))
            stackedBar(storageSlices)
            storageRow("System Junk", .systemJunk, Color(red: 0.28, green: 0.62, blue: 0.64))
            storageRow("Personal Files", .personalFiles, Color(red: 0.36, green: 0.52, blue: 0.82))
            storageRow("Applications", .applications, Color(red: 0.58, green: 0.46, blue: 0.78))
            storageRow("Duplicates", .duplicates, Color(red: 0.82, green: 0.58, blue: 0.22))
        }
    }

    private var timeCard: some View {
        metricCard(tint: Color(red: 0.82, green: 0.52, blue: 0.30)) {
            cardHeader("Total Time Saved", "clock.fill", Color(red: 0.82, green: 0.52, blue: 0.30)) {
                infoButton(
                    title: "Total Time Saved",
                    text: "This is an estimate of manual work avoided. A scan counts as 5 minutes, each removed item as 20 seconds, and each maintenance task as 2 minutes."
                )
            }
            Text(ZurvanFormat.duration(model.savedSeconds))
                .font(.system(size: 28, weight: .semibold))
            stackedBar(timeSlices)
            timeRow(.systemJunk, Color(red: 0.28, green: 0.62, blue: 0.64))
            timeRow(.duplicates, Color(red: 0.82, green: 0.58, blue: 0.22))
            timeRow(.loginItems, Color(red: 0.36, green: 0.52, blue: 0.82))
            timeRow(.maintenance, Color(red: 0.46, green: 0.64, blue: 0.36))
            timeRow(.spaceLens, Color(red: 0.82, green: 0.42, blue: 0.40))
        }
    }

    private var storageSlices: [(Color, Double)] {
        let total = max(Double(model.cleanedBytes), 1)
        return [
            (Color(red: 0.28, green: 0.62, blue: 0.64), Double(model.bytes(for: .systemJunk)) / total),
            (Color(red: 0.36, green: 0.52, blue: 0.82), Double(model.bytes(for: .personalFiles)) / total),
            (Color(red: 0.58, green: 0.46, blue: 0.78), Double(model.bytes(for: .applications)) / total),
            (Color(red: 0.82, green: 0.58, blue: 0.22), Double(model.bytes(for: .duplicates)) / total)
        ]
    }

    private var timeSlices: [(Color, Double)] {
        let total = max(Double(model.savedSeconds), 1)
        return [
            (Color(red: 0.28, green: 0.62, blue: 0.64), Double(model.seconds(for: .systemJunk)) / total),
            (Color(red: 0.82, green: 0.58, blue: 0.22), Double(model.seconds(for: .duplicates)) / total),
            (Color(red: 0.36, green: 0.52, blue: 0.82), Double(model.seconds(for: .loginItems)) / total),
            (Color(red: 0.46, green: 0.64, blue: 0.36), Double(model.seconds(for: .maintenance)) / total),
            (Color(red: 0.82, green: 0.42, blue: 0.40), Double(model.seconds(for: .spaceLens)) / total)
        ]
    }

    private func stackedBar(_ slices: [(Color, Double)]) -> some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(slices.enumerated()), id: \.offset) { _, slice in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(slice.0.opacity(slice.1 > 0 ? 1 : 0.18))
                        .frame(width: max(6, geo.size.width * CGFloat(max(slice.1, 0.04))))
                }
            }
        }
        .frame(height: 8)
        .clipShape(Capsule())
        .background(Capsule().fill(MacCareTheme.canvasAlt))
    }

    private var recommendationsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(model.recommendations.count) Recommendations")
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                ApolloButton(title: model.showAllRecommendations ? "Hide All" : "View All", kind: .secondary) {
                    model.showAllRecommendations.toggle()
                }
            }
            let shown = model.showAllRecommendations ? model.recommendations : Array(model.recommendations.prefix(2))
            ForEach(shown) { item in
                HStack(alignment: .center, spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(moduleTint(item.module).opacity(0.14))
                        Image(systemName: item.module.symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(moduleTint(item.module))
                    }
                    .frame(width: 42, height: 42)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 15, weight: .semibold))
                        Text(item.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(MacCareTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    ApolloButton(title: item.button, kind: .primary) {
                        NotificationCenter.default.post(name: .mehrOpenModule, object: item.module.rawValue)
                    }
                }
                .padding(16)
                .background(
                    LinearGradient(
                        colors: [MacCareTheme.surface, moduleTint(item.module).opacity(0.06)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(moduleTint(item.module).opacity(0.18))
                )
            }
        }
    }

    private var receiptSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cleanup Receipts")
                .font(.system(size: 18, weight: .semibold))
            Text("Each receipt separates items moved to Trash from items removed permanently. Put Back works only while the item is still in Trash and the original location is empty.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)

            if let receiptMessage = model.receiptMessage {
                Text(receiptMessage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MacCareTheme.textPrimary)
            }

            if model.receipts.isEmpty {
                Text("No cleanup receipt yet. Confirmed removals from the other modules will be listed here.")
                    .font(.system(size: 13))
                    .foregroundStyle(MacCareTheme.textSecondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MacCareTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(model.receipts) { receipt in
                                receiptButton(receipt)
                            }
                        }
                    }
                    .frame(width: 280, height: 248)
                    .clipped()

                    if let receipt = model.selectedReceipt {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(receipt.trashedCount) in Trash · \(receipt.permanentCount) permanent · \(receipt.restoredCount) put back")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MacCareTheme.textSecondary)
                            ScrollView {
                                VStack(spacing: 8) {
                                    ForEach(receipt.items) { item in
                                        receiptItemRow(item)
                                    }
                                }
                            }
                            .frame(height: 220)
                            .clipped()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func receiptButton(_ receipt: CleanupReceipt) -> some View {
        let selected = model.selectedReceipt?.id == receipt.id
        return Button {
            model.selectedReceiptID = receipt.id
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(receipt.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MacCareTheme.textPrimary)
                Text("\(receipt.module.title) · \(ZurvanFormat.relative(receipt.date))")
                    .font(.system(size: 11))
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text("\(receipt.items.count) item(s)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? MacCareTheme.accentSoft : MacCareTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? MacCareTheme.accent.opacity(0.35) : MacCareTheme.hairline)
            )
        }
        .buttonStyle(.plain)
        .apolloPointer()
    }

    private func receiptItemRow(_ item: ReceiptItem) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 13, weight: .semibold))
                Text(item.disposition.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(dispositionTint(item.disposition))
                Text(item.originalPath)
                    .font(.system(size: 11))
                    .foregroundStyle(MacCareTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            if item.canPutBack {
                ApolloButton(title: "Put Back", kind: .secondary) {
                    model.requestPutBack(item)
                }
            }
        }
        .padding(12)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
        .filePathMenu(item.originalPath)
    }

    private func dispositionTint(_ disposition: ReceiptDisposition) -> Color {
        switch disposition {
        case .movedToTrash: return Color(red: 0.28, green: 0.55, blue: 0.62)
        case .permanentlyRemoved: return Color(red: 0.78, green: 0.28, blue: 0.32)
        case .clearedInPlace: return Color(red: 0.82, green: 0.58, blue: 0.22)
        case .restored: return Color(red: 0.28, green: 0.62, blue: 0.42)
        case .missingFromTrash: return Color(red: 0.55, green: 0.55, blue: 0.58)
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Activity History")
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                Menu {
                    Button("All") { model.filter = nil }
                    ForEach(ActivityModule.allCases) { module in
                        Button(module.title) { model.filter = module }
                    }
                } label: {
                    ApolloButton(title: model.filter?.title ?? "All Modules", systemImage: "line.3.horizontal.decrease", kind: .secondary) {}
                        .allowsHitTesting(false)
                }
            }

            Text("History stays in Library/Application Support/Mehr on this Mac. Installing a new Mehr build does not erase it.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)

            if model.visibleEvents.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(MacCareTheme.accent)
                    Text("No activity yet. Scans and confirmed cleanups from the other modules will appear here.")
                        .foregroundStyle(MacCareTheme.textSecondary)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MacCareTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                VStack(spacing: 8) {
                    ForEach(model.visibleEvents.prefix(30)) { event in
                        historyRow(event)
                    }
                }
            }
        }
    }

    private func historyRow(_ event: ActivityEvent) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(moduleColor(event.module).opacity(0.14))
                Image(systemName: kindSymbol(event.kind))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(moduleColor(event.module))
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(event.title)
                        .font(.system(size: 14, weight: .semibold))
                    Text(kindTitle(event.kind))
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(kindTint(event.kind).opacity(0.14))
                        .foregroundStyle(kindTint(event.kind))
                        .clipShape(Capsule())
                }
                Text("\(event.module.title) · \(event.detail)")
                    .font(.system(size: 12))
                    .foregroundStyle(MacCareTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(ZurvanFormat.relative(event.date))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(event.bytes > 0 ? ByteFormat.string(from: event.bytes) : "\(event.itemCount) items")
                    .font(.system(size: 12, weight: .semibold))
            }
        }
        .padding(12)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private func storageRow(_ title: String, _ category: ActivityCategory, _ tint: Color) -> some View {
        let value = model.bytes(for: category)
        let total = max(model.cleanedBytes, 1)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(title)
                Spacer()
                Text(ByteFormat.string(from: value))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            .font(.system(size: 12))
            GeometryReader { geo in
                Capsule()
                    .fill(tint.opacity(0.18))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(tint)
                            .frame(width: geo.size.width * CGFloat(Double(value) / Double(total)))
                    }
            }
            .frame(height: 4)
        }
    }

    private func timeRow(_ category: ActivityCategory, _ tint: Color) -> some View {
        let value = model.seconds(for: category)
        let total = max(model.savedSeconds, 1)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(category.title)
                Spacer()
                Text(ZurvanFormat.duration(value))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            .font(.system(size: 12))
            GeometryReader { geo in
                Capsule()
                    .fill(tint.opacity(0.18))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(tint)
                            .frame(width: geo.size.width * CGFloat(Double(value) / Double(total)))
                    }
            }
            .frame(height: 4)
        }
    }

    private func cardHeader<Trailing: View>(
        _ title: String,
        _ symbol: String,
        _ tint: Color,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MacCareTheme.textSecondary)
            Spacer()
            trailing()
        }
    }

    private func infoButton(title: String, text: String) -> some View {
        InfoCircleButton {
            model.infoTitle = title
            model.infoText = text
        }
        .help(title)
    }

    private func metricCard<Content: View>(tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 280, alignment: .topLeading)
        .background(
            LinearGradient(
                colors: [MacCareTheme.surface, tint.opacity(0.08)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(tint.opacity(0.16))
        )
        .shadow(color: Color.black.opacity(0.04), radius: 10, y: 4)
    }

    private var healthTint: Color {
        switch model.health {
        case .excellent: return Color(red: 0.28, green: 0.62, blue: 0.42)
        case .good: return Color(red: 0.28, green: 0.55, blue: 0.62)
        case .fair: return Color(red: 0.82, green: 0.58, blue: 0.22)
        case .attention: return Color(red: 0.84, green: 0.46, blue: 0.24)
        case .critical: return Color(red: 0.78, green: 0.28, blue: 0.32)
        }
    }

    private func moduleTint(_ module: AppModule) -> Color {
        switch module {
        case .cleanup: return Color(red: 0.28, green: 0.62, blue: 0.64)
        case .spaceLens: return Color(red: 0.82, green: 0.58, blue: 0.22)
        case .myClutter: return Color(red: 0.46, green: 0.64, blue: 0.36)
        case .applications: return Color(red: 0.58, green: 0.46, blue: 0.78)
        case .performance: return Color(red: 0.36, green: 0.52, blue: 0.82)
        case .protection: return Color(red: 0.78, green: 0.32, blue: 0.40)
        default: return MacCareTheme.accent
        }
    }

    private func moduleColor(_ module: ActivityModule) -> Color {
        switch module {
        case .khorshid: return Color(red: 0.82, green: 0.58, blue: 0.22)
        case .anahita: return Color(red: 0.28, green: 0.62, blue: 0.64)
        case .jamshid: return Color(red: 0.58, green: 0.46, blue: 0.78)
        case .zamyad: return Color(red: 0.46, green: 0.64, blue: 0.36)
        case .vayu: return Color(red: 0.36, green: 0.52, blue: 0.82)
        case .bahram: return Color(red: 0.78, green: 0.32, blue: 0.40)
        }
    }

    private func kindTitle(_ kind: ActivityKind) -> String {
        switch kind {
        case .scan: return "Scan"
        case .cleanup: return "Cleanup"
        case .maintenance: return "Maintenance"
        }
    }

    private func kindSymbol(_ kind: ActivityKind) -> String {
        switch kind {
        case .scan: return "magnifyingglass"
        case .cleanup: return "trash"
        case .maintenance: return "wrench.and.screwdriver"
        }
    }

    private func kindTint(_ kind: ActivityKind) -> Color {
        switch kind {
        case .scan: return Color(red: 0.28, green: 0.55, blue: 0.62)
        case .cleanup: return Color(red: 0.78, green: 0.32, blue: 0.58)
        case .maintenance: return Color(red: 0.82, green: 0.58, blue: 0.22)
        }
    }
}

private struct InfoCircleButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(hovering ? .white : MacCareTheme.accent)
                .frame(width: 26, height: 26)
                .background(
                    Circle().fill(hovering ? MacCareTheme.accent : MacCareTheme.accentSoft)
                )
        }
        .buttonStyle(.plain)
        .apolloPointer()
        .onHover { hovering = $0 }
    }
}
