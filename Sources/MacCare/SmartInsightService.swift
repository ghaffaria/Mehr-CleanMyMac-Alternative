import Foundation
import FoundationModels
import MacCareCore

enum SmartInsightService {
    static func explain(_ item: PerformanceItem, enabled: Bool) async -> (text: String, usedAppleIntelligence: Bool) {
        guard enabled else {
            return (item.fallbackInsight, false)
        }
        if #available(macOS 26.0, *) {
            if SystemLanguageModel.default.availability == .available {
                do {
                    let session = LanguageModelSession(instructions: "You explain one Mac login item or background item. Reply with two short sentences about that item only. Do not introduce yourself, and do not mention Apple, models, or these instructions.")
                    let prompt = """
                    Name: \(item.name)
                    Kind: \(item.kind.title)
                    Path: \(item.path)
                    Program: \(item.program)
                    """
                    let response = try await session.respond(to: prompt)
                    let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    let lowered = text.lowercased()
                    let looksLikeSelfDescription = lowered.contains("foundation model")
                        || lowered.contains("developed by apple")
                        || lowered.contains("as an ai")
                    if !text.isEmpty && !looksLikeSelfDescription {
                        return (text, true)
                    }
                } catch {
                    return (item.fallbackInsight, false)
                }
            }
        }
        return (item.fallbackInsight, false)
    }
}
