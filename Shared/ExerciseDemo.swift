import SwiftUI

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
    /// Key of the pattern ("bench_bar").
    var id: String
    /// Which way is the effort: "end" (start → end, e.g. bench press), "start" (the end is the low point, e.g. squat), "hold" (plank).
    var effort: String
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

    /// Fallback demo by muscle (MuscleGroup raw value), for an exercise added later without its own demo.
    private static let byMuscle: [String: String] = [
        "chest": "bench_machine", "back": "row", "traps": "shrug", "lowerBack": "back_ext", "shoulders": "ohp_db",
        "rearDelts": "reverse_fly", "biceps": "curl_db", "triceps": "pushdown", "forearms": "curl_bar", "abs": "crunch_machine",
        "obliques": "twist", "quads": "leg_press", "hamstrings": "leg_curl", "glutes": "hip_thrust", "adductors": "adduction", "calves": "calf",
    ]

    static func pattern(id exerciseID: String, muscle: String?) -> DemoPattern? {
        guard let file else { return nil }
        let key = file.exercises[exerciseID] ?? muscle.flatMap { byMuscle[$0] } ?? ""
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

/// The neon figure doing the movement in a loop, made to be understood at a glance:
/// zoomed on the body, start and end positions in ghost, the path of the moving part with an arrow,
/// the working muscle lit in orange during the effort, and (in big) what to do at each moment.
/// `phase` pins it to one pose (0 = start, 1 = end) instead of animating.
struct ExerciseDemoView: View {
    let pattern: DemoPattern
    var phase: Double? = nil
    /// Seconds for a whole repetition (fast effort, slow return).
    var period: Double = 3.6
    /// Muscle lit during the effort (MuscleGroup raw value: "chest", "quads"…).
    var muscle: String? = nil
    /// "Effort · souffle", "Descente lente · inspire"… over the animation.
    var captions = false

    /// Where we are in the repetition.
    struct Stage {
        var f: Double
        var towardEnd: Bool
        /// 0…1: how much the muscle works right now.
        var effort: Double
        var label: String
        var isEffort: Bool
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: phase != nil)) { tl in
            let st = phase.map { Stage(f: $0, towardEnd: $0 < 0.5, effort: 0.6, label: "", isEffort: false) } ?? stage(tl.date)
            Canvas { ctx, size in draw(&ctx, size: size, st: st) }
                .overlay(alignment: .topLeading) {
                    if captions && !st.label.isEmpty {
                        Label(st.label, systemImage: st.isEffort ? "bolt.fill" : (pattern.effort == "hold" ? "pause.fill" : "tortoise.fill"))
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(st.isEffort ? Color.orange : JarvisPalette.cyan)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(.black.opacity(0.6), in: Capsule())
                            .padding(8)
                    }
                }
        }
        .aspectRatio(120.0 / 90.0, contentMode: .fit)
        .clipped()
        .accessibilityLabel("Démonstration animée : \(pattern.title)")
    }

    /// Hold at the start, move, hold at the end, move back. The effort is quick (1 s), the return slow (2 s).
    func stage(_ date: Date) -> Stage {
        let x = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        let hold = pattern.effort == "hold"
        let effortAtEnd = pattern.effort != "start"
        let holdT = 0.14
        let toEnd = hold ? 0.36 : (effortAtEnd ? 0.25 : 0.47)
        let back = 1 - 2 * holdT - toEnd
        func ease(_ v: Double) -> Double { (1 - cos(min(1, max(0, v)) * .pi)) / 2 }
        if hold {
            let lbl = pattern.id == "farmer" ? "Marche à petits pas · gainé" : "Tiens la position · respire"
            if x < holdT { return Stage(f: 0, towardEnd: true, effort: 1, label: lbl, isEffort: true) }
            if x < holdT + toEnd { return Stage(f: ease((x - holdT) / toEnd), towardEnd: true, effort: 1, label: lbl, isEffort: true) }
            if x < 2 * holdT + toEnd { return Stage(f: 1, towardEnd: false, effort: 1, label: lbl, isEffort: true) }
            return Stage(f: 1 - ease((x - 2 * holdT - toEnd) / back), towardEnd: false, effort: 1, label: lbl, isEffort: true)
        }
        let effortLabel = "Effort · souffle"
        let returnLabel = effortAtEnd ? "Retour lent · inspire" : "Descends lentement · inspire"
        if x < holdT {
            return Stage(f: 0, towardEnd: true, effort: effortAtEnd ? 0.25 : 0.5, label: "Position de départ", isEffort: false)
        }
        if x < holdT + toEnd {
            return Stage(f: ease((x - holdT) / toEnd), towardEnd: true, effort: effortAtEnd ? 1 : 0.55,
                         label: effortAtEnd ? effortLabel : returnLabel, isEffort: effortAtEnd)
        }
        if x < 2 * holdT + toEnd {
            return Stage(f: 1, towardEnd: false, effort: effortAtEnd ? 1 : 0.6,
                         label: effortAtEnd ? "Contracte 1 s" : "En bas · sans rebond", isEffort: effortAtEnd)
        }
        return Stage(f: 1 - ease((x - 2 * holdT - toEnd) / back), towardEnd: false, effort: effortAtEnd ? 0.45 : 1,
                     label: effortAtEnd ? returnLabel : effortLabel, isEffort: !effortAtEnd)
    }

    /// Body segments lit for each muscle.
    private static func segments(_ m: String) -> [(String, String)] {
        switch m {
        case "shoulders", "rearDelts", "biceps", "triceps": [("shoulderA", "elbowA"), ("shoulderB", "elbowB")]
        case "forearms": [("elbowA", "handA"), ("elbowB", "handB")]
        case "quads", "hamstrings", "glutes", "adductors": [("hipA", "kneeA"), ("hipB", "kneeB")]
        case "calves": [("kneeA", "ankleA"), ("kneeB", "ankleB")]
        default: [("pelvis", "neck")]
        }
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, st: Stage) {
        guard pattern.poses.count == 2 else { return }
        let p0 = pattern.poses[0], p1 = pattern.poses[1]
        let J0 = Skeleton(p0), J1 = Skeleton(p1)
        let J = Skeleton(p0.mix(p1, st.f))

        // Framing: zoom on the body (both positions), keeping the floor in view.
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        for sk in [J0, J1, Skeleton(p0.mix(p1, 0.5))] {
            for (name, p) in sk.joints {
                let r: Double = name == "head" ? Skeleton.head + 1 : 3
                let x = Double(p.x), y = Double(p.y)
                minX = min(minX, x - r); maxX = max(maxX, x + r)
                minY = min(minY, y - r); maxY = max(maxY, y + r)
            }
        }
        for pr in pattern.props where ["plate", "wheel", "db", "kb"].contains(pr.k) {
            if let at = pr.a?.at, let a = J0.joints[at], let b = J1.joints[at] {
                let r: Double = (pr.r ?? 5) + 1
                let ax = Double(a.x), ay = Double(a.y), bx = Double(b.x), by = Double(b.y)
                minX = min(minX, ax - r, bx - r); maxX = max(maxX, ax + r, bx + r)
                minY = min(minY, ay - r, by - r); maxY = max(maxY, ay + r, by + r)
            }
        }
        if pattern.floor { maxY = max(maxY, 87) }
        var w = max(maxX - minX, 56) + 12, h = max(maxY - minY, 42) + 10
        if w / h > 120.0 / 90.0 { h = w * 90 / 120 } else { w = h * 120 / 90 }
        let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
        let bx = cx - w / 2, by = cy - h / 2
        let W = Double(size.width), H = Double(size.height)
        let sd = min(W / w, H / h)
        let s = CGFloat(sd)
        let ox = (W - w * sd) / 2, oy = (H - h * sd) / 2
        func P(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + (Double(p.x) - bx) * sd, y: oy + (Double(p.y) - by) * sd) }
        func resolve(_ a: DemoPattern.Anchor, _ sk: Skeleton) -> CGPoint {
            if let at = a.at { let j = sk[at]; return CGPoint(x: j.x + a.x, y: j.y + a.y) }
            return CGPoint(x: a.x, y: a.y)
        }
        let cyan = JarvisPalette.cyan, gold = JarvisPalette.gold, orange = Color.orange
        let frame = Color(red: 0.47, green: 0.55, blue: 0.63), dim = Color(red: 0.12, green: 0.43, blue: 0.51)

        // Grid and floor
        var grid = Path()
        for x in stride(from: (bx / 10).rounded(.down) * 10, through: bx + w, by: 10) { grid.move(to: P(CGPoint(x: x, y: by))); grid.addLine(to: P(CGPoint(x: x, y: by + h))) }
        for y in stride(from: (by / 10).rounded(.down) * 10, through: by + h, by: 10) { grid.move(to: P(CGPoint(x: bx, y: y))); grid.addLine(to: P(CGPoint(x: bx + w, y: y))) }
        ctx.stroke(grid, with: .color(cyan.opacity(0.05)), lineWidth: 0.5)
        if pattern.floor {
            ctx.stroke(Path { $0.move(to: P(CGPoint(x: bx - 10, y: 84))); $0.addLine(to: P(CGPoint(x: bx + w + 10, y: 84))) }, with: .color(frame), lineWidth: s)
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
                let path = Path { $0.move(to: P(resolve(a, J))); $0.addLine(to: P(resolve(b, J))) }
                ctx.stroke(path, with: .color(pr.cable == true ? frame.opacity(0.7) : frame), style: StrokeStyle(lineWidth: max(0.5, (pr.w ?? 1.6) * s), lineCap: .round))
            default: break
            }
        }

        let animating = phase == nil

        // Ghosts: where the movement starts and where it ends.
        if animating {
            for (sk, op) in [(J0, 0.16), (J1, 0.16)] {
                var g = Path()
                for (a, b) in [("hipA", "kneeA"), ("kneeA", "ankleA"), ("pelvis", "neck"), ("shoulderA", "elbowA"), ("elbowA", "handA"),
                               ("hipB", "kneeB"), ("kneeB", "ankleB"), ("shoulderB", "elbowB"), ("elbowB", "handB")] {
                    g.move(to: P(sk[a])); g.addLine(to: P(sk[b]))
                }
                let hc = P(sk["head"]), hr = Skeleton.head * s
                g.addEllipse(in: CGRect(x: hc.x - hr, y: hc.y - hr, width: 2 * hr, height: 2 * hr))
                ctx.stroke(g, with: .color(.white.opacity(op)), style: StrokeStyle(lineWidth: 1.2 * s, lineCap: .round, dash: [2 * s, 1.5 * s]))
            }
        }

        // Path of the part that moves the most, with an arrow toward where it goes.
        if animating && pattern.effort != "hold" {
            let candidates = ["handA", "ankleA", "neck", "pelvis", "kneeA"]
            let moving = candidates.max { a, b in
                hypot(J0[a].x - J1[a].x, J0[a].y - J1[a].y) < hypot(J0[b].x - J1[b].x, J0[b].y - J1[b].y)
            } ?? "handA"
            if hypot(J0[moving].x - J1[moving].x, J0[moving].y - J1[moving].y) > 6 {
                let pts = (0...16).map { P(Skeleton(p0.mix(p1, Double($0) / 16))[moving]) }
                var trail = Path()
                trail.addLines(pts)
                let col = st.isEffort ? orange : cyan
                ctx.stroke(trail, with: .color(col.opacity(0.55)), style: StrokeStyle(lineWidth: 1.4 * s, lineCap: .round, dash: [2.5 * s, 2 * s]))
                let tip = st.towardEnd ? pts[16] : pts[0]
                let from = st.towardEnd ? pts[14] : pts[2]
                let ang = atan2(tip.y - from.y, tip.x - from.x)
                let L = 4.5 * s
                var head = Path()
                head.move(to: tip)
                head.addLine(to: CGPoint(x: tip.x - L * cos(ang - 0.5), y: tip.y - L * sin(ang - 0.5)))
                head.addLine(to: CGPoint(x: tip.x - L * cos(ang + 0.5), y: tip.y - L * sin(ang + 0.5)))
                head.closeSubpath()
                ctx.fill(head, with: .color(col))
            }
        }

        // Working muscle, lit in orange (brighter during the effort).
        if let muscle {
            ctx.drawLayer { g in
                g.addFilter(.blur(radius: 2.5 * s))
                for (a, b) in Self.segments(muscle) {
                    let path = Path { $0.move(to: P(J[a])); $0.addLine(to: P(J[b])) }
                    g.stroke(path, with: .color(orange.opacity(0.25 + 0.6 * st.effort)), style: StrokeStyle(lineWidth: 7 * s, lineCap: .round))
                }
            }
        }

        // Body, with a glow
        let lit = Set((muscle.map(Self.segments) ?? []).map { $0.0 + $0.1 })
        ctx.drawLayer { g in
            g.addFilter(.shadow(color: cyan.opacity(0.7), radius: 3 * s))
            var c = g
            func seg(_ a: String, _ b: String, _ color: Color, _ w: Double) {
                let col = lit.contains(a + b) ? Color(red: 1, green: 0.75 + 0.15 * (1 - st.effort), blue: 0.45) : color
                let path = Path { $0.move(to: P(J[a])); $0.addLine(to: P(J[b])) }
                c.stroke(path, with: .color(col), style: StrokeStyle(lineWidth: w * s, lineCap: .round))
            }
            for (side, color) in [("B", dim), ("A", cyan)] {
                seg("hip" + side, "knee" + side, color, 2.6)
                seg("knee" + side, "ankle" + side, color, 2.4)
                seg("ankle" + side, "foot" + side, color, 2)
                if side == "B" { seg("shoulderB", "elbowB", color, 2.2); seg("elbowB", "handB", color, 2) }
            }
            seg("pelvis", "neck", cyan, 3.2)
            if p0.sw > 0 { seg("shoulderA", "shoulderB", cyan, 2.6) }
            if p0.hw > 0 { seg("hipA", "hipB", cyan, 2.6) }
            seg("shoulderA", "elbowA", cyan, 2.4)
            seg("elbowA", "handA", cyan, 2.2)
            let hc = P(J["head"]), r = Skeleton.head * s
            c.stroke(Path(ellipseIn: CGRect(x: hc.x - r, y: hc.y - r, width: 2 * r, height: 2 * r)), with: .color(cyan), lineWidth: 2.2 * s)
        }

        // Equipment held / in front
        for pr in pattern.props {
            guard let a = pr.a else { continue }
            let p = P(resolve(a, J))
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
                let q = P(resolve(b, J)), e = (pr.r ?? 10) * s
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

