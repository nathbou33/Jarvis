import AVFoundation
import Foundation

/// User preferences stored outside the database (read by the engine and the views through @AppStorage).
enum Prefs {
    static let voiceKey = "jarvis.voiceCoach"
    static let warmupsKey = "jarvis.warmups"
    static let minutesKey = "jarvis.sessionMinutes"
    static let absKey = "jarvis.absFinisher"
    /// Body parts picked last time for a tailor-made session ("chest,biceps").
    static let partsKey = "jarvis.bodyParts"
    /// Number of exercises wanted in a session, 0 = automatic (from the time available).
    static let countKey = "jarvis.exerciseCount"
    /// 7-7-7-7 method: "off", "lastIsolation" (last set of isolation exercises) or "lastAll" (last set of every exercise).
    static let sevensKey = "jarvis.sevens"
    static let planModeKey = "jarvis.planMode"
    static let leaveAtKey = "jarvis.leaveAt"
    static let changeMinutesKey = "jarvis.changeMinutes"
    static let cardioModeKey = "jarvis.cardioMode"
    static let cardioMinutesKey = "jarvis.cardioMinutes"
    static let cardioPlacementKey = "jarvis.cardioPlacement"
    static let cardioMachineKey = "jarvis.cardioMachine"
    static let cardioProtocolKey = "jarvis.cardioProtocol"

    static var voice: Bool { UserDefaults.standard.object(forKey: voiceKey) as? Bool ?? true }
    static var warmups: Bool { UserDefaults.standard.object(forKey: warmupsKey) as? Bool ?? true }
    static var minutes: Int { UserDefaults.standard.object(forKey: minutesKey) as? Int ?? 60 }
    static var abs: Bool { UserDefaults.standard.object(forKey: absKey) as? Bool ?? true }
}

/// Jarvis speaks in the earbuds: next set, rest countdown, partner's turn. Music is lowered while it talks.
final class VoiceCoach: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = VoiceCoach()
    private let synth = AVSpeechSynthesizer()
    private var timers: [Task<Void, Never>] = []

    override init() {
        super.init()
        synth.delegate = self
    }

    private lazy var voice: AVSpeechSynthesisVoice? = {
        let fr = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("fr") }
        return fr.first { $0.quality == .premium } ?? fr.first { $0.quality == .enhanced } ?? AVSpeechSynthesisVoice(language: "fr-FR")
    }()

    func say(_ text: String) {
        guard Prefs.voice, !text.isEmpty else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
        try? session.setActive(true)
        let u = AVSpeechUtterance(string: text)
        u.voice = voice
        u.rate = 0.52
        u.pitchMultiplier = 0.95
        synth.speak(u)
    }

    /// Announces the end of the rest (10 s warning, then "go").
    func scheduleRest(end: Date, next: String) {
        cancelTimers()
        guard Prefs.voice else { return }
        let left = end.timeIntervalSinceNow
        if left > 15 {
            timers.append(Task { [weak self] in
                try? await Task.sleep(for: .seconds(left - 10))
                guard !Task.isCancelled else { return }
                await MainActor.run { self?.say("Dix secondes.") }
            })
        }
        timers.append(Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, left)))
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.say(next) }
        })
    }

    private var cardioTimers: [Task<Void, Never>] = []

    /// Spoken cues at given times (cardio phases).
    func schedule(_ cues: [(at: Date, text: String)]) {
        cancelCardio()
        guard Prefs.voice else { return }
        for c in cues where c.at > Date() {
            let delay = c.at.timeIntervalSinceNow
            cardioTimers.append(Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                await MainActor.run { self?.say(c.text) }
            })
        }
    }

    func cancelCardio() {
        cardioTimers.forEach { $0.cancel() }
        cardioTimers = []
    }

    func cancelTimers() {
        timers.forEach { $0.cancel() }
        timers = []
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard !synthesizer.isSpeaking else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Phrases

    /// "80 kilos" / "62 kilos 5" / "poids du corps"
    static func spoken(_ kg: Double) -> String {
        if kg <= 0 { return "au poids du corps" }
        if kg == kg.rounded() { return "\(Int(kg)) kilos" }
        let whole = Int(kg)
        let decimals = Int(((kg - Double(whole)) * 100).rounded())
        return decimals % 10 == 0 ? "\(whole) kilos \(decimals / 10)" : "\(whole) kilos \(decimals)"
    }

    static func rest(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        if m == 0 { return "\(s) secondes" }
        if s == 0 { return m == 1 ? "1 minute" : "\(m) minutes" }
        return "\(m) minute\(m > 1 ? "s" : "") \(s)"
    }
}
