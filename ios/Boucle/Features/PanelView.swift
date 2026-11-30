import SwiftUI

/// Contenu du panneau du bas, selon l'étape.
struct PanelView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollView {
                Group {
                    switch model.phase {
                    case .plan: PlannerView()
                    case .results: ResultsView()
                    case .live: LiveView()
                    case .summary: SummaryView()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 24)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
            .animation(.spring(duration: 0.4), value: model.phase)
        }
        .sheet(isPresented: $model.showLibrary) {
            LibraryView()
                .presentationDetents([.medium, .large])
        }
        .alert("Activité en cours", isPresented: Binding(
            get: { model.pendingResume != nil && model.phase == .plan },
            set: { if !$0 && model.pendingResume != nil { model.discardPending() } }
        )) {
            Button("Reprendre") { model.resumePending() }
            Button("Abandonner", role: .destructive) { model.discardPending() }
        } message: {
            Text("Une activité n’a pas été terminée. Veux-tu la reprendre ?")
        }
    }
}

// MARK: - Éléments communs

struct SectionLabel: View {
    let title: String
    var help: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            if let help {
                Text(help).font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.top, 4)
    }
}

struct StatTile: View {
    let value: String
    let label: String
    var tint: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint ?? .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct HeaderBar<Trailing: View>: View {
    let title: String
    let subtitle: String
    let backSymbol: String
    let back: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Button(action: back) {
                Image(systemName: backSymbol)
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36)
                    .background(Color(uiColor: .secondarySystemBackground), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(backSymbol == "xmark" ? "Fermer" : "Retour")
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).lineLimit(1)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}
