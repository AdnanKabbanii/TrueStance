import SwiftUI

/// One-page, print-style report rendered to PDF.
struct ReportView: View {
    let result: AlignmentResult
    let review: AlignmentReview
    let repeatability: Repeatability?

    private let ink = Color(red: 0.08, green: 0.09, blue: 0.11)
    private let soft = Color(red: 0.42, green: 0.45, blue: 0.50)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            verdict
            wheelTable
            axleTable
            if review.comparesToReference, let ref = review.reference { comparison(ref) }
            findings
            Spacer(minLength: 0)
            footer
        }
        .padding(32)
        .frame(width: 612, height: 792, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(ink)
        .environment(\.colorScheme, .light)
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("TrueStance alignment report").font(.system(size: 11, weight: .semibold)).foregroundStyle(soft)
            Text(result.vehicleName).font(.system(size: 24, weight: .bold))
            Text(details).font(.system(size: 10)).foregroundStyle(soft)
        }
    }

    private var details: String {
        var parts = [result.date.formatted(date: .long, time: .shortened)]
        if let v = result.profile.vehicle {
            if !v.title.isEmpty && v.title != result.vehicleName { parts.append(v.title) }
            if let vin = v.vin, !vin.isEmpty { parts.append("VIN \(vin)") }
        }
        if let t = result.profile.tireSize { parts.append("Tyres \(t)") }
        return parts.joined(separator: "  ·  ")
    }

    private var verdict: some View {
        HStack(spacing: 8) {
            Circle().fill(tone(review.overall)).frame(width: 10, height: 10)
            Text(review.title).font(.system(size: 15, weight: .bold))
            Spacer()
        }
        .padding(10)
        .background(tone(review.overall).opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private var wheelTable: some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle("Wheels")
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                GridRow {
                    Text("Wheel"); Text("Camber"); Text("Toe"); Text("Toe (mm)"); Text("Status")
                }
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(soft)
                ForEach(WheelPosition.allCases) { p in
                    let w = result.wheel(p)
                    GridRow {
                        Text(p.title).fontWeight(.semibold)
                        Text("\(signed(w.camberDeg))°").foregroundStyle(tone(result.camberStatus(p)))
                        Text("\(signed(w.toeDeg))°")
                        Text(result.toeMM(w.toeDeg).map { signed($0, 1) } ?? "n/a")
                        Text(statusText(result.wheelStatus(p))).foregroundStyle(tone(result.wheelStatus(p)))
                    }
                    .font(.system(size: 11).monospacedDigit())
                }
            }
        }
    }

    private var axleTable: some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle("Axles")
            axleLine("Front total toe", result.frontTotalToeDeg, result.profile.frontTotalToe, result.frontToeStatus)
            axleLine("Rear total toe", result.rearTotalToeDeg, result.profile.rearTotalToe, result.rearToeStatus)
            HStack {
                Text("Front camber difference (L − R)")
                Spacer()
                Text("\(signed(result.frontCrossCamber))°").monospacedDigit()
            }
            .font(.system(size: 11))
        }
    }

    private func axleLine(_ title: String, _ value: Double, _ spec: SpecRange?, _ status: SpecStatus?) -> some View {
        HStack {
            Text(title)
            Spacer()
            if let spec {
                Text("spec \(signed(spec.min))° to \(signed(spec.max))°").foregroundStyle(soft)
            }
            Text("\(signed(value))°").fontWeight(.semibold).foregroundStyle(tone(status)).monospacedDigit()
        }
        .font(.system(size: 11))
    }

    private func comparison(_ ref: AlignmentResult) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle("Compared with \(ref.date.formatted(date: .abbreviated, time: .omitted))")
            ForEach(review.changes) { c in
                let before = ref.wheel(c.position), after = result.wheel(c.position)
                HStack {
                    Text(c.position.title).fontWeight(.semibold).frame(width: 80, alignment: .leading)
                    Text("camber \(signed(before.camberDeg)) → \(signed(after.camberDeg))°")
                    Text("toe \(signed(before.toeDeg)) → \(signed(after.toeDeg))°")
                    Spacer()
                    Text("Δ \(signed(c.camberDelta)) / \(signed(c.toeDelta))")
                        .foregroundStyle(tone(c.status))
                }
                .font(.system(size: 10).monospacedDigit())
            }
        }
    }

    private var findings: some View {
        VStack(alignment: .leading, spacing: 5) {
            sectionTitle("Findings")
            ForEach(Array(review.findings.prefix(4))) { f in
                HStack(alignment: .top, spacing: 6) {
                    Circle().fill(tone(f.status)).frame(width: 7, height: 7).padding(.top, 3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(f.title).font(.system(size: 11, weight: .semibold))
                        Text(f.detail).font(.system(size: 9.5)).foregroundStyle(soft).lineLimit(2)
                    }
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(qualityLine).font(.system(size: 9)).foregroundStyle(soft)
            Text("Measured with TrueStance using a phone held against each rim. This is a check, not a replacement for a shop alignment. Readings depend on clean, undamaged rims and level ground.")
                .font(.system(size: 9))
                .foregroundStyle(soft)
        }
    }

    // MARK: Helpers

    private var qualityLine: String {
        var line = "Measurement quality: \(result.quality.rawValue). Loop closed within \(fmt(abs(result.closureDeg), 2))°. Floor slope \(fmt(result.floorTiltDeg, 1))°."
        if let r = repeatability {
            line += " Repeatability \(r.score)/100 (\(r.label)) over \(r.count) checks."
        }
        return line
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(soft).padding(.top, 4)
    }

    private func statusText(_ s: SpecStatus?) -> String {
        switch s {
        case .good?: "In range"
        case .marginal?: "Close"
        case .bad?: "Out of range"
        case nil: "No spec"
        }
    }

    private func tone(_ s: SpecStatus?) -> Color {
        switch s {
        case .good?: Color(red: 0.10, green: 0.55, blue: 0.25)
        case .marginal?: Color(red: 0.80, green: 0.48, blue: 0.0)
        case .bad?: Color(red: 0.80, green: 0.15, blue: 0.15)
        case nil: Color(red: 0.42, green: 0.45, blue: 0.50)
        }
    }
}

enum ReportExporter {
    @MainActor
    static func pdf<V: View>(_ view: V, fileName: String) -> URL? {
        let safe = fileName.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).pdf")
        let renderer = ImageRenderer(content: view)
        var written = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
            ctx.closePDF()
            written = true
        }
        return written ? url : nil
    }
}
