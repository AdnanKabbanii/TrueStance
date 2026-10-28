import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var store: AlignmentStore

    var body: some View {
        NavigationStack {
            Group {
                if store.history.isEmpty {
                    ContentUnavailableView("No checks yet",
                                           systemImage: "clock.arrow.circlepath",
                                           description: Text("Your alignment checks will appear here."))
                } else {
                    List {
                        ForEach(store.history) { r in
                            NavigationLink(value: r) { row(r) }
                                .listRowBackground(Theme.card)
                        }
                        .onDelete(perform: store.delete)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("History")
            .navigationDestination(for: AlignmentResult.self) { ResultsView(result: $0) }
        }
    }

    private func row(_ r: AlignmentResult) -> some View {
        HStack(spacing: 12) {
            Circle().fill(Theme.color(store.review(for: r).overall)).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 3) {
                Text(store.review(for: r).title).font(.headline)
                Text("\(r.vehicleName) · \(r.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("F \(signed(r.frontTotalToeDeg))°").font(.caption.monospacedDigit())
                Text("R \(signed(r.rearTotalToeDeg))°").font(.caption.monospacedDigit())
            }
            .foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 4)
    }
}
