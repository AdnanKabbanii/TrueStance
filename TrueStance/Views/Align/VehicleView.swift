import SwiftUI
import UIKit

struct VehicleView: View {
    @EnvironmentObject var store: AlignmentStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var name = ""
    @State private var vin = ""
    @State private var vehicle = VehicleIdentity()
    @State private var tireSize = ""
    @State private var fields = SpecFields()
    @State private var specSource: String?
    @State private var specConfidence: String?

    @State private var decoding = false
    @State private var vinError: String?
    @State private var showScanner = false
    @State private var showManual = false
    @State private var promptCopied = false
    @State private var pasteMessage: (text: String, ok: Bool)?
    @State private var pasteWarnings: [String] = []
    @State private var highlight = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                identifySection
                tyreSection
                if !builtInMatches.isEmpty { builtInSection }
                aiSection
                specsSection
                if let problem = fields.problem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber)
                    }
                }
                Section("Guidance") {
                    Toggle("Voice prompts", isOn: $store.voiceEnabled)
                }
                if store.vehicles.count > 1 {
                    Section {
                        Button("Delete this car", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Past checks stay in History.")
                    }
                }
            }
            .confirmationDialog("Delete \(store.profile.displayName)?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Delete car", role: .destructive) {
                    store.deleteVehicle(store.profile.id)
                    dismiss()
                }
                Button("Keep it", role: .cancel) {}
            }
            .navigationTitle("Your car")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).bold().disabled(fields.problem != nil)
                }
            }
            .sheet(isPresented: $showScanner) {
                VINScannerSheet { found in
                    vin = found
                    lookUp()
                }
            }
            .onAppear(perform: load)
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Sections

    private var identifySection: some View {
        Section {
            HStack(spacing: 10) {
                TextField("VIN (17 characters)", text: $vin)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.body.monospaced())
                    .onSubmit(lookUp)
                Button { showScanner = true } label: {
                    Image(systemName: "barcode.viewfinder").font(.title3)
                }
                .buttonStyle(.borderless)
            }
            Button(action: lookUp) {
                HStack {
                    Text(decoding ? "Looking up…" : "Look up VIN")
                    Spacer()
                    if decoding { ProgressView() }
                }
            }
            .disabled(decoding || VINDecoder.clean(vin).isEmpty)
            if let vinError {
                Text(vinError).font(.caption).foregroundStyle(Theme.amber)
            }
            if !vehicle.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(vehicle.title).font(.headline)
                    let extra = [vehicle.body, vehicle.drive].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !extra.isEmpty { Text(extra).font(.caption).foregroundStyle(Theme.muted) }
                }
                .padding(.vertical, 4)
                .transition(.opacity)
            }
            DisclosureGroup("Enter the car by hand", isExpanded: $showManual) {
                TextField("Year", text: $vehicle.year).keyboardType(.numberPad)
                TextField("Make", text: $vehicle.make)
                TextField("Model", text: $vehicle.model)
                TextField("Trim (optional)", text: $vehicle.trim)
            }
            TextField("Nickname (optional)", text: $name)
        } header: {
            Text("Your car")
        } footer: {
            Text("The VIN is on the driver's side of the windscreen and on the driver's door frame. Lookup uses the free NHTSA database.")
        }
    }

    private var tyreSection: some View {
        Section {
            TextField("Tyre size, e.g. 225/45R17", text: $tireSize)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            if !tireSize.isEmpty {
                if let d = TireSize.diameterMM(tireSize) {
                    Text("Tyre diameter \(Int(d.rounded())) mm").font(.caption).foregroundStyle(Theme.muted)
                } else {
                    Text("Use the size printed on the tyre wall, like 225/45R17.")
                        .font(.caption).foregroundStyle(Theme.amber)
                }
            }
        } header: {
            Text("Tyre size (optional)")
        } footer: {
            Text("Only used to show toe in millimetres and to convert specs given in mm. The rim size is the number after R.")
        }
    }

    private var aiSection: some View {
        Section {
            Button(action: copyPrompt) {
                Label(promptCopied ? "Prompt copied" : "1. Copy the prompt",
                      systemImage: promptCopied ? "checkmark.circle.fill" : "doc.on.doc")
            }
            .disabled(vehicle.isEmpty)
            HStack(spacing: 8) {
                aiButton("ChatGPT", "https://chatgpt.com/?q=", prefill: true)
                aiButton("Claude", "https://claude.ai/new?q=", prefill: true)
                aiButton("Gemini", "https://gemini.google.com/app", prefill: false)
            }
            .disabled(vehicle.isEmpty)
            Button(action: pasteAnswer) {
                Label("2. Paste the AI's answer", systemImage: "doc.on.clipboard")
            }
            if let pasteMessage {
                Label(pasteMessage.text, systemImage: pasteMessage.ok ? "checkmark.seal.fill" : "xmark.octagon.fill")
                    .font(.callout)
                    .foregroundStyle(pasteMessage.ok ? Theme.green : Theme.amber)
            }
            ForEach(pasteWarnings, id: \.self) { w in
                Label(w, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(Theme.amber)
            }
        } header: {
            Text("Get your specs with AI")
        } footer: {
            Text(vehicle.isEmpty
                 ? "Look up your VIN or enter the car first."
                 : "Copy the prompt, ask any AI assistant, then copy its whole reply and paste it here. AI can be wrong: check the numbers against your manual or a shop printout.")
        }
    }

    private var builtInMatches: [SpecEntry] { SpecDatabase.match(vehicle) }

    private var builtInSection: some View {
        Section {
            ForEach(builtInMatches) { entry in
                Button { apply(entry) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Label("Use built-in specs", systemImage: "checkmark.seal")
                            .font(.headline)
                        Text(entry.source).font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
        } header: {
            Text("Built-in specs")
        } footer: {
            Text("Factory specs for your car from TrueStance's own database. Review them below, then Save.")
        }
    }

    private func apply(_ e: SpecEntry) {
        fields.frontCamberMin = e.frontCamber?.min
        fields.frontCamberMax = e.frontCamber?.max
        fields.rearCamberMin = e.rearCamber?.min
        fields.rearCamberMax = e.rearCamber?.max
        fields.frontToeMin = e.frontTotalToe?.min
        fields.frontToeMax = e.frontTotalToe?.max
        fields.rearToeMin = e.rearTotalToe?.min
        fields.rearToeMax = e.rearTotalToe?.max
        fields.crossCamber = e.maxCrossCamber
        specSource = e.source
        specConfidence = "from built-in database"
        pasteMessage = nil
        pasteWarnings = []
        Feedback.shared.success()
        highlight = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { highlight = false }
    }

    private var specsSection: some View {
        Section {
            if let specSource {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Source").font(.caption).foregroundStyle(Theme.muted)
                    Text(specSource).font(.caption)
                    if let specConfidence {
                        Text("Confidence: \(specConfidence)").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
            axleBlock("Front wheels", "FL · FR",
                      ("Camber", $fields.frontCamberMin, $fields.frontCamberMax),
                      ("Total toe", $fields.frontToeMin, $fields.frontToeMax))
            axleBlock("Rear wheels", "RL · RR",
                      ("Camber", $fields.rearCamberMin, $fields.rearCamberMax),
                      ("Total toe", $fields.rearToeMin, $fields.rearToeMax))
            HStack {
                Text("Max camber difference L/R")
                Spacer()
                TextField("—", value: $fields.crossCamber, format: .number.precision(.fractionLength(2)))
                    .keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
            }
        } header: {
            Text("Alignment specs (degrees)")
        } footer: {
            Text("Camber is the same range for the left and right wheel on each axle. Total toe is left plus right; toe-in is positive. Leave a row empty if you don't have it.")
        }
        .listRowBackground(highlight ? Theme.green.opacity(0.18) : nil)
        .animation(.easeInOut(duration: 0.6), value: highlight)
    }

    // MARK: Pieces

    private func aiButton(_ title: String, _ base: String, prefill: Bool) -> some View {
        Button {
            let prompt = currentPrompt
            UIPasteboard.general.string = prompt
            promptCopied = true
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: "&+=?#")
            let encoded = prompt.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            if let url = URL(string: prefill ? base + encoded : base) { openURL(url) }
        } label: {
            Text(title)
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.bordered)
        .tint(Theme.green)
    }

    private func axleBlock(_ title: String, _ wheels: String,
                           _ camber: (String, Binding<Double?>, Binding<Double?>),
                           _ toe: (String, Binding<Double?>, Binding<Double?>)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(wheels).font(.caption.bold()).foregroundStyle(Theme.green)
            }
            rangeRow(camber.0, camber.1, camber.2)
            rangeRow(toe.0, toe.1, toe.2)
        }
        .padding(.vertical, 6)
    }

    private func rangeRow(_ title: String, _ min: Binding<Double?>, _ max: Binding<Double?>) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.subheadline).frame(width: 74, alignment: .leading)
            degreeField("Min", min)
            degreeField("Max", max)
        }
    }

    private func degreeField(_ label: String, _ value: Binding<Double?>) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.caption2).foregroundStyle(Theme.muted)
            TextField("—", value: value, format: .number.precision(.fractionLength(2)))
                .keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Actions

    private var currentPrompt: String {
        let size = tireSize.trimmingCharacters(in: .whitespaces)
        return SpecPrompt.build(vehicle: vehicle, tireSize: size.isEmpty ? nil : size.uppercased())
    }

    private func lookUp() {
        let cleaned = VINDecoder.clean(vin)
        guard !cleaned.isEmpty else { return }
        vin = cleaned
        vinError = nil
        decoding = true
        Task {
            do {
                let found = try await VINDecoder.decode(cleaned)
                await MainActor.run {
                    withAnimation { vehicle = found }
                    decoding = false
                    promptCopied = false
                    Feedback.shared.success()
                }
            } catch {
                await MainActor.run {
                    vinError = error.localizedDescription
                    decoding = false
                    showManual = true
                    Feedback.shared.warning()
                }
            }
        }
    }

    private func copyPrompt() {
        UIPasteboard.general.string = currentPrompt
        withAnimation { promptCopied = true }
        Feedback.shared.tick()
    }

    private func pasteAnswer() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            pasteMessage = ("Nothing to paste. Copy the AI's whole reply first.", false)
            return
        }
        let parsed = SpecPrompt.parse(text)
        guard parsed.foundAny else {
            pasteMessage = ("Couldn't find specs in what you copied. Copy the block that starts with \(SpecPrompt.header).", false)
            pasteWarnings = []
            Feedback.shared.warning()
            return
        }
        fields.frontCamberMin = parsed.frontCamber?.min
        fields.frontCamberMax = parsed.frontCamber?.max
        fields.rearCamberMin = parsed.rearCamber?.min
        fields.rearCamberMax = parsed.rearCamber?.max
        fields.frontToeMin = parsed.frontTotalToe?.min
        fields.frontToeMax = parsed.frontTotalToe?.max
        fields.rearToeMin = parsed.rearTotalToe?.min
        fields.rearToeMax = parsed.rearTotalToe?.max
        fields.crossCamber = parsed.maxCrossCamber
        specSource = parsed.source
        specConfidence = parsed.confidence
        let count = [parsed.frontCamber, parsed.rearCamber, parsed.frontTotalToe, parsed.rearTotalToe].compactMap { $0 }.count
        pasteMessage = ("Filled \(count) of 4 specs. Review them below, then Save.", true)
        pasteWarnings = parsed.warnings
        Feedback.shared.success()
        highlight = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { highlight = false }
    }

    private func load() {
        let p = store.profile
        name = p.name
        vehicle = p.vehicle ?? VehicleIdentity()
        vin = vehicle.vin ?? ""
        tireSize = p.tireSize ?? ""
        fields = SpecFields(p)
        specSource = p.specSource
        specConfidence = p.specConfidence
        showManual = vehicle.vin == nil && !vehicle.isEmpty
    }

    private func save() {
        var p = VehicleProfile()
        p.id = store.profile.id
        p.name = name.trimmingCharacters(in: .whitespaces)
        var v = vehicle
        let cleanedVIN = VINDecoder.clean(vin)
        v.vin = cleanedVIN.isEmpty ? nil : cleanedVIN
        p.vehicle = v.isEmpty && v.vin == nil ? nil : v
        let size = tireSize.trimmingCharacters(in: .whitespaces).uppercased()
        p.tireSize = size.isEmpty ? nil : size
        fields.apply(to: &p)
        p.specSource = p.hasSpecs ? specSource : nil
        p.specConfidence = p.hasSpecs ? specConfidence : nil
        store.profile = p
        Feedback.shared.voiceEnabled = store.voiceEnabled
        dismiss()
    }
}

