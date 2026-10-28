import SwiftUI

struct ResultsView: View {
    @EnvironmentObject var store: AlignmentStore
    @EnvironmentObject var pro: ProStore
    let result: AlignmentResult
    var onRemeasure: (() -> Void)?
    var onDone: (() -> Void)?

    @State private var appeared = false
    @State private var showMM = false
    @State private var showPaywall = false
    @State private var pdfURL: URL?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                verdict
                findingsCard
                diagramCard
                wheelGrid
                if pro.isPro { changesCard }
                axleCard
                if pro.isPro { repeatabilityCard }
                qualityCard
                if pro.isPro { shareCard } else { proTeaser }
                if onRemeasure != nil || onDone != nil { actions }
            }
            .padding(20)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(result.date.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPaywall, onDismiss: { preparePDF() }) { PaywallView() }
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.6).delay(0.3)) { appeared = true }
            preparePDF()
        }
        .onChange(of: store.referenceIDs) { preparePDF() }
    }

    private var review: AlignmentReview { store.review(for: result) }
    private var repeatability: Repeatability? { Repeatability.compute(for: result, in: store.history) }

    private func preparePDF() {
        guard pro.isPro else { return }
        let name = "TrueStance \(result.vehicleName) \(result.date.formatted(date: .numeric, time: .omitted))"
        pdfURL = ReportExporter.pdf(ReportView(result: result, review: review, repeatability: repeatability),
                                    fileName: name)
    }

    private var repeatabilityCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Repeatability").font(.headline)
                Spacer()
                if let r = repeatability {
                    StatusChip(text: "\(r.score)/100 · \(r.label)", color: Theme.color(r.status))
                }
            }
            if let r = repeatability {
                Text("\(r.count) checks made within a few hours agree to within \(fmt(r.spreadDeg, 2))°.")
                    .font(.caption).foregroundStyle(Theme.muted)
            } else {
                Text("Measure the car twice in a row to see how well the readings agree. Tight agreement means you can trust the numbers.")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder private var shareCard: some View {
        if let pdfURL {
            ShareLink(item: pdfURL) {
                Label("Share PDF report", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    private var proTeaser: some View {
        Button { showPaywall = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "lock.open.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.green)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Get more from this check").font(.subheadline.bold()).foregroundStyle(.white)
                    Text("Before and after, a PDF report for your mechanic, toe in mm and a repeatability score.")
                        .font(.caption).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.faint)
            }
            .card(highlight: Theme.green.opacity(0.4))
        }
        .buttonStyle(.plain)
    }

    private var verdict: some View {
        let r = review
        return HStack(spacing: 14) {
            Image(systemName: r.overall == .good ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 34))
                .foregroundStyle(Theme.color(r.overall))
                .symbolEffect(.bounce, value: appeared)
            VStack(alignment: .leading, spacing: 4) {
                Text(r.title).font(.title2.bold())
                Text(verdictDetail(r)).font(.callout).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .card(highlight: Theme.color(r.overall).opacity(0.6))
    }

    private func verdictDetail(_ r: AlignmentReview) -> String {
        let issues = r.findings.filter { $0.status != .good }.count
        if issues == 0 {
            return result.profile.hasSpecs
                ? "Left and right match and every angle is inside your car's factory spec."
                : "Left and right match and nothing looks out of place."
        }
        return issues == 1 ? "One thing to look at below." : "\(issues) things to look at below."
    }

    private var findingsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What we found").font(.headline)
            ForEach(review.findings) { f in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: icon(for: f.status))
                        .font(.title3)
                        .foregroundStyle(Theme.color(f.status))
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(f.title).font(.subheadline.bold())
                        Text(f.detail).font(.caption).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if !result.profile.hasSpecs {
                Text("Checked by comparing left with right and against limits no road car should exceed. Add your car's factory specs to compare with those too.")
                    .font(.caption2)
                    .foregroundStyle(Theme.faint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func icon(for s: SpecStatus) -> String {
        switch s {
        case .good: "checkmark.circle.fill"
        case .marginal: "exclamationmark.circle.fill"
        case .bad: "xmark.octagon.fill"
        }
    }

    @ViewBuilder
    private var changesCard: some View {
        let r = review
        if r.comparesToReference, let ref = r.reference {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Since your reference check").font(.headline)
                    Spacer()
                    Text(ref.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption).foregroundStyle(Theme.muted)
                }
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                    GridRow {
                        Text("").gridColumnAlignment(.leading)
                        Text("Camber").font(.caption).foregroundStyle(Theme.muted)
                        Text("Toe").font(.caption).foregroundStyle(Theme.muted)
                    }
                    ForEach(r.changes) { c in
                        GridRow {
                            HStack(spacing: 6) {
                                Circle().fill(Theme.color(c.status)).frame(width: 8, height: 8)
                                Text(c.position.short).font(.subheadline.bold())
                            }
                            Text("\(signed(c.camberDelta))°").font(.subheadline.monospacedDigit())
                                .foregroundStyle(abs(c.camberDelta) > 0.3 ? Theme.color(c.status) : .white)
                            Text("\(signed(c.toeDelta))°").font(.subheadline.monospacedDigit())
                                .foregroundStyle(abs(c.toeDelta) > 0.08 ? Theme.color(c.status) : .white)
                        }
                    }
                }
                Button("Use this check as my reference") { store.setReference(result) }
                    .font(.footnote)
                    .tint(Theme.green)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        } else if r.isReference {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "pin.fill").foregroundStyle(Theme.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text("This is your reference check").font(.subheadline.bold())
                    Text("Future checks of this car will show exactly what has changed since today, such as after a pothole.")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        } else {
            Button("Use this check as my reference") { store.setReference(result) }
                .buttonStyle(SecondaryButtonStyle())
        }
    }

    private var diagramCard: some View {
        VStack(spacing: 10) {
            ZStack {
                CarDiagram(current: nil, result: appeared ? result : nil,
                           statuses: Dictionary(uniqueKeysWithValues: WheelPosition.allCases.map { ($0, review.wheelStatus($0)) }))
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
        let camberColor: Color = result.camberStatus(p).map { Theme.color($0) } ?? .white
        let border = review.wheelStatus(p)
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
        .card(highlight: border == .good ? nil : Theme.color(border).opacity(0.7))
        .onTapGesture {
            guard result.profile.tireDiameterMM != nil else { return }
            guard pro.isPro else { showPaywall = true; return }
            withAnimation { showMM.toggle() }
        }
    }

    private func toeText(_ deg: Double) -> String {
        if showMM, pro.isPro, let mm = result.toeMM(deg) { return "\(signed(mm, 1)) mm" }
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
            Text(mmHint)
                .font(.caption2)
                .foregroundStyle(Theme.faint)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .card()
    }

    private var mmHint: String {
        if result.profile.tireDiameterMM == nil {
            return "Positive toe = toe-in. Add your tyre size to see toe in millimetres."
        }
        return pro.isPro
            ? "Tap a wheel to switch toe between degrees and millimetres. Positive toe = toe-in."
            : "Positive toe = toe-in. Pro shows toe in millimetres."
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
                .foregroundStyle(status.map { Theme.color($0) } ?? .white)
        }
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
