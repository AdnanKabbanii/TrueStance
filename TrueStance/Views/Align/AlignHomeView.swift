import SwiftUI

struct AlignHomeView: View {
    @EnvironmentObject var hub: SensorHub
    @EnvironmentObject var store: AlignmentStore
    @EnvironmentObject var pro: ProStore
    @State private var showSession = false
    @State private var showVehicle = false
    @State private var showPaywall = false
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
            .sheet(isPresented: $showPaywall) { PaywallView() }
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
        HStack(spacing: 10) {
            Button { showVehicle = true } label: {
                HStack(spacing: 14) {
                    SportsCarFront()
                        .padding(8)
                        .frame(width: 52, height: 44)
                        .background(Theme.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.profile.displayName).font(.headline).foregroundStyle(.white)
                        Text(store.profile.hasSpecs ? "Alignment specs added" : "No specs yet · tap to add your car's")
                            .font(.caption)
                            .foregroundStyle(store.profile.hasSpecs ? Theme.muted : Theme.amber)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            Menu {
                ForEach(store.vehicles) { v in
                    Button {
                        store.select(v.id)
                    } label: {
                        if v.id == store.profile.id {
                            Label(v.displayName, systemImage: "checkmark")
                        } else {
                            Text(v.displayName)
                        }
                    }
                }
                Divider()
                Button(action: addVehicle) {
                    Label(pro.isPro ? "Add a car" : "Add a car (Pro)", systemImage: "plus")
                }
            } label: {
                Image(systemName: "chevron.up.chevron.down")
                    .foregroundStyle(Theme.faint)
                    .frame(width: 32, height: 44)
            }
            .accessibilityLabel("Switch car")
        }
        .card()
    }

    private func addVehicle() {
        guard pro.isPro else { showPaywall = true; return }
        store.addVehicle()
        showVehicle = true
    }

    private var canStart: Bool { pro.isPro || !store.freeCheckUsed }

    private func start() {
        if canStart { showSession = true } else { showPaywall = true }
    }

    private var startCard: some View {
        VStack(spacing: 16) {
            CarDiagram(current: nil)
                .frame(height: 220)
            Text("About 3 minutes. You'll walk around the car once and hold the phone against each rim.")
                .font(.callout)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button(action: start) {
                if canStart {
                    Label("Start alignment check", systemImage: "play.fill")
                } else {
                    Label("Unlock more checks", systemImage: "lock.fill")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(canStart && !hub.sensorsAvailable)
            if !pro.isPro {
                Text(store.freeCheckUsed
                     ? "Your free check is used. TrueStance Pro unlocks unlimited checks."
                     : "Your first full check is free.")
                    .font(.caption)
                    .foregroundStyle(Theme.faint)
            }
        }
        .card()
    }

    private func lastResultCard(_ r: AlignmentResult) -> some View {
        Button { openResult = r } label: {
            HStack(spacing: 14) {
                Circle().fill(Theme.color(store.review(for: r).overall)).frame(width: 12, height: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Last check").font(.caption).foregroundStyle(Theme.muted)
                    Text(store.review(for: r).title).font(.headline).foregroundStyle(.white)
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

