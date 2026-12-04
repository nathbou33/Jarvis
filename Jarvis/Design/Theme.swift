import SwiftUI
import UIKit

// Jarvis design system: deep black, frosted glass panels, arc-reactor cyan, armor gold & red.

extension View {
    /// Wide futuristic display type (SF Pro Expanded).
    func hud(_ size: CGFloat, _ weight: Font.Weight = .bold) -> some View {
        font(.system(size: size, weight: weight)).fontWidth(.expanded)
    }

    /// Numbers that don't jump while they change.
    func mono(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> some View {
        font(.system(size: size, weight: weight, design: .rounded)).monospacedDigit()
    }

    func glow(_ color: Color = JarvisPalette.cyan, radius: CGFloat = 10) -> some View {
        shadow(color: color.opacity(0.55), radius: radius)
    }

    func glass(cornerRadius: CGFloat = 22, tint: Color = JarvisPalette.cyan) -> some View {
        modifier(GlassPanel(cornerRadius: cornerRadius, tint: tint))
    }
}

struct GlassPanel: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
                    .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(JarvisPalette.panel.opacity(0.55)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.08), .white.opacity(0.06)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
    }
}

/// Padded glass card.
struct Card<Content: View>: View {
    var tint: Color = JarvisPalette.cyan
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glass(tint: tint)
    }
}

/// Small HUD caption above a value or section.
struct HUDLabel: View {
    let text: String
    var color: Color = JarvisPalette.cyan.opacity(0.8)
    init(_ text: String, color: Color = JarvisPalette.cyan.opacity(0.8)) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .fontWidth(.expanded)
            .kerning(1.2)
            .foregroundStyle(color)
    }
}

/// Screen background: black, a faint grid and a cold glow from the top.
struct JarvisBackground: View {
    var body: some View {
        ZStack {
            JarvisPalette.ink
            RadialGradient(colors: [JarvisPalette.blue.opacity(0.35), .clear], center: .top, startRadius: 0, endRadius: 520)
            RadialGradient(colors: [JarvisPalette.cyan.opacity(0.10), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 420)
            Canvas { ctx, size in
                let step: CGFloat = 28
                var p = Path()
                var x: CGFloat = 0
                while x <= size.width { p.move(to: .init(x: x, y: 0)); p.addLine(to: .init(x: x, y: size.height)); x += step }
                var y: CGFloat = 0
                while y <= size.height { p.move(to: .init(x: 0, y: y)); p.addLine(to: .init(x: size.width, y: y)); y += step }
                ctx.stroke(p, with: .color(JarvisPalette.cyan.opacity(0.035)), lineWidth: 0.5)
            }
        }
        .ignoresSafeArea()
    }
}

struct NeonButtonStyle: ButtonStyle {
    var color: Color = JarvisPalette.cyan
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .fontWidth(.expanded)
            .foregroundStyle(filled ? Color.black : color)
            .padding(.vertical, 15)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .background {
                Capsule().fill(filled ? AnyShapeStyle(LinearGradient(colors: [color, color.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                                      : AnyShapeStyle(color.opacity(0.10)))
            }
            .overlay(Capsule().strokeBorder(color.opacity(filled ? 0 : 0.6), lineWidth: 1))
            .shadow(color: color.opacity(filled ? 0.45 : 0), radius: 14)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == NeonButtonStyle {
    static var neon: NeonButtonStyle { NeonButtonStyle() }
    static func neon(_ color: Color, filled: Bool = true) -> NeonButtonStyle { NeonButtonStyle(color: color, filled: filled) }
}

/// Big number with a caption.
struct StatTile: View {
    let value: String
    let label: String
    var color: Color = JarvisPalette.cyan

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).mono(24, .bold).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.footnote).foregroundStyle(color.opacity(0.85))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(cornerRadius: 18, tint: color)
    }
}

/// The arc reactor: week progress as a glowing ring with one segment per planned session.
struct ArcReactor: View {
    let done: Int
    let target: Int
    var size: CGFloat = 230
    @State private var spin = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let progress = target > 0 ? min(1, Double(done) / Double(target)) : 0
        ZStack {
            // Outer rotating dashed ring
            Circle()
                .stroke(JarvisPalette.cyan.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [2, 7]))
                .rotationEffect(.degrees(spin ? 360 : 0))
                .animation(reduceMotion ? nil : .linear(duration: 40).repeatForever(autoreverses: false), value: spin)
            Circle()
                .trim(from: 0.05, to: 0.45)
                .stroke(JarvisPalette.cyan.opacity(0.5), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .padding(10)
                .rotationEffect(.degrees(spin ? -360 : 0))
                .animation(reduceMotion ? nil : .linear(duration: 25).repeatForever(autoreverses: false), value: spin)
            // Session segments
            ForEach(0..<max(target, 1), id: \.self) { i in
                let gap = 0.025
                let from = Double(i) / Double(max(target, 1)) + gap
                let to = Double(i + 1) / Double(max(target, 1)) - gap
                Circle()
                    .trim(from: from, to: to)
                    .stroke(i < done ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.12), style: StrokeStyle(lineWidth: 16, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
                    .padding(28)
                    .shadow(color: i < done ? JarvisPalette.cyan.opacity(0.9) : .clear, radius: 12)
            }
            // Core
            Circle()
                .fill(RadialGradient(colors: [JarvisPalette.cyan.opacity(0.55 * max(0.3, progress)), JarvisPalette.blue.opacity(0.15), .clear],
                                     center: .center, startRadius: 2, endRadius: size * 0.33))
                .padding(52)
            Circle().stroke(JarvisPalette.cyan.opacity(0.25), lineWidth: 1).padding(58)
            VStack(spacing: 2) {
                Text("\(done)/\(target)").mono(size * 0.17, .bold).foregroundStyle(.white).glow()
                Text("cette semaine").font(.caption).foregroundStyle(JarvisPalette.cyan.opacity(0.85))
            }
        }
        .frame(width: size, height: size)
        .onAppear { spin = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) séances sur \(target) cette semaine")
    }
}

/// Loaded barbell, one side, with real plate colours.
struct PlateBar: View {
    let weight: Double

    private func color(_ i: Int) -> Color {
        [JarvisPalette.red, Color(red: 0.15, green: 0.4, blue: 1), JarvisPalette.gold, JarvisPalette.green, .white, JarvisPalette.red, Color(white: 0.7)][i]
    }

    var body: some View {
        let load = Strength.platesPerSide(total: weight)
        HStack(spacing: 12) {
            HStack(spacing: 2) {
                Capsule().fill(Color(white: 0.55)).frame(width: 26, height: 6)
                RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.45)).frame(width: 6, height: 26)
                ForEach(Array(load.plates.enumerated()), id: \.offset) { _, p in
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(LinearGradient(colors: [color(p.colorIndex), color(p.colorIndex).opacity(0.7)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: p.kg >= 10 ? 9 : 7, height: CGFloat(p.kg >= 15 ? 44 : p.kg >= 10 ? 38 : p.kg >= 5 ? 30 : 22))
                }
                Capsule().fill(Color(white: 0.6)).frame(width: 24, height: 6)
            }
            .frame(height: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text("Par côté").font(.caption2).foregroundStyle(.secondary)
                Text(load.plates.isEmpty ? "Barre seule (20 kg)" : load.plates.map { Fmt.kg($0.kg, unit: false) }.joined(separator: " + "))
                    .mono(13).foregroundStyle(.white)
                if load.rest > 0 {
                    Text("+\(Fmt.kg(load.rest)) impossible en disques").font(.caption2).foregroundStyle(JarvisPalette.gold)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

enum Haptic {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
