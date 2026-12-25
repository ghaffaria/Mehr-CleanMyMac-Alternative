import AppKit
import SwiftUI

struct AboutView: View {
    var body: some View {
        ScrollView {
            aboutContent
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MacCareTheme.canvas)
    }

    private var aboutContent: some View {
        VStack(spacing: 16) {
            Image(nsImage: MythArt.appLogo)
                .resizable()
                .frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: Color.black.opacity(0.08), radius: 12, y: 4)

            Text("Mehr")
                .font(.system(size: 32, weight: .semibold))
            Text("MacBook Care v. \(AppInfo.version)")
                .foregroundStyle(MacCareTheme.textSecondary)

            Text(AppInfo.versionLabel)
                .font(.system(size: 14, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(MacCareTheme.accentSoft)
                .clipShape(Capsule())

            VStack(spacing: 6) {
                Text("Developer")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(AppInfo.developerName)
                    .font(.system(size: 16, weight: .semibold))
                ApolloButton(title: "github.com/ghaffaria", systemImage: "link", kind: .secondary) {
                    if let url = URL(string: AppInfo.developerGitHub) {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            .padding(.top, 8)

            Text("A local Mac utility for reviewing storage and cleanup candidates before anything moves to Trash.")
                .font(.system(size: 13))
                .foregroundStyle(MacCareTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            Text("Each module name is taken from Iranian mythology. Mehr is the yazata of light and covenant. The modules keep those names, while the subtitle under each name says what the module does.")
                .font(.system(size: 13))
                .foregroundStyle(MacCareTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(AppModule.allCases.filter(\.showsInSidebar)) { module in
                    Text("\(module.title) · \(module.functionTitle)")
                        .font(.system(size: 12))
                        .foregroundStyle(MacCareTheme.textPrimary)
                }
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
    }
}
