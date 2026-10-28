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

/// Front view of a low, wide sports car.
struct SportsCarFront: View {
    var color: Color = Theme.green

    var body: some View {
        ZStack {
            SportsCarBody().fill(color, style: FillStyle(eoFill: true))
            SportsCarWheels().fill(color)
        }
        .aspectRatio(100.0 / 60.0, contentMode: .fit)
    }
}

private struct SportsCarBody: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 100, sy = r.height / 60
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * sx, y: r.minY + y * sy)
        }
        var path = Path()
        // Body: low nose, wide fenders, short sloped cabin.
        path.move(to: p(5, 46))
        path.addLine(to: p(5, 38))
        path.addQuadCurve(to: p(16, 30), control: p(6, 31))
        path.addLine(to: p(30, 26))
        path.addLine(to: p(36, 11))
        path.addQuadCurve(to: p(64, 11), control: p(50, 7))
        path.addLine(to: p(70, 26))
        path.addLine(to: p(84, 30))
        path.addQuadCurve(to: p(95, 38), control: p(94, 31))
        path.addLine(to: p(95, 46))
        path.closeSubpath()
        // Windshield.
        path.move(to: p(39, 15))
        path.addQuadCurve(to: p(61, 15), control: p(50, 12.5))
        path.addLine(to: p(66, 25))
        path.addLine(to: p(34, 25))
        path.closeSubpath()
        // Headlights.
        path.move(to: p(11, 36))
        path.addLine(to: p(30, 32))
        path.addLine(to: p(28, 38))
        path.addLine(to: p(11, 40))
        path.closeSubpath()
        path.move(to: p(89, 36))
        path.addLine(to: p(70, 32))
        path.addLine(to: p(72, 38))
        path.addLine(to: p(89, 40))
        path.closeSubpath()
        // Air intake.
        path.addRoundedRect(in: CGRect(x: r.minX + 36 * sx, y: r.minY + 38 * sy,
                                       width: 28 * sx, height: 5 * sy),
                            cornerSize: CGSize(width: 2 * sx, height: 2 * sy))
        return path
    }
}

private struct SportsCarWheels: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 100, sy = r.height / 60
        var path = Path()
        for x in [8.0, 80.0] {
            path.addRoundedRect(in: CGRect(x: r.minX + x * sx, y: r.minY + 42 * sy,
                                           width: 12 * sx, height: 16 * sy),
                                cornerSize: CGSize(width: 3 * sx, height: 3 * sy))
        }
        return path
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
