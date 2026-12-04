import Foundation
import Security

/// Stores the Anthropic API key in the iOS Keychain (never in plain files).
enum Keychain {
    private static let service = "jarvis.anthropic"
    private static let account = "apiKey"

    static var apiKey: String? {
        get {
            let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
            var out: AnyObject?
            guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
            let s = String(data: d, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (s?.isEmpty ?? true) ? nil : s
        }
        set {
            let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
            SecItemDelete(base as CFDictionary)
            guard let v = newValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return }
            var add = base
            add[kSecValueData as String] = Data(v.utf8)
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}

/// Minimal Claude Messages API client (raw HTTPS: there is no official Swift SDK).
struct ClaudeClient {
    static let model = "claude-opus-5-5"
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    enum Failure: LocalizedError {
        case noKey, http(Int, String), refusal, empty

        var errorDescription: String? {
            switch self {
            case .noKey: "Ajoute ta clé API Claude dans Réglages pour utiliser l'IA."
            case .http(401, _): "Clé API refusée : vérifie-la dans Réglages."
            case .http(429, _): "Trop de demandes d'un coup. Réessaie dans un instant."
            case .http(let code, let msg): "Erreur \(code) de l'API Claude. \(msg)"
            case .refusal: "Jarvis ne peut pas répondre à cette demande."
            case .empty: "Réponse vide. Réessaie."
            }
        }
    }

    let apiKey: String

    init(apiKey: String) { self.apiKey = apiKey }

    init() throws {
        guard let k = Keychain.apiKey else { throw Failure.noKey }
        apiKey = k
    }

    private func request(_ body: [String: Any]) throws -> URLRequest {
        var r = URLRequest(url: Self.endpoint)
        r.httpMethod = "POST"
        r.timeoutInterval = 300
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        r.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        r.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        // On a safety refusal, the API retries on another model by itself.
        r.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        var b = body
        b["fallbacks"] = "default"
        r.httpBody = try JSONSerialization.data(withJSONObject: b)
        return r
    }

    private static func errorMessage(_ data: Data) -> String {
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let e = j["error"] as? [String: Any], let m = e["message"] as? String else { return "" }
        return m
    }

    // MARK: Records from a photo

    struct AIRecord: Decodable {
        let exercise_text: String
        let exercise_id: String
        let weight_kg: Double
        let reps: Int
        let date: String
    }

    /// Reads every personal record on a photo (notes, whiteboard, screenshot of another app…).
    func extractRecords(jpeg: Data) async throws -> [AIRecord] {
        let ids = ExerciseLibrary.all.map(\.id) + ["unknown"]
        let catalog = ExerciseLibrary.all.map { "\($0.id): \($0.name)" }.joined(separator: "\n")
        let schema: [String: Any] = [
            "type": "object",
            "properties": [
                "records": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": [
                            "exercise_text": ["type": "string", "description": "Exercise as written on the photo"],
                            "exercise_id": ["type": "string", "enum": ids],
                            "weight_kg": ["type": "number", "description": "Load in kg (convert lb). 0 for bodyweight."],
                            "reps": ["type": "integer", "description": "Repetitions of that set (1 for a max)."],
                            "date": ["type": "string", "description": "YYYY-MM-DD if visible, otherwise empty string"],
                        ],
                        "required": ["exercise_text", "exercise_id", "weight_kg", "reps", "date"],
                        "additionalProperties": false,
                    ],
                ],
            ],
            "required": ["records"],
            "additionalProperties": false,
        ]
        let prompt = """
        This photo shows a person's strength-training personal records (handwritten notes, a whiteboard, a gym screen or a screenshot, often in French).
        List every lift with its load and repetitions. When one exercise shows several sets, return only its best set.
        Map each exercise to the closest id from this catalog, or "unknown":
        \(catalog)
        """
        let body: [String: Any] = [
            "model": Self.model,
            "max_tokens": 16000,
            "output_config": ["effort": "medium", "format": ["type": "json_schema", "schema": schema]],
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]],
                    ["type": "text", "text": prompt],
                ],
            ]],
        ]
        let (data, resp) = try await URLSession.shared.data(for: request(body))
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Failure.http(code, Self.errorMessage(data)) }
        guard let j = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.empty }
        if j["stop_reason"] as? String == "refusal" { throw Failure.refusal }
        let blocks = j["content"] as? [[String: Any]] ?? []
        let text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
        struct Wrapper: Decodable { let records: [AIRecord] }
        guard let d = text.data(using: .utf8), let w = try? JSONDecoder().decode(Wrapper.self, from: d) else { throw Failure.empty }
        return w.records
    }

    // MARK: Coach chat (streaming)

    struct Turn { let role: String; let text: String }

    /// Streams the assistant's reply, chunk by chunk.
    func stream(system: String, turns: [Turn]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let body: [String: Any] = [
                        "model": Self.model,
                        "max_tokens": 16000,
                        "stream": true,
                        "system": system,
                        "output_config": ["effort": "medium"],
                        "messages": turns.map { ["role": $0.role, "content": $0.text] },
                    ]
                    let (bytes, resp) = try await URLSession.shared.bytes(for: request(body))
                    let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                    if code != 200 {
                        var raw = ""
                        for try await line in bytes.lines { raw += line }
                        throw Failure.http(code, Self.errorMessage(Data(raw.utf8)))
                    }
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        guard let d = payload.data(using: .utf8),
                              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { continue }
                        switch j["type"] as? String {
                        case "content_block_delta":
                            if let delta = j["delta"] as? [String: Any], delta["type"] as? String == "text_delta", let t = delta["text"] as? String {
                                continuation.yield(t)
                            }
                        case "message_delta":
                            if let delta = j["delta"] as? [String: Any], delta["stop_reason"] as? String == "refusal" {
                                throw Failure.refusal
                            }
                        case "error":
                            let e = j["error"] as? [String: Any]
                            throw Failure.http(0, e?["message"] as? String ?? "")
                        default:
                            break
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
