import SwiftUI
import SwiftData

extension StrengthRank.Tier {
    var color: Color {
        switch self {
        case .bronze: Color(red: 0.85, green: 0.55, blue: 0.3)
        case .silver: Color(red: 0.8, green: 0.85, blue: 0.9)
        case .gold: JarvisPalette.gold
        case .platinum: JarvisPalette.cyan
        case .diamond: Color(red: 0.6, green: 0.7, blue: 1)
        case .titan: JarvisPalette.red
        }
    }
}

/// Shield with the rank number (I to VI); grey with "?" when not ranked yet.
struct RankBadge: View {
    let tier: StrengthRank.Tier?
    var size: CGFloat = 54

    var body: some View {
        ZStack {
            Image(systemName: "shield.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(tier?.color ?? Color.white.opacity(0.15))
            Text(tier?.roman ?? "?")
                .font(.system(size: size * 0.3, weight: .heavy, design: .rounded))
                .foregroundStyle(tier == nil ? Color.white : Color.black.opacity(0.75))
                .offset(y: -size * 0.03)
        }
        .frame(width: size, height: size)
        .glow(tier?.color ?? .clear, radius: 8)
        .accessibilityLabel(tier.map { "Rang \($0.name)" } ?? "Pas encore classé")
    }
}

/// Home screen summary, opens the detail.
struct StrengthRankCard: View {
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @Query(sort: \BodyEntry.date, order: .reverse) private var bodyEntries: [BodyEntry]
    @AppStorage(StrengthRank.femaleKey) private var female = false

