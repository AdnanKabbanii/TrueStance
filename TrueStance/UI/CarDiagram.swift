import SwiftUI

struct CarDiagram: View {
    var current: WheelPosition?
    var completed: Set<WheelPosition> = []
    var result: AlignmentResult?
    var statuses: [WheelPosition: SpecStatus] = [:]
    var from: WheelPosition? = nil
    var repeatCurrent = false
    var walking = false
    var walkProgress: Double? = nil
    var toeExaggeration = 12.0

    @State private var pulse = false
    @State private var dashPhase: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let bodyW = w * 0.5
            let bodyH = h * 0.86
            let wheelW = w * 0.13
            let wheelH = h * 0.2
            let xOff = bodyW / 2
            let yOff = bodyH * 0.31

            ZStack {
                carBody(width: bodyW, height: bodyH)

                if result != nil {
                    Rectangle()
                        .fill(Theme.green.opacity(0.35))
                        .frame(width: 1.5, height: h * 0.96)
                }

                if let from, let to = current, from != to {
                    walkPath(WalkCurve(from: from, to: to, w: w, h: h, xOff: xOff, yOff: yOff))
                        .transition(.opacity)
                }

                ForEach(WheelPosition.allCases) { p in
                    wheel(p, width: wheelW, height: wheelH)
                        .offset(x: p.isLeft ? -xOff : xOff, y: p.isFront ? -yOff : yOff)
                }

                if walking, let from, let to = current, from != to {
                    walker(WalkCurve(from: from, to: to, w: w, h: h, xOff: xOff, yOff: yOff), size: wheelW * 1.15)
                        .transition(.scale.combined(with: .opacity))
                }

                if repeatCurrent, let to = current {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: wheelW * 0.8))
                        .foregroundStyle(.black, Theme.green)
                        .offset(x: (to.isLeft ? -xOff : xOff) + (to.isLeft ? -wheelW : wheelW),
                                y: (to.isFront ? -yOff : yOff) - wheelH * 0.55)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: w, height: h)
        }
        .aspectRatio(0.62, contentMode: .fit)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
            withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { dashPhase = -18 }
        }
    }

    private func walkPath(_ c: WalkCurve) -> some View {
        let progress = CGFloat(walkProgress ?? 0)
        let tip = c.point(0.9)
        let dir = c.tangent(0.9)
        return ZStack {
            c.path
                .stroke(Theme.green.opacity(0.45), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [6, 12], dashPhase: dashPhase))
            c.path
                .trim(from: 0, to: walking ? progress : 0)
                .stroke(Theme.green, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .shadow(color: Theme.green.opacity(0.6), radius: 6)
                .animation(.easeOut(duration: 0.4), value: progress)
            Triangle()
                .fill(Theme.green)
                .frame(width: 12, height: 10)
                .rotationEffect(.radians(Double(atan2(dir.y, dir.x)) - Double.pi / 2))
                .position(tip)
                .opacity(walking ? 1 : 0.5)
        }
        .frame(width: c.w, height: c.h)
    }

    @ViewBuilder
    private func walker(_ c: WalkCurve, size: CGFloat) -> some View {
        if let p = walkProgress {
            walkerBadge(c, t: min(0.92, max(0.04, p)), size: size)
                .animation(.easeOut(duration: 0.45), value: p)
        } else {
            TimelineView(.animation) { ctx in
                let cycle = 2.6
                let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle) / cycle
                walkerBadge(c, t: 0.04 + 0.88 * t, size: size)
            }
        }
    }

    private func walkerBadge(_ c: WalkCurve, t: Double, size: CGFloat) -> some View {
        let pt = c.point(t)
        let facingLeft = c.tangent(t).x < -0.01
        return ZStack {
            Circle()
                .fill(Theme.green)
                .shadow(color: Theme.green.opacity(0.7), radius: 8)
            Image(systemName: "figure.walk")
                .font(.system(size: size * 0.55, weight: .bold))
                .foregroundStyle(.black)
                .scaleEffect(x: facingLeft ? -1 : 1, y: 1)
        }
        .frame(width: size, height: size)
        .position(pt)
        .frame(width: c.w, height: c.h)
    }

    private func carBody(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.32, style: .continuous)
                .fill(LinearGradient(colors: [Theme.cardRaised, Theme.card], startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: width * 0.32, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
            RoundedRectangle(cornerRadius: width * 0.18, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .frame(width: width * 0.72, height: height * 0.42)
                .offset(y: height * 0.02)
            Image(systemName: "chevron.up")
                .font(.system(size: width * 0.14, weight: .semibold))
                .foregroundStyle(Theme.faint)
                .offset(y: -height * 0.42)
        }
        .frame(width: width, height: height)
    }

    private func wheel(_ p: WheelPosition, width: CGFloat, height: CGFloat) -> some View {
        let isCurrent = p == current
        let done = completed.contains(p)
        let color: Color = {
            if let r = result {
                return Theme.color(statuses[p] ?? r.wheelStatus(p))
            }
            if done { return Theme.green }
            if isCurrent { return .white }
            return Color(white: 0.28)
        }()
        let toe = result?.wheel(p).toeDeg ?? 0
        let angle = (p.isLeft ? toe : -toe) * toeExaggeration

        return ZStack {
            if isCurrent {
                RoundedRectangle(cornerRadius: width * 0.4, style: .continuous)
                    .stroke(Theme.green, lineWidth: 3)
                    .frame(width: width * 1.8, height: height * 1.35)
                    .scaleEffect(pulse ? 1.08 : 0.92)
                    .opacity(pulse ? 0.25 : 0.9)
            }
            RoundedRectangle(cornerRadius: width * 0.3, style: .continuous)
                .fill(color)
                .frame(width: width, height: height)
                .overlay(
                    VStack(spacing: height * 0.1) {
                        ForEach(0..<4, id: \.self) { _ in
                            Capsule().fill(Color.black.opacity(0.25)).frame(width: width * 0.6, height: 2)
                        }
                    }
                )
                .shadow(color: isCurrent ? Theme.green.opacity(0.7) : .clear, radius: 10)
                .rotationEffect(.degrees(angle))
            if done && result == nil {
                Image(systemName: "checkmark")
                    .font(.system(size: width * 0.45, weight: .heavy))
                    .foregroundStyle(.black)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.6), value: done)
        .animation(.spring(response: 0.8, dampingFraction: 0.55), value: angle)
    }
}

