import Foundation
import FoundationModels

@main struct Probe {
    static func main() async throws {
        guard SystemLanguageModel.default.availability == .available else {
            throw Research.Problem("Apple Intelligence unavailable")
        }
        let prompt = try String(contentsOfFile:CommandLine.arguments[1], encoding:.utf8)
        let answer = try await LanguageModelSession().respond(to:prompt,options:GenerationOptions(sampling:.greedy,maximumResponseTokens:120))
        print(answer.content)
    }
}
