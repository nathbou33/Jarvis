import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Free coach chat with Apple's on-device model (Apple Intelligence): no key, no cost, works offline.
/// iPhone 15 Pro or newer, iOS 26+, Apple Intelligence turned on. Otherwise Titan offers the free Claude app instead.
enum AppleCoach {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Why the free on-device AI can't be used, in plain French (nil when it can).
    static var unavailableReason: String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(.deviceNotEligible): return "Ton iPhone n'a pas Apple Intelligence (il faut un iPhone 15 Pro ou plus récent)."
            case .unavailable(.appleIntelligenceNotEnabled): return "Active Apple Intelligence dans Réglages › Apple Intelligence et Siri pour avoir le coach IA gratuit."
            case .unavailable(.modelNotReady): return "L'IA d'Apple se télécharge encore sur ton iPhone : réessaie dans quelques minutes (iPhone en charge et en Wi-Fi)."
            case .unavailable: return "L'IA d'Apple n'est pas disponible sur cet iPhone pour l'instant."
            }
        }
        #endif
        return "Il faut iOS 26 et un iPhone 15 Pro ou plus récent pour l'IA d'Apple gratuite."
    }

    enum Failure: LocalizedError {
        case unavailable
        var errorDescription: String? { AppleCoach.unavailableReason ?? "IA d'Apple indisponible." }
    }

    /// One answer. The on-device model reads about 4 000 tokens: the context and the conversation are cut to fit.
    static func reply(system: String, turns: [ClaudeClient.Turn]) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let instructions = String(system.prefix(5000))
            var prompt = ""
            for t in turns.suffix(5).dropLast() {
                prompt += (t.role == "user" ? "Moi : " : "Titan : ") + String(t.text.prefix(600)) + "\n"
            }
            prompt += "Moi : " + String((turns.last?.text ?? "").prefix(1000)) + "\nTitan :"
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt)
            return response.content
        }
        #endif
        throw Failure.unavailable
    }

    /// The free claude.ai (or Claude app) with the question and the user's data already written: a free Claude account is enough.
    static func claudeWebURL(system: String, question: String) -> URL? {
        // Keep the data part of the context, short enough for a link.
        let data = system.range(of: "\n#").map { String(system[$0.lowerBound...]) } ?? system
        let text = """
        Tu es mon coach de musculation. Réponds en français, en tutoyant, avec des chiffres précis et des réponses courtes. Voici mes données (app Titan) :
        \(data.prefix(2500))

        Ma question : \(question)
        """
        var c = URLComponents(string: "https://claude.ai/new")
        c?.queryItems = [URLQueryItem(name: "q", value: text)]
        return c?.url
    }
}
