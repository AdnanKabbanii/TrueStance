import SwiftUI

struct AlignHomeView: View {
    @EnvironmentObject var hub: SensorHub
    @EnvironmentObject var store: AlignmentStore
    @State private var showSession = false
    @State private var showVehicle = false
    @State private var openResult: AlignmentResult?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    vehicleCard
                    startCard
                    if let last = store.history.first {
                        lastResultCard(last)
                    }
                    howItWorks
                }
                .padding(20)
            }
            .background(Theme.bg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showVehicle) { VehicleView() }
            .fullScreenCover(isPresented: $showSession) {
                SessionFlowView(hub: hub, store: store)
            }
            .navigationDestination(item: $openResult) { r in
                ResultsView(result: r)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            LevelMark(size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text("TrueStance").font(.title.bold())
                Text("Wheel alignment check").font(.subheadline).foregroundStyle(Theme.muted)
            }
            Spacer()
        }
        .padding(.top, 8)
    }

    private var vehicleCard: some View {
        Button { showVehicle = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "car.side.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.green)
                    .frame(width: 44, height: 44)
                    .background(Theme.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.profile.displayName).font(.headline).foregroundStyle(.white)
                    Text(store.profile.hasSpecs ? "Alignment specs added" : "No specs yet · tap to add your car's")
                        .font(.caption)
                        .foregroundStyle(store.profile.hasSpecs ? Theme.muted : Theme.amber)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.faint)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private var startCard: some View {
        VStack(spacing: 16) {
            CarDiagram(current: nil)
                .frame(height: 220)
            Text("About 3 minutes. You'll walk around the car once and hold the phone against each rim.")
                .font(.callout)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button {
                showSession = true
            } label: {
                Label("Start alignment check", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!hub.sensorsAvailable)
        }
        .card()
    }

    private func lastResultCard(_ r: AlignmentResult) -> some View {
        Button { openResult = r } label: {
            HStack(spacing: 14) {
                Circle().fill(Theme.color(r.overall)).frame(width: 12, height: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Last check").font(.caption).foregroundStyle(Theme.muted)
                    Text(verdictTitle(r)).font(.headline).foregroundStyle(.white)
                    Text(r.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(Theme.faint)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.faint)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How it works").font(.headline)
            step(1, "Checklist", "Level ground, tyre pressures, wheel straight.")
            step(2, "Calibrate", "Phone face up, then face down on the floor.")
            step(3, "Four wheels", "Hold the phone flat on each rim. It captures automatically.")
            step(4, "Results", "Camber and toe for every wheel, checked against your specs.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func step(_ n: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.subheadline.bold())
                .foregroundStyle(.black)
                .frame(width: 26, height: 26)
                .background(Theme.green, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption).foregroundStyle(Theme.muted)
            }
        }
    }
}

func verdictTitle(_ r: AlignmentResult) -> String {
    switch r.overall {
    case .good?: "Alignment looks good"
    case .marginal?: "Close to the limits"
    case .bad?: "Alignment recommended"
    case nil: "Measurement complete"
    }
}