    var body: some View {
        let bodyWeight = bodyEntries.first { $0.weight != nil }?.weight
        let result = StrengthRank.compute(sessions: sessions, records: records, bodyWeight: bodyWeight ?? 0, female: female)
        let tier = result.tier
        return NavigationLink {
            StrengthRankView()
        } label: {
            HStack(spacing: 14) {
                RankBadge(tier: tier)
                VStack(alignment: .leading, spacing: 4) {
                    HUDLabel(tier.map { "Rang de force · \($0.name)" } ?? "Rang de force", color: tier?.color ?? JarvisPalette.cyan)
                    if let tier {
                        Text("\(tier.meaning) · \(result.measured.count)/\(result.areas.count) muscles classés\(result.isProvisional ? " (provisoire)" : "")")
                            .font(.caption).foregroundStyle(.secondary)
                        ProgressView(value: result.progress).tint(tier.color)
                    } else {
                        Text(bodyWeight == nil ? "Ajoute ton poids de corps pour le découvrir." : "Valide des séries pour obtenir ton rang.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .glass(cornerRadius: 22, tint: tier?.color ?? JarvisPalette.cyan)
        }
        .buttonStyle(.plain)
    }
}

/// Rank muscle by muscle, with what to lift to reach the next one.
struct StrengthRankView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @Query(sort: \BodyEntry.date, order: .reverse) private var bodyEntries: [BodyEntry]
    @AppStorage(StrengthRank.femaleKey) private var female = false
    @State private var askWeight = false
    @State private var weightText = ""

    var body: some View {
        let bodyWeight = bodyEntries.first { $0.weight != nil }?.weight
        let result = StrengthRank.compute(sessions: sessions, records: records, bodyWeight: bodyWeight ?? 0, female: female)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header(result, hasWeight: bodyWeight != nil)
                settings(bodyWeight)
                if let bodyWeight {
                    SectionTitle(title: "Muscle par muscle")
                    ForEach(result.areas) { areaCard($0, bodyWeight: bodyWeight) }
                }
                ladder(result.tier)
                Text("Le rang compare ton 1RM estimé (sur les 6 derniers mois) à ton poids de corps. Les repères sont indicatifs : les machines n'affichent pas les mêmes charges d'une marque à l'autre. Le niveau et l'XP, eux, récompensent ta régularité.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(JarvisBackground())
        .navigationTitle("Rang de force")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Ton poids de corps", isPresented: $askWeight) {
            TextField("Poids en kg", text: $weightText).keyboardType(.decimalPad)
            Button("Enregistrer") {
                if let w = Num.double(weightText), w >= 30, w <= 300 {
                    context.insert(BodyEntry(weight: w))
                    try? context.save()
                }
            }
            Button("Annuler", role: .cancel) {}
        }
    }

    private func header(_ result: StrengthRank.Result, hasWeight: Bool) -> some View {
        let tier = result.tier
        return VStack(spacing: 10) {
            RankBadge(tier: tier, size: 140)
            Text(tier?.name.uppercased() ?? "PAS ENCORE CLASSÉ").hud(26, .heavy).foregroundStyle(tier?.color ?? .white)
            if let tier {
                Text("\(tier.meaning)\(result.isProvisional ? " · provisoire (classe au moins 3 muscles)" : "")")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                ProgressView(value: result.progress).tint(tier.color).padding(.horizontal, 40)
                if let next = tier.next {
                    Text("\(Int(result.progress * 100)) % vers \(next.name)").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(hasWeight ? "Valide des séries : ton rang apparaît tout seul." : "Il faut ton poids de corps pour calculer le rang.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func settings(_ bodyWeight: Double?) -> some View {
        Card {
            HStack {
                Text("Poids de corps").foregroundStyle(.white)
                Spacer()
                if let bodyWeight { Text(Fmt.kg(bodyWeight)).mono(17, .bold).foregroundStyle(.white) }
                Button(bodyWeight == nil ? "Ajouter" : "Modifier") {
                    weightText = bodyWeight.map { Num.text($0) } ?? ""
                    askWeight = true
                }
                .buttonStyle(.bordered).tint(JarvisPalette.cyan)
            }
            Picker("Barème", selection: $female) {
                Text("Barème hommes").tag(false)
                Text("Barème femmes").tag(true)
            }
            .pickerStyle(.segmented)
        }
    }

    private func areaCard(_ r: StrengthRank.AreaResult, bodyWeight: Double) -> some View {
        let tier = r.tier
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                RankBadge(tier: tier, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.area.label).font(.headline).foregroundStyle(.white)
                    Text(tier.map { "\($0.name) · \($0.meaning)" } ?? "Pas encore classé")
                        .font(.caption.weight(.semibold)).foregroundStyle(tier?.color ?? .secondary)
                }
                Spacer()
            }
            if let tier, let id = r.exerciseID, let def = ExerciseLibrary.def(id), let oneRM = r.oneRM {
                ProgressView(value: r.progress).tint(tier.color)
                Text("\(def.name) : ton max sur 1 rép est estimé à \(StrengthRank.describe(oneRM: oneRM, def: def, bodyWeight: bodyWeight))")
                    .font(.caption).foregroundStyle(.secondary)
                if let next = tier.next, let target = r.nextOneRM {
                    Text("Pour passer \(next.name) : \(StrengthRank.goal(oneRM: target, def: def, bodyWeight: bodyWeight))")
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.caption.weight(.semibold)).foregroundStyle(next.color)
                } else {
                    Text("Rang maximum atteint !").font(.caption.weight(.semibold)).foregroundStyle(tier.color)
                }
            } else {
                Text("Fais une série de : \(r.area.examples).").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(cornerRadius: 18, tint: tier?.color ?? .white.opacity(0.3))
    }

    private func ladder(_ current: StrengthRank.Tier?) -> some View {
        Card {
            HUDLabel("Les 6 rangs")
            ForEach(StrengthRank.Tier.allCases, id: \.rawValue) { t in
                HStack(spacing: 12) {
                    RankBadge(tier: t, size: 28)
                    Text(t.name).font(.subheadline.weight(.bold)).foregroundStyle(t.color)
                    Text(t.meaning).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if t == current { Text("Toi").font(.caption.weight(.heavy)).foregroundStyle(.white) }
                }
            }
        }
    }
}
