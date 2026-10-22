import SwiftUI

struct VehicleView: View {
    @EnvironmentObject var store: AlignmentStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = VehicleProfile()

    var body: some View {
        NavigationStack {
            Form {
                Section("Car") {
                    TextField("Name", text: $draft.name)
                    Stepper(value: $draft.tireDiameterMM, in: 450...900, step: 5) {
                        HStack {
                            Text("Tyre diameter")
                            Spacer()
                            Text("\(Int(draft.tireDiameterMM)) mm").foregroundStyle(Theme.muted)
                        }
                    }
                }
                Section {
                    rangeRows("Front camber", $draft.frontCamber)
                    rangeRows("Rear camber", $draft.rearCamber)
                    rangeRows("Front total toe", $draft.frontTotalToe)
                    rangeRows("Rear total toe", $draft.rearTotalToe)
                } header: {
                    Text("Specs (degrees)")
                } footer: {
                    Text("Find these in your service manual or ask any alignment shop. Toe-in is positive.")
                }
                Section {
                    Button("Reset to typical values") {
                        let name = draft.name
                        draft = VehicleProfile()
                        draft.name = name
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
                    Button("Save") {
                        if draft != store.profile, !matchesTypical(draft) { draft.specsAreGeneric = false }
                        store.profile = draft
                        Feedback.shared.voiceEnabled = store.voiceEnabled
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear { draft = store.profile }
        }
        .preferredColorScheme(.dark)
    }

    private func matchesTypical(_ p: VehicleProfile) -> Bool {
        let t = VehicleProfile()
        return p.frontCamber == t.frontCamber && p.rearCamber == t.rearCamber
            && p.frontTotalToe == t.frontTotalToe && p.rearTotalToe == t.rearTotalToe
    }

    private func rangeRows(_ title: String, _ range: Binding<SpecRange>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.bold())
            HStack {
                degreeField("Min", range.min)
                degreeField("Max", range.max)
            }
        }
        .padding(.vertical, 4)
    }

    private func degreeField(_ label: String, _ value: Binding<Double>) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.caption).foregroundStyle(Theme.muted)
            TextField(label, value: value, format: .number.precision(.fractionLength(2)))
                .keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}
