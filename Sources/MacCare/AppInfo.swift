import Foundation

enum AppInfo {
    static let developerName = "Alireza Ghaffari"
    static let developerGitHub = "https://github.com/ghaffaria"

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.17.5"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "45"
    }

    static var versionLabel: String {
        "Version \(version) (\(build))"
    }
}
