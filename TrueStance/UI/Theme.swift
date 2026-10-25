import SwiftUI

enum Theme {
    static let bg = Color(red: 0.055, green: 0.067, blue: 0.086)
    static let card = Color(red: 0.102, green: 0.122, blue: 0.149)
    static let cardRaised = Color(red: 0.145, green: 0.169, blue: 0.204)
    static let stroke = Color.white.opacity(0.08)
    static let green = Color(red: 0.204, green: 0.780, blue: 0.349)
    static let amber = Color(red: 1.0, green: 0.690, blue: 0.125)
    static let red = Color(red: 1.0, green: 0.271, blue: 0.227)
    static let muted = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.35)

    static let metal = LinearGradient(
        colors: [Color(white: 0.78), Color(white: 0.52), Color(white: 0.70)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static func color(_ s: SpecStatus?) -> Color {
        switch s {
        case .good?: green
        case .marginal?: amber
        case .bad?: red
        case nil: Color(white: 0.82)
        }
    }

    static func color(_ t: Guidance.Tone) -> Color {
        switch t {
        case .info: Color.white
        case .ok: green
        case .warn: amber
        }
    }
}

struct CardBackground: ViewModifier {
    var highlight: Color?

    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(highlight ?? Theme.stroke, lineWidth: highlight == nil ? 1 : 1.5)
            )
    }
}

extension View {
    func card(highlight: Color? = nil) -> some View { modifier(CardBackground(highlight: highlight)) }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Theme.green
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isEnabled ? Color.black : Theme.faint)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isEnabled ? color : Theme.cardRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct StatusChip: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: Capsule())
    }
}

struct LevelMark: View {
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(Theme.card)
            VStack(spacing: size * 0.06) {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.05).fill(Theme.metal)
                        .frame(width: size * 0.66, height: size * 0.16)
                    RoundedRectangle(cornerRadius: size * 0.04).fill(Theme.green)
                        .frame(width: size * 0.32, height: size * 0.09)
                }
                RoundedRectangle(cornerRadius: size * 0.03).fill(Theme.metal)
                    .frame(width: size * 0.12, height: size * 0.36)
                Triangle().fill(Theme.metal)
                    .frame(width: size * 0.16, height: size * 0.1)
            }
        }
        .frame(width: size, height: size)
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

func signed(_ x: Double, _ digits: Int = 2) -> String {
    let s = fmt(x, digits)
    return x >= 0 && !s.hasPrefix("-") ? "+" + s : s
}
