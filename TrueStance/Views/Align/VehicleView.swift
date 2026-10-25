import SwiftUI

struct VehicleView: View {
    @EnvironmentObject var store: AlignmentStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var tireSize = ""
    @State private var fields = SpecFields()

    var body: some View {
        NavigationStack {
            Form {
                Section("Car") {
                    TextField("Name, e.g. 2021 Civic", text: $name)
                    TextField("Tyre size, e.g. 225/45R17", text: $tireSize)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    if !tireSize.isEmpty {
                        if let d = TireSize.diameterMM(tireSize) {
                            Text("Tyre diameter \(Int(d.rounded())) mm").font(.caption).foregroundStyle(Theme.muted)
                        } else {
                            Text("Couldn't read that size. Use the format on the tyre wall, like 225/45R17.")
                                .font(.caption).foregroundStyle(Theme.amber)
                        }
                    }
                }
                Section {
                    rangeRow("Front camber", $fields.frontCamberMin, $fields.frontCamberMax)
                    rangeRow("Rear camber", $fields.rearCamberMin, $fields.rearCamberMax)
                    rangeRow("Front total toe", $fields.frontToeMin, $fields.frontToeMax)
                    rangeRow("Rear total toe", $fields.rearToeMin, $fields.rearToeMax)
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
                    Text("Copy these from your service manual or an alignment printout. Leave a row empty if you don't have it. Toe-in is positive.")
                }
                if let problem = fields.problem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber)
                    }
                }
                Section("Guidance") {
                    Toggle("Voice prompts", isOn: $store.voiceEnabled)
                }
            }
            .navigationTitle("Your car")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .bold()
                        .disabled(fields.problem != nil)
                }
            }
            .onAppear(perform: load)
        }
        .preferredColorScheme(.dark)
    }

    private func load() {
        let p = store.profile
        name = p.name
        tireSize = p.tireSize ?? ""
        fields = SpecFields(p)
    }

    private func save() {
        var p = VehicleProfile()
        p.name = name.trimmingCharacters(in: .whitespaces)
        let size = tireSize.trimmingCharacters(in: .whitespaces).uppercased()
        p.tireSize = size.isEmpty ? nil : size
        fields.apply(to: &p)
        store.profile = p
        Feedback.shared.voiceEnabled = store.voiceEnabled
        dismiss()
    }

    private func rangeRow(_ title: String, _ min: Binding<Double?>, _ max: Binding<Double?>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.bold())
            HStack {
                degreeField("Min", min)
                degreeField("Max", max)
            }
        }
        .padding(.vertical, 4)
    }

    private func degreeField(_ label: String, _ value: Binding<Double?>) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.caption).foregroundStyle(Theme.muted)
            TextField("—", value: value, format: .number.precision(.fractionLength(2)))
                .keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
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
