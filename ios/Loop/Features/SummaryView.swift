import SwiftUI

/// Étape 4 : le bilan de l'activité, avec records et badges gagnés.
struct SummaryView: View {
    @Environment(AppModel.self) private var model
    @State private var sharing = false

    var body: some View {
        if let a = model.summary {
            VStack(alignment: .leading, spacing: 14) {
                HeaderBar(title: a.name, subtitle: "\(a.sport.emoji) \(a.dateText)", backSymbol: "xmark", back: { model.closeSummary() }) {
                    EmptyView()
                }

                if !model.summaryRecords.isEmpty || !model.summaryBadges.isEmpty {
                    CelebrationCard(records: model.summaryRecords, badges: model.summaryBadges)
                }

                if let workout = model.summaryWorkout {
                    Label(model.training != nil ? "Séance du plan validée : \(workout)" : "Séance faite : \(workout)",
                          systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.green)
                }

                if let fresh = model.summaryNewStreets {
                    Label("\(Format.distance(fresh, digits: 1)) de rues jamais empruntées", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }

                ActivityStatsGrid(activity: a)

                if !a.splits.isEmpty {
                    SplitsView(activity: a)
                }

                HStack(spacing: 8) {
                    Button {
                        sharing = true
                    } label: {
                        Label("Partager", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)

                    Button {
                        model.openDetail(a.id)
                    } label: {
                        Label("Fiche", systemImage: "doc.text.magnifyingglass")
                            .font(.headline)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
            .sheet(isPresented: $sharing) {
                ShareSheet(activity: a)
            }
        }
    }
}

/// Records battus et badges gagnés pendant la sortie.
struct CelebrationCard: View {
    let records: [RecordImprovement]
    let badges: [Badge]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(records) { r in
                HStack(spacing: 10) {
                    Image(systemName: r.previous == nil ? "star.fill" : "trophy.fill")
                        .font(.title3)
                        .foregroundStyle(r.previous == nil ? Color.yellow : Color.orange)
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.previous == nil ? "Premier temps sur \(r.label)" : "Record sur \(r.label) !")
                            .font(.subheadline.weight(.bold))
                        Text(detail(r)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
            if !badges.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(badges) { b in
                            VStack(spacing: 4) {
                                BadgeMedal(badge: b, size: 54)
                                Text(b.title).font(.caption2.weight(.semibold)).lineLimit(1)
                            }
                            .frame(width: 76)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.orange.opacity(0.16), Theme.accent.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    private func detail(_ r: RecordImprovement) -> String {
        guard let old = r.previous else { return Format.clock(r.seconds) }
        return "\(Format.clock(r.seconds)) · \(Format.gap(old - r.seconds)) de mieux"
    }
}

struct ActivityStatsGrid: View {
    let activity: Activity

    var body: some View {
        let a = activity
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            StatTile(value: Format.decimal(a.distance / 1000, 2), label: "km")
            StatTile(value: Format.clock(a.duration), label: "durée")
            StatTile(value: a.sport.usesPace ? Format.pace(1000 / max(a.averageSpeed, 0.01)) : Format.speed(a.averageSpeed * 3.6),
                     label: a.sport.usesPace ? "allure moy. /km" : "km/h moy.")
            StatTile(value: Format.gap(a.delta), label: a.delta > 0 ? "de retard sur l’objectif" : "d’avance sur l’objectif",
                     tint: a.delta > 0 ? Color.orange : Color.green)
            if let gain = a.elevationGain, gain > 0 {
                StatTile(value: "\(Int(gain)) m", label: "dénivelé positif")
            }
            if let feeling = a.feeling, (1...5).contains(feeling) {
                StatTile(value: Feeling.emojis[feeling - 1], label: Feeling.labels[feeling - 1])
            }
        }
    }
}

struct SplitsView: View {
    let activity: Activity

    var body: some View {
        let fastest = activity.splits.min() ?? 1
        let target = activity.splitKm * 1000 / (activity.targetSpeedKmh / 3.6)
        VStack(spacing: 6) {
            ForEach(Array(activity.splits.enumerated()), id: \.offset) { index, seconds in
                HStack(spacing: 10) {
                    Text("km \(Format.decimal(Double(index + 1) * activity.splitKm, 0))")
                        .font(.footnote.monospacedDigit())
                        .frame(width: 52, alignment: .leading)
                    GeometryReader { geo in
                        Capsule()
                            .fill(seconds > target ? Color(uiColor: .systemGray3) : Theme.accent)
                            .frame(width: max(14, geo.size.width * fastest / seconds), height: 8)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(height: 14)
                    Text(activity.sport.usesPace
                         ? Format.pace(seconds / activity.splitKm)
                         : "\(Format.speed(activity.splitKm / (seconds / 3600))) km/h")
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .frame(width: 64, alignment: .trailing)
                }
            }
        }
    }
}

/// Médaille d'un badge : colorée si gagnée, grise avec sa progression sinon.
struct BadgeMedal: View {
    let badge: Badge
    var size: CGFloat = 60

    var body: some View {
        ZStack {
            Circle()
                .fill(badge.isUnlocked
                      ? AnyShapeStyle(LinearGradient(colors: [Color.orange, Theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                      : AnyShapeStyle(Color(uiColor: .tertiarySystemFill)))
            if !badge.isUnlocked {
                Circle()
                    .trim(from: 0, to: badge.progress)
                    .stroke(Theme.accent.opacity(0.7), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(2)
            }
            Image(systemName: badge.symbol)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(badge.isUnlocked ? Color.white : Color.secondary)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.title), \(badge.isUnlocked ? "débloqué" : badge.progressText)")
    }
}