struct SpecFields {
    var frontCamberMin: Double?
    var frontCamberMax: Double?
    var rearCamberMin: Double?
    var rearCamberMax: Double?
    var frontToeMin: Double?
    var frontToeMax: Double?
    var rearToeMin: Double?
    var rearToeMax: Double?
    var crossCamber: Double?

    init() {}

    init(_ p: VehicleProfile) {
        frontCamberMin = p.frontCamber?.min
        frontCamberMax = p.frontCamber?.max
        rearCamberMin = p.rearCamber?.min
        rearCamberMax = p.rearCamber?.max
        frontToeMin = p.frontTotalToe?.min
        frontToeMax = p.frontTotalToe?.max
        rearToeMin = p.rearTotalToe?.min
        rearToeMax = p.rearTotalToe?.max
        crossCamber = p.maxCrossCamber
    }

    private var pairs: [(String, Double?, Double?)] {
        [("Front camber", frontCamberMin, frontCamberMax),
         ("Rear camber", rearCamberMin, rearCamberMax),
         ("Front total toe", frontToeMin, frontToeMax),
         ("Rear total toe", rearToeMin, rearToeMax)]
    }

    var problem: String? {
        for (title, lo, hi) in pairs {
            switch (lo, hi) {
            case (nil, nil): continue
            case (.some(let a), .some(let b)) where a > b: return "\(title): min is larger than max."
            case (.some, .some): continue
            default: return "\(title): fill in both min and max, or leave both empty."
            }
        }
        if let c = crossCamber, c <= 0 { return "Max camber difference must be above zero." }
        return nil
    }

    func apply(to p: inout VehicleProfile) {
        func range(_ a: Double?, _ b: Double?) -> SpecRange? {
            guard let a, let b else { return nil }
            return SpecRange(min: a, max: b)
        }
        p.frontCamber = range(frontCamberMin, frontCamberMax)
        p.rearCamber = range(rearCamberMin, rearCamberMax)
        p.frontTotalToe = range(frontToeMin, frontToeMax)
        p.rearTotalToe = range(rearToeMin, rearToeMax)
        p.maxCrossCamber = crossCamber
    }
}
