import SwiftUI
import PhotosUI
import UIKit

// MARK: - Data (Resources/ExerciseDemos.json)

/// One animated demo: two key poses (start / end) of a stick figure, the equipment around it,
/// and the written technique (setup, steps, breathing, common mistakes).
struct DemoPattern: Decodable {
    struct Point: Decodable { var x: Double; var y: Double }
    /// A fixed point, or a point attached to a joint (`at`) with an offset.
    struct Anchor: Decodable { var at: String?; var x: Double; var y: Double }
    struct Pose: Decodable {
        var p: Point
        /// Torso angle in degrees (0 = right, 90 = down, screen coordinates).
        var t: Double
        /// Upper arm / forearm angles, side A (front) and side B (back).
        var a1: [Double]
        var a2: [Double]
        /// Thigh / shin angles.
        var l1: [Double]
        var l2: [Double]
        /// Half shoulder / hip width (front views).
        var sw: Double
        var hw: Double
        /// Foot and head directions, when not the default.
        var fd: Double?
        var hd: Double?
    }
    struct Prop: Decodable {
        var k: String
        var pts: [Point]?
        var a: Anchor?
        var b: Anchor?
        var w: Double?
        var r: Double?
        var cable: Bool?
    }
    var title: String
    var front: Bool
    var floor: Bool
    var poses: [Pose]
    var props: [Prop]
    var setup: String
    var steps: [String]
    var breathing: String
    var mistakes: [String]
}

enum ExerciseDemos {
    private struct File: Decodable {
        var patterns: [String: DemoPattern]
        var exercises: [String: String]
    }

    private static let file: File? = {
        guard let url = Bundle.main.url(forResource: "ExerciseDemos", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(File.self, from: data)
    }()

    /// Fallback demo by muscle, for an exercise added later without its own demo.
    private static let byMuscle: [MuscleGroup: String] = [
        .chest: "bench_machine", .back: "row", .traps: "shrug", .lowerBack: "back_ext", .shoulders: "ohp_db",
        .rearDelts: "reverse_fly", .biceps: "curl_db", .triceps: "pushdown", .forearms: "curl_bar", .abs: "crunch_machine",
        .obliques: "twist", .quads: "leg_press", .hamstrings: "leg_curl", .glutes: "hip_thrust", .adductors: "adduction", .calves: "calf",
    ]

    static func pattern(for exerciseID: String) -> DemoPattern? {
        guard let file else { return nil }
        let key = file.exercises[exerciseID] ?? ExerciseLibrary.def(exerciseID).flatMap { byMuscle[$0.muscle] } ?? ""
        return file.patterns[key]
    }
}

// MARK: - Skeleton

/// Forward kinematics, same segment lengths as the authoring tool.
private struct Skeleton {
    static let torso = 26.0, neck = 2.0, head = 5.0, upperArm = 14.0, forearm = 13.0, thigh = 17.0, shin = 16.0, foot = 6.0
    var joints: [String: CGPoint] = [:]

