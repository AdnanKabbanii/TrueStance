import SwiftUI

struct ResultsView: View {
    let result: AlignmentResult
    var onRemeasure: (() -> Void)?
    var onDone: (() -> Void)?

    @State private var appeared = false
    @State private var showMM = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                verdict
                diagramCard
                wheelGrid
                axleCard
                if abs(result.steeringOffsetDeg) > 0.1 { steeringHint }
                qualityCard
                if onRemeasure != nil || onDone != nil { actions }
            }
            .padding(20)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(result.date.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.6).delay(0.3)) { appeared = true }
        }
    }

    private var verdict: some View {
        HStack(spacing: 14) {
            Image(systemName: verdictIcon)
                .font(.system(size: 34))
                .foregroundStyle(Theme.color(result.overall))
                .symbolEffect(.bounce, value: appeared)
            VStack(alignment: .leading, spacing: 4) {
                Text(verdictTitle(result)).font(.title2.bold())
                Text(verdictDetail).font(.callout).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .card(highlight: Theme.color(result.overall).opacity(0.6))
    }

    private var verdictIcon: String {
        switch result.overall {
        case .good?: "checkmark.seal.fill"
        case nil: "ruler"
        default: "exclamationmark.triangle.fill"
        }
    }

    private var verdictDetail: String {
        switch result.overall {
        case .good?: "Every angle is inside your car's range."
        case .marginal?: "Some angles are just outside the range. Worth keeping an eye on."
        case .bad?: "At least one angle is clearly out of range. A shop alignment is worth it."
        case nil: "Add your car's alignment specs to see whether each angle is in range."
        }
    }

    private var diagramCard: some View {
        VStack(spacing: 10) {
            ZStack {
                CarDiagram(current: nil, result: appeared ? result : nil)
                    .frame(height: 300)
                cornerLabels
            }
            Text("Wheel angles exaggerated ×12 so you can see them")
                .font(.caption2)
                .foregroundStyle(Theme.faint)
        }
        .card()
    }

    private var cornerLabels: some View {
        VStack {
            HStack { miniLabel(.frontLeft); Spacer(); miniLabel(.frontRight) }
            Spacer()
            HStack { miniLabel(.rearLeft); Spacer(); miniLabel(.rearRight) }
        }
        .padding(.vertical, 18)
    }

    private func miniLabel(_ p: WheelPosition) -> some View {
        Text(p.short)
            .font(.caption.bold())
            .foregroundStyle(Theme.muted)
    }

    private var wheelGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            wheelTile(.frontLeft)
            wheelTile(.frontRight)
            wheelTile(.rearLeft)
            wheelTile(.rearRight)
        }
    }

    private func wheelTile(_ p: WheelPosition) -> some View {
        let w = result.wheel(p)
        let camberColor = Theme.color(result.camberStatus(p))
        return VStack(alignment: .leading, spacing: 10) {
            Text(p.title).font(.subheadline.bold())
            VStack(alignment: .leading, spacing: 2) {
                Text("Camber").font(.caption).foregroundStyle(Theme.muted)
                Text("\(signed(w.camberDeg))°")
                    .font(.title2.monospacedDigit().bold())
                    .foregroundStyle(camberColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(p.isFront ? "Toe" : "Toe (½ total)").font(.caption).foregroundStyle(Theme.muted)
                Text(toeText(w.toeDeg))
                    .font(.headline.monospacedDigit())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .onTapGesture {
            guard result.profile.tireDiameterMM != nil else { return }
            withAnimation { showMM.toggle() }
        }
    }

    private func toeText(_ deg: Double) -> String {
        if showMM, let mm = result.toeMM(deg) { return "\(signed(mm, 1)) mm" }
        return "\(signed(deg))°"
    }

    private var axleCard: some View {
        VStack(spacing: 12) {
            axleRow("Front total toe", result.frontTotalToeDeg, result.profile.frontTotalToe, result.frontToeStatus)
            Divider().overlay(Theme.stroke)
            axleRow("Rear total toe", result.rearTotalToeDeg, result.profile.rearTotalToe, result.rearToeStatus)
            Divider().overlay(Theme.stroke)
            HStack {
                Text("Front camber difference").foregroundStyle(Theme.muted)
                Spacer()
                Text("\(fmt(abs(result.frontCrossCamber), 2))°")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(abs(result.frontCrossCamber) > (result.profile.maxCrossCamber ?? .infinity) ? Theme.amber : .white)
            }
            Text(result.profile.tireDiameterMM == nil
                 ? "Positive toe = toe-in. Add your tyre size to see toe in millimetres."
                 : "Tap a wheel to switch toe between degrees and millimetres. Positive toe = toe-in.")
                .font(.caption2)
                .foregroundStyle(Theme.faint)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .card()
    }

    private func axleRow(_ title: String, _ value: Double, _ spec: SpecRange?, _ status: SpecStatus?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let spec {
                    Text("Range \(signed(spec.min))° to \(signed(spec.max))°").font(.caption).foregroundStyle(Theme.faint)
                }
            }
            Spacer()
            Text(toeText(value))
                .font(.title3.monospacedDigit().bold())
                .foregroundStyle(Theme.color(status))
        }
    }

    private var steeringHint: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "steeringwheel").font(.title2).foregroundStyle(Theme.amber)
            VStack(alignment: .leading, spacing: 4) {
                Text("Steering wheel may sit off-centre").font(.headline)
                Text("Front toe is uneven left to right by \(fmt(abs(result.steeringOffsetDeg), 2))°. The car may drive straight with the steering wheel slightly turned.")
                    .font(.callout).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var qualityCard: some View {
        let q = result.quality
        let color: Color = q == .good ? Theme.green : (q == .fair ? Theme.amber : Theme.red)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Measurement quality").font(.headline)
                Spacer()
                StatusChip(text: q.rawValue.capitalized, color: color)
            }
            Text("Loop closed within \(fmt(abs(result.closureDeg), 2))°, gyro scale \(signed(result.scaleError * 100, 2))%. Floor slope \(fmt(result.floorTiltDeg, 1))°.")
                .font(.caption).foregroundStyle(Theme.muted)
            Text("Phone-on-rim readings depend on clean, undamaged rims. Treat this as a check, not a replacement for a shop alignment.")
                .font(.caption).foregroundStyle(Theme.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if let onDone {
                Button("Done", action: onDone).buttonStyle(PrimaryButtonStyle())
            }
            if let onRemeasure {
                Button("Measure again", action: onRemeasure).buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.top, 4)
    }
}