struct WalkCurve {
    let a: CGPoint
    let b: CGPoint
    let control: CGPoint
    let w: CGFloat
    let h: CGFloat

    init(from: WheelPosition, to: WheelPosition, w: CGFloat, h: CGFloat, xOff: CGFloat, yOff: CGFloat) {
        func point(_ p: WheelPosition) -> CGPoint {
            CGPoint(x: w / 2 + (p.isLeft ? -xOff : xOff), y: h / 2 + (p.isFront ? -yOff : yOff))
        }
        a = point(from)
        b = point(to)
        if from.isFront == to.isFront {
            control = CGPoint(x: w / 2, y: from.isFront ? h * -0.08 : h * 1.08)
        } else {
            control = CGPoint(x: from.isLeft ? w * -0.02 : w * 1.02, y: h / 2)
        }
        self.w = w
        self.h = h
    }

    var path: Path {
        Path { p in
            p.move(to: a)
            p.addQuadCurve(to: b, control: control)
        }
    }

    func point(_ t: Double) -> CGPoint {
        let t = CGFloat(t)
        let u = 1 - t
        return CGPoint(x: u * u * a.x + 2 * u * t * control.x + t * t * b.x,
                       y: u * u * a.y + 2 * u * t * control.y + t * t * b.y)
    }

    func tangent(_ t: Double) -> CGPoint {
        let t = CGFloat(t)
        return CGPoint(x: 2 * (1 - t) * (control.x - a.x) + 2 * t * (b.x - control.x),
                       y: 2 * (1 - t) * (control.y - a.y) + 2 * t * (b.y - control.y))
    }
}