    init(_ p: DemoPattern.Pose) {
        func pt(_ o: CGPoint, _ angle: Double, _ l: Double) -> CGPoint {
            let r = angle * .pi / 180
            return CGPoint(x: o.x + l * cos(r), y: o.y + l * sin(r))
        }
        let pelvis = CGPoint(x: p.p.x, y: p.p.y)
        let r = p.t * .pi / 180
        let d = CGPoint(x: cos(r), y: sin(r))
        let perp = CGPoint(x: -d.y, y: d.x)
        let neck = CGPoint(x: pelvis.x + d.x * Self.torso, y: pelvis.y + d.y * Self.torso)
        let sA = CGPoint(x: neck.x - perp.x * p.sw, y: neck.y - perp.y * p.sw)
        let sB = CGPoint(x: neck.x + perp.x * p.sw, y: neck.y + perp.y * p.sw)
        let hA = CGPoint(x: pelvis.x - perp.x * p.hw, y: pelvis.y - perp.y * p.hw)
        let hB = CGPoint(x: pelvis.x + perp.x * p.hw, y: pelvis.y + perp.y * p.hw)
        joints = ["pelvis": pelvis, "neck": neck, "shoulderA": sA, "shoulderB": sB, "hipA": hA, "hipB": hB]
        joints["head"] = pt(neck, p.hd ?? p.t, Self.neck + Self.head)
        for (k, s, arm) in [("A", sA, p.a1), ("B", sB, p.a2)] where arm.count == 2 {
            let e = pt(s, arm[0], Self.upperArm)
            joints["elbow" + k] = e
            joints["hand" + k] = pt(e, arm[1], Self.forearm)
        }
        for (k, h, leg) in [("A", hA, p.l1), ("B", hB, p.l2)] where leg.count == 2 {
            let kn = pt(h, leg[0], Self.thigh)
            let an = pt(kn, leg[1], Self.shin)
            joints["knee" + k] = kn
            joints["ankle" + k] = an
            joints["foot" + k] = pt(an, p.fd ?? (leg[1] - 90), Self.foot)
        }
    }

