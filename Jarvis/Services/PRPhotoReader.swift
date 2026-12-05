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
    /// Exercise name as read on the photo (used for exercises Jarvis doesn't know).
    var label = ""
    /// Index of the line it comes from.
    var line: Int?

    /// Id saved for an exercise the library doesn't know: "custom.<name>".
    var customID: String { "custom." + label.folded.replacingOccurrences(of: " ", with: "-") }
    var cleanLabel: String { label.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)).capitalized }
}

/// A piece of text read on the photo, with its position (Vision coordinates: 0-1, origin bottom-left).
struct OCRToken: Hashable {
    let text: String
    let box: CGRect
}

/// Free, on-device reading of records on a photo: Apple Vision text recognition + Jarvis' parser.
/// Handles notes, other apps' screenshots (Strong, Hevy, Notes…) and gym boards laid out as tables.
enum PRPhotoReader {

    static func normalized(_ image: UIImage, maxSide: CGFloat = 2600) -> UIImage {
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// JPEG sized for the Claude API (long side ≤ 1568 px).
    static func jpegForAI(_ image: UIImage) -> Data? {
        normalized(image, maxSide: 1568).jpegData(compressionQuality: 0.85)
    }

    // MARK: OCR

    static func recognize(_ image: UIImage) async throws -> [OCRToken] {
        guard let cg = normalized(image).cgImage else { return [] }
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<[OCRToken], Error>) in
            let once = ResumeOnce(cont)
            let request = VNRecognizeTextRequest { req, error in
                if let error { once.resume(.failure(error)); return }
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                once.resume(.success(obs.compactMap { o in
                    guard let t = o.topCandidates(1).first?.string, !t.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                    return OCRToken(text: t, box: o.boundingBox)
                }))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["fr-FR", "en-US"]
            // Language correction "fixes" numbers and abbreviations (DC, 3x8): keep it off.
            request.usesLanguageCorrection = false
            request.minimumTextHeight = 0.008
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

    /// Groups tokens that sit on the same horizontal line, left to right (rebuilds table rows).
    static func rows(_ tokens: [OCRToken]) -> [[OCRToken]] {
        let sorted = tokens.sorted { $0.box.midY > $1.box.midY }
        var rows: [[OCRToken]] = []
        for t in sorted {
            if let i = rows.indices.last, let ref = rows[i].first {
                let overlap = min(ref.box.maxY, t.box.maxY) - max(ref.box.minY, t.box.minY)
                if overlap > 0.5 * min(ref.box.height, t.box.height) {
                    rows[i].append(t)
                    continue
                }
            }
            rows.append([t])
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX } }
    }

    static func text(of row: [OCRToken]) -> String { row.map(\.text).joined(separator: "   ") }

    /// Resumes a continuation exactly once (Vision may report both a result and an error).
    private final class ResumeOnce: @unchecked Sendable {
        private var cont: CheckedContinuation<[OCRToken], Error>?
        private let lock = NSLock()
        init(_ c: CheckedContinuation<[OCRToken], Error>) { cont = c }
        func resume(_ r: Result<[OCRToken], Error>) {
            lock.lock()
            let c = cont
            cont = nil
            lock.unlock()
            c?.resume(with: r)
        }
    }

    // MARK: Regex helpers

    private static func matches(_ s: String, _ pattern: String) -> [(range: NSRange, groups: [String])] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (m.range, (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) })
        }
    }

    private static func num(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")) }

    // Number not glued to another digit (so "4500 kg" never reads as "500 kg").
    private static let n = #"(?<![\d.,])(\d{1,3}(?:[.,]\d{1,2})?)"#
    private static let small = #"(?<![\d.,])(\d{1,2})"#
    private static let kg = #"(kg|kgs|kilos?|lbs?|livres?)"#
    private static let times = #"\s*[x×X\*]\s*"#
    private static let repWord = #"(reps?|rép\w*|rep\w*|fois|r\b)"#

    struct Lift { var weight: Double; var reps: Int }

    private static func toKg(_ w: Double, unit: String) -> Double {
        let u = unit.lowercased()
        return u.hasPrefix("lb") || u.hasPrefix("livre") ? (w * 0.45359237 * 4).rounded() / 4 : w
    }

    /// Every lift written on one line: "100 kg × 5", "5 x 100", "3x8 à 80kg", "80kg 3x8", "100kg 5 reps", "225 lb x 3", "PR 140"…
    static func lifts(in line: String) -> [Lift] {
        var s = line.replacingOccurrences(of: "×", with: "x").replacingOccurrences(of: "X", with: "x")
        // Dates are not lifts ("PR 12/03/25").
        for p in [#"\b\d{1,2}/\d{1,2}(?:/\d{2,4})?\b"#, #"\b\d{1,2}[.\-]\d{1,2}[.\-]\d{2,4}\b"#, #"\b20\d{2}-\d{1,2}-\d{1,2}\b"#] {
            s = s.replacingOccurrences(of: p, with: " ", options: .regularExpression)
        }
        var out: [Lift] = []

        func consume(_ pattern: String, _ make: ([String]) -> Lift?) {
            for m in matches(s, pattern).reversed() {
                guard let l = make(m.groups) else { continue }
                out.append(l)
                let ns = s as NSString
                s = ns.replacingCharacters(in: m.range, with: String(repeating: " ", count: m.range.length))
            }
        }

        // 3x8 @ 80 kg  (sets x reps then load)
        consume(small + times + small + #"\s*(?:@|à|a|avec|:|-|–)?\s*"# + n + #"\s*"# + kg) { g in
            guard let r = Int(g[2]), let w = num(g[3]) else { return nil }
            return Lift(weight: toKg(w, unit: g[4]), reps: r)
        }
        // 2x32kg x8  (a pair of dumbbells, then reps)
        consume(#"(?<![\d.,])[12]"# + times + n + #"\s*"# + kg + times + small + #"(?![\d.,])"#) { g in
            guard let w = num(g[1]), let r = Int(g[3]) else { return nil }
            return Lift(weight: toKg(w, unit: g[2]), reps: r)
        }
        // 3x5 120  (sets x reps then a bare load)
        consume(small + times + small + #"\s*(?:@|à|a|avec|:|-|–)?\s*"# + n + #"(?![\d.,]|\s*x)"#) { g in
            guard let sets = Int(g[1]), sets <= 10, let r = Int(g[2]), let w = num(g[3]), w >= 20, w > Double(r) else { return nil }
            return Lift(weight: w, reps: r)
        }
        // 80 kg 3x8  (load then sets x reps)
        consume(n + #"\s*"# + kg + #"\s*[:\-–,]?\s*"# + small + times + small + #"(?!\s*(?:kg|kilo|lb))"#) { g in
            guard let w = num(g[1]), let r = Int(g[4]) else { return nil }
            return Lift(weight: toKg(w, unit: g[2]), reps: r)
        }
        // 100 kg x 5 / 5 x 100 kg / 100 x 5 reps / 100x5
        consume(n + #"\s*"# + kg + "?" + times + n + #"\s*(kg|kgs|kilos?|lbs?|reps?|rép\w*|rep\w*|fois)?"#) { g in
            guard let a = num(g[1]), let b = num(g[3]) else { return nil }
            let aUnit = g[2], bUnit = g[4].lowercased()
            let bIsLoad = bUnit.hasPrefix("k") || bUnit.hasPrefix("l")
            if !aUnit.isEmpty || (!bUnit.isEmpty && !bIsLoad) { return Lift(weight: toKg(a, unit: aUnit), reps: Int(b)) }
            if bIsLoad { return Lift(weight: toKg(b, unit: bUnit), reps: Int(a)) }
            // No unit: the bigger number is the load, if the other one looks like reps.
            let w = max(a, b), r = min(a, b)
            return r <= 30 && r == r.rounded() ? Lift(weight: w, reps: Int(r)) : nil
        }
        // 100 kg ... 5 reps
        consume(n + #"\s*"# + kg + #"\b[^\d]{0,14}?"# + small + #"\s*"# + repWord) { g in
            guard let w = num(g[1]), let r = Int(g[3]) else { return nil }
            return Lift(weight: toKg(w, unit: g[2]), reps: r)
        }
        // 5 reps ... 100 kg
        consume(small + #"\s*"# + repWord + #"[^\d]{0,14}?"# + n + #"\s*"# + kg) { g in
            guard let r = Int(g[1]), let w = num(g[3]) else { return nil }
            return Lift(weight: toKg(w, unit: g[4]), reps: r)
        }
        // 5RM : 100
        consume(small + #"\s*rm\b\D{0,6}"# + n) { g in
            guard let r = Int(g[1]), let w = num(g[2]) else { return nil }
            return Lift(weight: w, reps: max(1, r))
        }
        if out.isEmpty {
            // PR 140 / max : 140 / 1RM 140 / record 140 kg
            consume(#"\b(pr|max|1rm|e1rm|record|best|meilleur\w*|top)\b\D{0,8}"# + n + #"\s*"# + kg + "?") { g in
                guard let w = num(g[2]) else { return nil }
                return Lift(weight: toKg(w, unit: g[3]), reps: 1)
            }
        }
        if out.isEmpty {
            // A lone load: "140 kg"
            consume(n + #"\s*"# + kg + #"\b"#) { g in
                guard let w = num(g[1]) else { return nil }
                return Lift(weight: toKg(w, unit: g[2]), reps: 1)
            }
        }
        return out.filter { $0.weight >= 0 && $0.weight <= 500 && $0.reps >= 1 && $0.reps <= 50 }
    }

    /// Column headers of workout apps ("SET  PREVIOUS  KG  REPS"): they never start a new exercise.
    private static let headerWords: Set<String> = ["set", "sets", "serie", "series", "weight", "poids", "reps", "rep", "kg", "lbs", "lb",
                                                   "previous", "precedent", "rest", "repos", "notes", "note", "warm", "warmup", "echauffement",
                                                   "charge", "charges", "volume", "rpe", "best", "e1rm", "1rm", "date", "exercise", "exercice"]

    /// Lines that never hold a record (totals, durations, calories…).
    private static func isNoise(_ folded: String) -> Bool {
        let words = ["volume", "total", "tonnage", "kcal", "calorie", "duree", "duration", "temps", "bodyweight", "poids de corps", "poids corporel", "workout volume"]
        return words.contains { (" " + folded + " ").contains(" " + $0 + " ") }
    }

    // MARK: Dates

    private static let months: [String: Int] = [
        "janv": 1, "jan": 1, "fevr": 2, "fev": 2, "feb": 2, "mars": 3, "mar": 3, "avr": 4, "apr": 4, "mai": 5, "may": 5, "juin": 6, "jun": 6,
        "juil": 7, "jul": 7, "aout": 8, "aug": 8, "sept": 9, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
    ]

    static func date(in line: String) -> Date? {
        let cal = Calendar.current
        let year = cal.component(.year, from: .now)
        if let m = matches(line, #"\b(20\d{2})-(\d{1,2})-(\d{1,2})\b"#).first, let y = Int(m.groups[1]), let mo = Int(m.groups[2]), let d = Int(m.groups[3]) {
            return valid(cal.date(from: DateComponents(year: y, month: mo, day: d)))
        }
        if let m = matches(line, #"\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b"#).first ?? matches(line, #"\b(\d{1,2})[.\-](\d{1,2})[.\-](\d{2,4})\b"#).first,
           let d = Int(m.groups[1]), let mo = Int(m.groups[2]), (1...31).contains(d), (1...12).contains(mo) {
            var y = Int(m.groups[3]) ?? year
            if y < 100 { y += 2000 }
            return valid(cal.date(from: DateComponents(year: y, month: mo, day: d)))
        }
        let f = line.folded
        // "12 mars 2025", "mar 12, 2025"
        for m in matches(f, #"\b(\d{1,2})\s+([a-z]{3,9})\.?(?:\s+(20\d{2}))?\b"#) {
            if let d = Int(m.groups[1]), let mo = month(m.groups[2]) {
                return valid(cal.date(from: DateComponents(year: Int(m.groups[3]) ?? year, month: mo, day: d)))
            }
        }
        for m in matches(f, #"\b([a-z]{3,9})\.?\s+(\d{1,2})(?:\s+(20\d{2}))?\b"#) {
            if let mo = month(m.groups[1]), let d = Int(m.groups[2]), (1...31).contains(d) {
                return valid(cal.date(from: DateComponents(year: Int(m.groups[3]) ?? year, month: mo, day: d)))
            }
        }
        return nil
    }

    private static func month(_ word: String) -> Int? {
        for (k, v) in months where word.hasPrefix(k) { return v }
        return nil
    }

    private static func valid(_ d: Date?) -> Date? {
        guard let d, d <= Date().addingTimeInterval(86_400), d > Date(timeIntervalSince1970: 946_684_800) else { return nil }
        return d
    }

    // MARK: Parser

    /// Records from OCR tokens: tries a board/table layout first, then line by line.
    static func parse(tokens: [OCRToken], userName: String? = nil) -> [RecordDraft] {
        let r = rows(tokens)
        let table = parseTable(r, userName: userName)
        let lines = parse(r.map(text(of:)))
        // Keep whichever reading found more known exercises.
        let known = { (d: [RecordDraft]) in d.filter { $0.exerciseID != nil }.count }
        return known(table) > known(lines) ? table : lines
    }

    /// Records from plain text lines (OCR rows or text pasted from another app).
    static func parse(_ lines: [String]) -> [RecordDraft] {
        var out: [RecordDraft] = []
        var current: ExerciseDef?
        var currentText = ""
        var currentDate = Date()
        // A "KG  REPS" column header was seen: the next rows are "set  load  reps".
        var table = false
        for (index, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if let d = date(in: line) { currentDate = d }
            let folded = line.folded
            if isColumnHeader(folded) { table = true; continue }
            // The exercise name is the text before the first number.
            let namePart = line.split(whereSeparator: { $0.isNumber }).first.map(String.init) ?? line
            if let e = ExerciseLibrary.match(namePart) ?? ExerciseLibrary.match(line) {
                current = e
                currentText = namePart.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols))
            } else if line.rangeOfCharacter(from: .decimalDigits) == nil && line.count > 3 && line.count < 40 && !isNoise(folded)
                        && !folded.split(separator: " ").contains(where: { headerWords.contains(String($0)) }) {
                // An unknown exercise heading: don't attach the next sets to the previous exercise.
                current = nil
                currentText = line
            } else if namePart.folded.filter(\.isLetter).count >= 4 && !isNoise(folded) && date(in: line) == nil
                        && !namePart.folded.split(separator: " ").allSatisfy({ headerWords.contains(String($0)) || $0.count <= 2 }) {
                // "Machine XYZ 50 kg x 10": a name Jarvis doesn't know, followed by a lift.
                current = nil
                currentText = namePart.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols))
            }
            guard !isNoise(folded) else { continue }
            var found: [Lift] = []
            if table, let l = columnRow(line) { found = [l] } else { found = lifts(in: line) }
            // Bodyweight or held for time: "Vertical knee raise 15 reps", "Planche 90 s".
            if found.isEmpty, let m = matches(line, small.replacingOccurrences(of: "{1,2}", with: "{1,3}") + #"\s*(reps?|rép\w*|fois|s|sec\w*)\b"#).first,
               let r = Int(m.groups[1]), r >= 1, r <= 600 {
                found = [Lift(weight: 0, reps: r)]
            }
            // Board style "SQUAT   140": an exercise and one bare number.
            if found.isEmpty, current != nil, let e = ExerciseLibrary.match(namePart), e.id == current?.id {
                let nums = matches(line, n + #"(?![\d.,])"#).compactMap { num($0.groups[1]) }.filter { $0 >= 10 && $0 <= 450 }
                if nums.count == 1 { found = [Lift(weight: nums[0], reps: 1)] }
            }
            // Warm-up rows ("W", "É", "échauffement") are unticked.
            let warmup = folded.hasPrefix("w ") || folded.hasPrefix("e ") || folded.contains("echauffement") || folded.contains("warm")
            for l in found {
                let label = currentText.isEmpty ? namePart : currentText
                out.append(RecordDraft(exerciseID: current?.id, rawText: label + (label == line ? "" : " · " + line), weight: l.weight, reps: l.reps,
                                       date: currentDate, include: !warmup, label: label, line: index))
            }
        }
        return out
    }

    /// "SET  PREVIOUS  KG  REPS", "Série  Poids  Rép.", "WEIGHT & REPS"…
    static func isColumnHeader(_ folded: String) -> Bool {
        let words = Set(folded.split(separator: " ").map(String.init))
        let load: Set<String> = ["kg", "kgs", "lbs", "lb", "poids", "weight", "charge"]
        let reps: Set<String> = ["reps", "rep", "rep.", "repetitions", "rept", "rps"]
        return !words.isDisjoint(with: load) && !words.isDisjoint(with: reps) && folded.rangeOfCharacter(from: .decimalDigits) == nil
    }

    /// A row of a workout-app table: "1   80   8", "W  40  12 ✓", "2  80 kg x 8  85  6" (previous column then this one).
    static func columnRow(_ line: String) -> Lift? {
        let cleaned = line.replacingOccurrences(of: #"[✓✔☑]"#, with: " ", options: .regularExpression)
        guard let m = matches(cleaned, n + #"\s*(kg|kgs|lbs?)?\s+"# + small + #"\s*(?:reps?)?\s*$"#).last,
              let w = num(m.groups[1]), let r = Int(m.groups[3]), r >= 1 else { return nil }
        // "1 80 8": the first number is the set number, the load and reps come last.
        return Lift(weight: toKg(w, unit: m.groups[2]), reps: r)
    }

    /// Gym boards: a header row of exercises, then one row per person with numbers under each column.
    static func parseTable(_ rows: [[OCRToken]], userName: String?) -> [RecordDraft] {
        for (i, row) in rows.enumerated() {
            let headers: [(def: ExerciseDef, x: CGFloat)] = row.compactMap { t in
                guard lifts(in: t.text).isEmpty, let d = ExerciseLibrary.match(t.text) else { return nil }
                return (d, t.box.midX)
            }
            guard Set(headers.map(\.def.id)).count >= 2 else { continue }
            var out: [RecordDraft] = []
            let dataRows = rows[(i + 1)...].prefix(30)
            let user = userName?.folded ?? ""
            let multiplePeople = dataRows.filter { r in r.contains { $0.text.rangeOfCharacter(from: .decimalDigits) != nil } }.count > 1
            for (k, r) in dataRows.enumerated() {
                let label = r.filter { $0.text.rangeOfCharacter(from: .decimalDigits) == nil }.map(\.text).joined(separator: " ")
                let isUser = !user.isEmpty && label.folded.contains(user)
                for t in r {
                    let l = lifts(in: t.text).first
                        ?? matches(t.text, n + #"(?![\d.,])"#).compactMap { num($0.groups[1]) }.first.map { Lift(weight: $0, reps: 1) }
                    guard let lift = l, lift.weight >= 10,
                          let col = headers.min(by: { abs($0.x - t.box.midX) < abs($1.x - t.box.midX) }) else { continue }
                    out.append(RecordDraft(exerciseID: col.def.id, rawText: (label.isEmpty ? "" : label + " · ") + col.def.name + " " + t.text,
                                           weight: lift.weight, reps: lift.reps, date: Date(),
                                           include: !multiplePeople || isUser, label: col.def.name, line: i + 1 + k))
                }
            }
            if !out.isEmpty { return out }
        }
        return []
    }

    /// Keeps the best set (highest estimated 1RM) of each exercise; unknown exercises are kept as they are.
    static func bestPerExercise(_ drafts: [RecordDraft]) -> [RecordDraft] {
        var best: [String: RecordDraft] = [:]
        var order: [String] = []
        var unknown: [RecordDraft] = []
        for d in drafts {
            guard let id = d.exerciseID else { unknown.append(d); continue }
            if let b = best[id] {
                if Strength.oneRM(weight: d.weight, reps: d.reps) > Strength.oneRM(weight: b.weight, reps: b.reps) { best[id] = d }
            } else {
                best[id] = d
                order.append(id)
            }
        }
        return order.compactMap { best[$0] } + unknown
    }
}
