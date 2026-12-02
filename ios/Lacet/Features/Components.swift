import SwiftUI

// MARK: - Mise en page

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

/// Bloc à fond gris arrondi.
struct Card<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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

// MARK: - Boutons

struct Chip: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Color(uiColor: .tertiarySystemBackground), in: Capsule())
                .overlay(Capsule().stroke(Color(uiColor: .separator), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

/// Raccourci de valeur (« 10 km », « 45 min »).
struct PresetChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .padding(.horizontal, 14)
                .frame(height: 34)
                .foregroundStyle(isSelected ? Color.white : Theme.accent)
                .background(isSelected ? Theme.accent : Theme.accent.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Bouton rond « − » / « + » ; maintenir le doigt répète l'action.
struct StepButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 46, height: 46)
                .background(Theme.accent.opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}

struct MapButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Messages

struct BannerView: View {
    let banner: Banner

    var body: some View {
        Label(banner.text, systemImage: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(banner.isError ? Color.white : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                if banner.isError {
                    Capsule().fill(Color.red.gradient)
                } else {
                    Capsule().fill(.regularMaterial)
                }
            }
            .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
    }
}

// MARK: - Marque

/// Logo de l'app (nœud de lacet) et nom.
struct BrandPill: View {
    var body: some View {
        HStack(spacing: 8) {
            Image("Logo")
                .resizable()
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text("Lacet").font(.headline.weight(.heavy))
        }
        .padding(.leading, 8)
        .padding(.trailing, 16)
        .frame(height: 44)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
    }
}

// MARK: - Forme d'un tracé

/// Silhouette d'un tracé, sans carte (vignettes de la liste des activités).
struct RouteShape: Shape {
    let coords: [Coordinate]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard coords.count > 1, let b = Geo.bounds(coords) else { return path }
        let midLat = (b.southWest.lat + b.northEast.lat) / 2 * .pi / 180
        let w = max((b.northEast.lng - b.southWest.lng) * cos(midLat), 1e-9)
        let h = max(b.northEast.lat - b.southWest.lat, 1e-9)
        let scale = min(rect.width / w, rect.height / h)
        let ox = rect.midX - w * scale / 2
        let oy = rect.midY + h * scale / 2
        let step = max(1, coords.count / 200)
        for (i, c) in coords.enumerated() where i % step == 0 || i == coords.count - 1 {
            let p = CGPoint(x: ox + (c.lng - b.southWest.lng) * cos(midLat) * scale,
                            y: oy - (c.lat - b.southWest.lat) * scale)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        return path
    }
}

struct RouteThumbnail: View {
    let coords: [Coordinate]
    var size: CGFloat = 56

    var body: some View {
        RouteShape(coords: coords)
            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .padding(9)
            .frame(width: size, height: size)
            .background(Theme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Formats

extension Activity {
    /// « 5:12 /km » ou « 24,3 km/h ».
    var paceText: String {
        sport.usesPace ? "\(Format.pace(1000 / max(averageSpeed, 0.01))) /km" : "\(Format.speed(averageSpeed * 3.6)) km/h"
    }

    var dateText: String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(Locale(identifier: "fr_FR")))
    }

    var shortDateText: String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "fr_FR")))
    }
}

enum Feeling {
    static let emojis = ["😫", "😓", "🙂", "😊", "🤩"]
    static let labels = ["Très dur", "Dur", "Correct", "Bien", "Excellent"]
}