    subscript(_ name: String) -> CGPoint { joints[name] ?? .zero }
}

private extension DemoPattern.Pose {
    /// Angles interpolated by the shortest way round, so 180° → -150° turns 30°, not 330°.
    func mix(_ o: Self, _ f: Double) -> Self {
        func a(_ x: Double, _ y: Double) -> Double {
            var d = (y - x).truncatingRemainder(dividingBy: 360)
            if d > 180 { d -= 360 } else if d < -180 { d += 360 }
            return x + d * f
        }
        func l(_ x: Double, _ y: Double) -> Double { x + (y - x) * f }
        func pair(_ x: [Double], _ y: [Double]) -> [Double] { zip(x, y).map { a($0, $1) } }
        func opt(_ x: Double?, _ y: Double?, _ fallbackX: Double, _ fallbackY: Double) -> Double? {
            x == nil && y == nil ? nil : a(x ?? fallbackX, y ?? fallbackY)
        }
        return .init(p: .init(x: l(p.x, o.p.x), y: l(p.y, o.p.y)), t: a(t, o.t),
                     a1: pair(a1, o.a1), a2: pair(a2, o.a2), l1: pair(l1, o.l1), l2: pair(l2, o.l2),
                     sw: l(sw, o.sw), hw: l(hw, o.hw),
                     fd: opt(fd, o.fd, (l1.last ?? 90) - 90, (o.l1.last ?? 90) - 90),
                     hd: opt(hd, o.hd, t, o.t))
    }
}

// MARK: - Animation

/// The neon figure doing the movement in a loop: start → end → start.
/// `phase` pins it to one pose (0 = start, 1 = end) instead of animating.
struct ExerciseDemoView: View {
    let pattern: DemoPattern
    var phase: Double? = nil
    var period: Double = 2.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: phase != nil)) { tl in
            let f = phase ?? Self.progress(tl.date, period: period)
            Canvas { ctx, size in draw(&ctx, size: size, f: f) }
        }
        .aspectRatio(120.0 / 90.0, contentMode: .fit)
        .accessibilityLabel("Démonstration animée : \(pattern.title)")
    }

    /// 0 → 1 → 0, with a short hold at each end and an ease in-out.
    static func progress(_ date: Date, period: Double) -> Double {
        let x = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        let tri = x < 0.5 ? x * 2 : (1 - x) * 2
        let held = min(1, max(0, (tri - 0.1) / 0.8))
        return (1 - cos(held * .pi)) / 2
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, f: Double) {
        guard pattern.poses.count == 2 else { return }
        let s = min(size.width / 120, size.height / 90)
        let ox = (size.width - 120 * s) / 2, oy = (size.height - 90 * s) / 2
        func P(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * s, y: oy + p.y * s) }
        let J = Skeleton(pattern.poses[0].mix(pattern.poses[1], f))
        func resolve(_ a: DemoPattern.Anchor) -> CGPoint {
            if let at = a.at { let j = J[at]; return CGPoint(x: j.x + a.x, y: j.y + a.y) }
            return CGPoint(x: a.x, y: a.y)
        }
        let cyan = JarvisPalette.cyan, gold = JarvisPalette.gold
        let frame = Color(red: 0.47, green: 0.55, blue: 0.63), dim = Color(red: 0.12, green: 0.43, blue: 0.51)

        // Grid
        var grid = Path()
        for x in stride(from: 0.0, through: 120, by: 10) { grid.move(to: P(CGPoint(x: x, y: 0))); grid.addLine(to: P(CGPoint(x: x, y: 90))) }
        for y in stride(from: 0.0, through: 90, by: 10) { grid.move(to: P(CGPoint(x: 0, y: y))); grid.addLine(to: P(CGPoint(x: 120, y: y))) }
        ctx.stroke(grid, with: .color(cyan.opacity(0.06)), lineWidth: 0.5)
        if pattern.floor {
            ctx.stroke(Path { $0.move(to: P(CGPoint(x: 0, y: 84))); $0.addLine(to: P(CGPoint(x: 120, y: 84))) }, with: .color(frame), lineWidth: s)
        }

        // Equipment behind the body
        for pr in pattern.props {
            switch pr.k {
            case "poly":
                guard let pts = pr.pts, let first = pts.first else { continue }
                var path = Path(); path.move(to: P(CGPoint(x: first.x, y: first.y)))
                for q in pts.dropFirst() { path.addLine(to: P(CGPoint(x: q.x, y: q.y))) }
                path.closeSubpath()
                ctx.fill(path, with: .color(Color(red: 0.16, green: 0.2, blue: 0.26)))
                ctx.stroke(path, with: .color(frame), lineWidth: 0.4 * s)
            case "line":
                guard let a = pr.a, let b = pr.b else { continue }
                let path = Path { $0.move(to: P(resolve(a))); $0.addLine(to: P(resolve(b))) }
                ctx.stroke(path, with: .color(pr.cable == true ? frame.opacity(0.7) : frame), style: StrokeStyle(lineWidth: max(0.5, (pr.w ?? 1.6) * s), lineCap: .round))
            default: break
            }
        }

        // Body, with a glow layer under it
        ctx.drawLayer { g in
            g.addFilter(.shadow(color: cyan.opacity(0.7), radius: 3 * s))
            var c = g
            func seg2(_ a: String, _ b: String, _ color: Color, _ w: Double) {
                let path = Path { $0.move(to: P(J[a])); $0.addLine(to: P(J[b])) }
                c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: w * s, lineCap: .round))
            }
            for (side, color) in [("B", dim), ("A", cyan)] {
                seg2("hip" + side, "knee" + side, color, 2.6)
                seg2("knee" + side, "ankle" + side, color, 2.4)
                seg2("ankle" + side, "foot" + side, color, 2)
                if side == "B" { seg2("shoulderB", "elbowB", color, 2.2); seg2("elbowB", "handB", color, 2) }
            }
            seg2("pelvis", "neck", cyan, 3.2)
            if pattern.poses[0].sw > 0 { seg2("shoulderA", "shoulderB", cyan, 2.6) }
            if pattern.poses[0].hw > 0 { seg2("hipA", "hipB", cyan, 2.6) }
            seg2("shoulderA", "elbowA", cyan, 2.4)
            seg2("elbowA", "handA", cyan, 2.2)
            let h = P(J["head"]), r = Skeleton.head * s
            c.stroke(Path(ellipseIn: CGRect(x: h.x - r, y: h.y - r, width: 2 * r, height: 2 * r)), with: .color(cyan), lineWidth: 2.2 * s)
        }

        // Equipment held / in front
        for pr in pattern.props {
            guard let a = pr.a else { continue }
            let p = P(resolve(a))
            switch pr.k {
            case "plate", "wheel":
                let r = (pr.r ?? 7) * s
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(gold), lineWidth: 1.6 * s)
            case "db":
                ctx.fill(Path(CGRect(x: p.x - 4 * s, y: p.y - 1.4 * s, width: 8 * s, height: 2.8 * s)), with: .color(gold))
                ctx.fill(Path(CGRect(x: p.x - 4 * s, y: p.y - 2.6 * s, width: 1.4 * s, height: 5.2 * s)), with: .color(gold))
                ctx.fill(Path(CGRect(x: p.x + 2.6 * s, y: p.y - 2.6 * s, width: 1.4 * s, height: 5.2 * s)), with: .color(gold))
            case "kb":
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3.5 * s, y: p.y, width: 7 * s, height: 7 * s)), with: .color(gold))
            case "handle":
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 1.8 * s, y: p.y - 1.8 * s, width: 3.6 * s, height: 3.6 * s)), with: .color(gold), lineWidth: s)
            case "pad":
                let r = (pr.r ?? 3) * s
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(gold))
            case "barbell":
                guard let b = pr.b else { continue }
                let q = P(resolve(b)), e = (pr.r ?? 10) * s
                ctx.stroke(Path { $0.move(to: CGPoint(x: p.x - e, y: p.y)); $0.addLine(to: CGPoint(x: q.x + e, y: q.y)) }, with: .color(gold), lineWidth: 1.4 * s)
                for x in [p.x - e, q.x + e] { ctx.fill(Path(CGRect(x: x - 1.2 * s, y: p.y - 5 * s, width: 2.4 * s, height: 10 * s)), with: .color(gold)) }
            default: break
            }
        }

        // Joints
        for j in ["elbowA", "handA", "kneeA", "ankleA"] {
            let p = P(J[j])
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - s, y: p.y - s, width: 2 * s, height: 2 * s)), with: .color(.white))
        }
    }
}