struct WalkPanel: View {
    let to: WheelPosition
    let progress: Double?
    let closing: Bool

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Theme.green.opacity(0.12))
                Image(systemName: "figure.walk")
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(Theme.green)
                    .phaseAnimator([false, true]) { content, step in
                        content
                            .offset(x: step ? 5 : -5, y: step ? -3 : 0)
                            .rotationEffect(.degrees(step ? 4 : -4))
                    } animation: { _ in .easeInOut(duration: 0.38) }
            }
            .frame(width: 100, height: 100)

            Text(closing ? "Back to" : "Walk to")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Text(to.short)
                .font(.title.bold())

            if let progress {
                VStack(spacing: 4) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.1))
                            Capsule().fill(Theme.green)
                                .frame(width: max(8, g.size.width * progress))
                                .animation(.easeOut(duration: 0.4), value: progress)
                        }
                    }
                    .frame(width: 90, height: 6)
                    Text(progress >= 1 ? "You're there" : "Keep going")
                        .font(.caption2)
                        .foregroundStyle(progress >= 1 ? Theme.green : Theme.faint)
                }
            }
        }
        .frame(width: 130)
    }
}

struct CaptureRing: View {
    var progress: Double
    var active: Bool
    var tone: Color

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 10)
            Circle()
                .trim(from: 0, to: max(0.001, progress))
                .stroke(tone, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.15), value: progress)
            Image(systemName: active ? "hand.raised.fill" : "hand.point.up.left.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(tone)
                .symbolEffect(.pulse, isActive: active)
        }
        .frame(width: 84, height: 84)
    }
}

struct RimIllustration: View {
    var active: Bool
    var useBar = false
    var upright = false

    var body: some View {
        ZStack {
            Circle().stroke(Color(white: 0.16), lineWidth: 22)
            Circle().stroke(Theme.metal, lineWidth: 6).padding(14)
            ForEach(0..<5, id: \.self) { i in
                Capsule()
                    .fill(Color(white: 0.4))
                    .frame(width: 5, height: 34)
                    .offset(y: -19)
                    .rotationEffect(.degrees(Double(i) * 72))
            }
            Circle().fill(Color(white: 0.45)).frame(width: 14, height: 14)
            if useBar { barWithPhone } else { phoneOnLip }
        }
        .frame(width: 130, height: 130)
        .animation(.spring(response: 0.6, dampingFraction: 0.7), value: upright)
        .animation(.spring(response: 0.6, dampingFraction: 0.7), value: useBar)
    }

    private var phoneShape: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(Color(white: 0.9))
            .overlay(RoundedRectangle(cornerRadius: 3).fill(Theme.green).padding(3))
    }

    private var phoneOnLip: some View {
        phoneShape
            .frame(width: upright ? 22 : 44, height: upright ? 44 : 22)
            .phaseAnimator([false, true]) { content, pressed in
                let rest: CGFloat = upright ? -38 : -51
                content.offset(y: active || pressed ? rest : rest - 26)
                    .opacity(active || pressed ? 1 : 0.4)
            } animation: { _ in .easeInOut(duration: 1.1) }
    }

    private var barWithPhone: some View {
        ZStack {
            Capsule()
                .fill(Color(red: 0.85, green: 0.62, blue: 0.2))
                .frame(width: 124, height: 9)
                .overlay(Capsule().stroke(Color.black.opacity(0.3), lineWidth: 1))
            phoneShape
                .frame(width: 40, height: 20)
                .phaseAnimator([false, true]) { content, pressed in
                    content.scaleEffect(active || pressed ? 1 : 1.25)
                        .opacity(active || pressed ? 1 : 0.45)
                } animation: { _ in .easeInOut(duration: 1.1) }
        }
        .rotationEffect(.degrees(upright ? 90 : 0))
    }
}

struct FlipIllustration: View {
    var faceUp: Bool

    var body: some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(faceUp ? Theme.green : Color(white: 0.2))
                .overlay(
                    Image(systemName: faceUp ? "arrow.up" : "arrow.down")
                        .font(.title2.bold())
                        .foregroundStyle(faceUp ? .black : .white)
                )
                .frame(width: 70, height: 120)
                .phaseAnimator([0.0, 1.0]) { content, t in
                    content.rotation3DEffect(.degrees(faceUp ? 0 : 180 * t), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
                } animation: { _ in .easeInOut(duration: 1.4).delay(0.6) }
            Capsule().fill(Color.white.opacity(0.15)).frame(width: 120, height: 6)
        }
    }
}
