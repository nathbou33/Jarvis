import Foundation
import UIKit
import Vision

/// A record found on a photo, waiting for the user's review.
struct RecordDraft: Identifiable, Hashable {
    let id = UUID()
    var exerciseID: String?
    var rawText: String
    var weight: Double
    var reps: Int
    var date: Date
    var include = true
}

/// Free, on-device reading of records on a photo (Apple Vision text recognition + Jarvis' parser).
enum PRPhotoReader {

    static func normalized(_ image: UIImage, maxSide: CGFloat = 2000) -> UIImage {
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// JPEG sized for the Claude API (long side ≤ 1568 px).
    static func jpegForAI(_ image: UIImage) -> Data? {
        normalized(image, maxSide: 1568).jpegData(compressionQuality: 0.8)
    }

    static func recognizeLines(_ image: UIImage) async throws -> [String] {
        guard let cg = normalized(image).cgImage else { return [] }
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<[String], Error>) in
            let once = ResumeOnce(cont)
            let request = VNRecognizeTextRequest { req, error in
                if let error { once.resume(.failure(error)); return }
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                // Top to bottom, then left to right.
                let sorted = obs.sorted {
                    abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.01 ? $0.boundingBox.midY > $1.boundingBox.midY : $0.boundingBox.minX < $1.boundingBox.minX
                }
                once.resume(.success(sorted.compactMap { $0.topCandidates(1).first?.string }))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["fr-FR", "en-US"]
            request.usesLanguageCorrection = false
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try VNImageRequestHandler(cgImage: cg, orientation: .up).perform([request])
                    once.resume(.success([]))
                } catch {
                    once.resume(.failure(error))
                }
            }
        }
    }

    /// Resumes a continuation exactly once (Vision may report both a result and an error).
    private final class ResumeOnce: @unchecked Sendable {
        private var cont: CheckedContinuation<[String], Error>?
        private let lock = NSLock()
        init(_ c: CheckedContinuation<[String], Error>) { cont = c }
        func resume(_ r: Result<[String], Error>) {
            lock.lock()
            let c = cont
            cont = nil
            lock.unlock()
            c?.resume(with: r)
        }
    }

    // MARK: Parser

    private static func numbers(_ s: String, _ pattern: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
        }
    }

    private static func num(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")) }

    private static func date(in s: String) -> Date? {
        guard let m = numbers(s, #"\b(\d{1,2})[/.\-](\d{1,2})(?:[/.\-](\d{2,4}))?\b"#).first,
              let d = Int(m[1]), let mo = Int(m[2]), (1...31).contains(d), (1...12).contains(mo) else { return nil }
        var y = Int(m[3]) ?? Calendar.current.component(.year, from: .now)
        if y < 100 { y += 2000 }
        return Calendar.current.date(from: DateComponents(year: y, month: mo, day: d))
    }

    /// Weight and reps in one line: "100 kg x 5", "5x100", "100kg 5 reps", "PR 140".
    private static func lift(in line: String) -> (weight: Double, reps: Int)? {
        let s = line.lowercased().replacingOccurrences(of: "×", with: "x")
        if let m = numbers(s, #"(\d{1,3}(?:[.,]\d{1,2})?)\s*(kg|kgs|kilos?)?\s*[x*]\s*(\d{1,3}(?:[.,]\d{1,2})?)\s*(kg|kgs|kilos?|reps?|rép\w*|fois)?"#).first,
           let a = num(m[1]), let b = num(m[3]) {
            let aKg = !m[2].isEmpty, bKg = m[4].hasPrefix("k"), bReps = !m[4].isEmpty && !bKg
            if aKg || bReps { return (weight: a, reps: Int(b)) }
            if bKg { return (weight: b, reps: Int(a)) }
            let w = max(a, b), r = min(a, b)
            if r <= 30 { return (weight: w, reps: Int(r)) }
            return nil
        }
        let kg = numbers(s, #"(\d{1,3}(?:[.,]\d{1,2})?)\s*(kg|kgs|kilos?)\b"#).first.flatMap { num($0[1]) }
        let reps = numbers(s, #"(\d{1,2})\s*(reps?|rép\w*|fois|rm)\b"#).first.flatMap { Int($0[1]) }
        if let kg { return (weight: kg, reps: reps ?? 1) }
        if let m = numbers(s, #"\b(pr|max|1rm|record)\b\D{0,4}(\d{2,3}(?:[.,]\d{1,2})?)"#).first, let w = num(m[2]) { return (weight: w, reps: 1) }
        return nil
    }

    /// Turns OCR lines into record drafts. An exercise name on one line applies to the numbers on the next lines.
    static func parse(_ lines: [String]) -> [RecordDraft] {
        var out: [RecordDraft] = []
        var currentExercise: ExerciseDef?
        var currentText = ""
        var currentDate = Date()
        for line in lines {
            if let d = date(in: line) { currentDate = d }
            if let e = ExerciseLibrary.match(line) {
                currentExercise = e
                currentText = line
            }
            guard let l = lift(in: line), l.weight > 0 || l.reps > 0 else { continue }
            let label = currentExercise == nil ? line : (currentText == line ? line : currentText + " · " + line)
            out.append(RecordDraft(exerciseID: currentExercise?.id, rawText: label, weight: l.weight, reps: max(1, l.reps), date: currentDate))
        }
        // Keep only the best set per exercise.
        var best: [String: RecordDraft] = [:]
        var unknown: [RecordDraft] = []
        for d in out {
            guard let id = d.exerciseID else { unknown.append(d); continue }
            if let b = best[id], Strength.oneRM(weight: b.weight, reps: b.reps) >= Strength.oneRM(weight: d.weight, reps: d.reps) { continue }
            best[id] = d
        }
        return best.values.sorted { $0.rawText < $1.rawText } + unknown
    }
}