// MARK: - Sheet

/// "Démo & technique": the animation, start and end positions, the written technique,
/// what the weight means, the user's own photo of the machine and a video search.
struct ExerciseDemoSheet: View {
    let exerciseID: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var pickerItem: PhotosPickerItem?
    @State private var photo: UIImage?
    private let store = MachineStore.shared

    private var def: ExerciseDef? { ExerciseLibrary.def(exerciseID) }
    private var pattern: DemoPattern? { ExerciseDemos.pattern(for: exerciseID) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let pattern {
                        Card {
                            ExerciseDemoView(pattern: pattern)
                                .frame(maxWidth: .infinity)
                                .background(JarvisPalette.ink, in: RoundedRectangle(cornerRadius: 14))
                            HStack(spacing: 10) {
                                keyPose(pattern, 0, "Départ")
                                keyPose(pattern, 1, "Arrivée")
                            }
                            if let d = def {
                                Text("Muscle travaillé : \(d.muscle.label)\(d.secondary.isEmpty ? "" : " · aussi \(d.secondary.map(\.label).joined(separator: ", ").lowercased())")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        technique(pattern)
                    } else {
                        Card { Text("Pas encore d'animation pour cet exercice.").foregroundStyle(.secondary) }
                    }
                    if let d = def {
                        Card(tint: JarvisPalette.gold) {
                            HUDLabel("Le poids indiqué", color: JarvisPalette.gold)
                            Text("Poids \(d.loadMode.short)").font(.headline).foregroundStyle(.white)
                            Text(loadExplanation(d.loadMode)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    photoCard
                    Button {
                        let q = "\(def?.fr ?? def?.name ?? "") technique musculation"
                        if let url = URL(string: "https://www.youtube.com/results?search_query=" + (q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")) { openURL(url) }
                    } label: {
                        Label("Voir des vidéos de l'exercice", systemImage: "play.rectangle.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.neon)
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle(def?.name ?? "Démo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .onAppear { loadPhoto() }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
                    let small = img.preparingThumbnail(of: Self.fit(img.size, max: 1400)) ?? img
                    store.setPhoto(small.jpegData(compressionQuality: 0.75), for: exerciseID)
                    photo = small
                    pickerItem = nil
                }
            }
        }
    }

    private func keyPose(_ p: DemoPattern, _ i: Double, _ label: String) -> some View {
        VStack(spacing: 4) {
            ExerciseDemoView(pattern: p, phase: i)
                .background(JarvisPalette.ink, in: RoundedRectangle(cornerRadius: 10))
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.cyan)
        }
        .frame(maxWidth: .infinity)
    }

    private func technique(_ p: DemoPattern) -> some View {
        Card {
            HUDLabel("Installation")
            Text(p.setup).font(.subheadline).foregroundStyle(.white)
            HUDLabel("Exécution")
            ForEach(Array(p.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(i + 1)").mono(13, .bold).foregroundStyle(JarvisPalette.ink)
                        .frame(width: 22, height: 22).background(JarvisPalette.cyan, in: Circle())
                    Text(step).font(.subheadline).foregroundStyle(.white)
                }
            }
            if let cue = def?.cue, !cue.isEmpty {
                Label(cue, systemImage: "lightbulb.fill").font(.subheadline).foregroundStyle(JarvisPalette.gold)
            }
            HUDLabel("Respiration")
            Label(p.breathing, systemImage: "wind").font(.subheadline).foregroundStyle(.white)
            HUDLabel("Erreurs à éviter", color: JarvisPalette.red)
            ForEach(p.mistakes, id: \.self) { m in
                Label(m, systemImage: "xmark.circle.fill").font(.subheadline).foregroundStyle(.white.opacity(0.9))
                    .symbolRenderingMode(.multicolor)
            }
            Text("Tempo conseillé : 2 s en descente, 1 s en montée, sans à-coups.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var photoCard: some View {
        Card {
            HUDLabel("Ma machine")
            if let photo {
                Image(uiImage: photo).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                Text("Ajoute une photo de la machine de ta salle (ou de tes réglages) : tu la retrouveras ici à chaque séance.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(photo == nil ? "Ajouter une photo" : "Changer", systemImage: "photo")
                }
                Spacer()
                if photo != nil {
                    Button(role: .destructive) {
                        store.setPhoto(nil, for: exerciseID)
                        photo = nil
                    } label: { Label("Supprimer", systemImage: "trash") }
                }
            }
            .font(.subheadline.weight(.semibold))
            if let note = store.notes[exerciseID], !note.isEmpty {
                Label(note, systemImage: "slider.horizontal.3").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func loadPhoto() {
        guard store.photos.contains(exerciseID), let data = try? Data(contentsOf: MachineStore.photoURL(exerciseID)) else { return }
        photo = UIImage(data: data)
    }

    private static func fit(_ size: CGSize, max m: CGFloat) -> CGSize {
        let k = min(1, m / max(size.width, size.height))
        return CGSize(width: size.width * k, height: size.height * k)
    }

    private func loadExplanation(_ mode: LoadMode) -> String {
        switch mode {
        case .barbell: "Note le poids total : la barre (20 kg en général) plus tous les disques des deux côtés."
        case .total: "Note le poids total de la charge que tu tiens (un seul haltère ou une seule kettlebell)."
        case .perDumbbell: "Note le poids d'un seul haltère : avec 2 × 20 kg, écris 20."
        case .perArm: "Exercice à un bras : note le poids pour un bras."
        case .perSide: "Note le poids d'un seul côté de la poulie (chaque pile a sa charge)."
        case .stack: "Note le chiffre affiché sur la pile de la machine."
        case .plates: "Note le total des disques ajoutés sur la machine (sans le chariot ou la barre guidée)."
        case .bodyweight: "Exercice au poids du corps : note seulement la charge ajoutée (lest), 0 sinon."
        case .assisted: "Machine assistée : le poids t'aide. Moins il y en a, plus c'est dur."
        }
    }
}
