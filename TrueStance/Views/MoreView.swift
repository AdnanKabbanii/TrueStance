import SwiftUI

struct MoreView: View {
    @EnvironmentObject private var store: AlignmentStore
    @EnvironmentObject private var pro: ProStore
    @AppStorage("developerMode") private var developerMode = false
    @State private var versionTaps = 0
    @State private var showPaywall = false
    @State private var note: String?

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        NavigationStack {
            List {
                proSection
                remindersSection
                aboutSection
                if pro.isTestBuild { testingSection }
                if developerMode { developerSection }
            }
            .navigationTitle("More")
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .alert("TrueStance", isPresented: Binding(get: { note != nil },
                                                      set: { if !$0 { note = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(note ?? "")
            }
        }
    }

    private var proSection: some View {
        Section {
            if pro.isPro {
                Label("TrueStance Pro unlocked", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Theme.green)
            } else {
                Button { showPaywall = true } label: {
                    HStack {
                        Label("Unlock TrueStance Pro", systemImage: "lock.open.fill")
                        Spacer()
                        if let price = pro.product?.displayPrice {
                            Text(price).foregroundStyle(Theme.muted)
                        }
                    }
                }
                Button("Restore purchases") {
                    Task {
                        await pro.restore()
                        if let m = pro.message { note = m; pro.message = nil }
                    }
                }
            }
        } footer: {
            if !pro.isPro {
                Text("Your first full check is free. Pro adds unlimited checks, before and after, PDF reports, multiple cars and reminders.")
            }
        }
    }

    private var remindersSection: some View {
        Section {
            Toggle("Re-check every 6 months", isOn: Binding(
                get: { store.recheckReminder },
                set: { setRecheck($0) }))
            ForEach(CarEventKind.allCases) { kind in
                Button { log(kind) } label: { Label(kind.title, systemImage: kind.icon) }
            }
        } header: {
            Text(pro.isPro ? "Reminders" : "Reminders · Pro")
        } footer: {
            Text("Tap an event and TrueStance will remind you to re-check your alignment a little later.")
        }
    }

    private var aboutSection: some View {
        Section("About") {
            NavigationLink("How accurate is it?") { AccuracyView() }
            NavigationLink("Privacy") { PrivacyView() }
            Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            HStack {
                Text("Version")
                Spacer()
                Text(version).foregroundStyle(Theme.muted)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                versionTaps += 1
                if versionTaps >= 5 {
                    developerMode.toggle()
                    versionTaps = 0
                }
            }
        }
    }

    private var testingSection: some View {
        Section {
            Toggle("Unlock Pro for testing", isOn: Binding(get: { pro.testUnlock }, set: { pro.setTestUnlock($0) }))
                .tint(Theme.green)
            Button("Reset free check") {
                store.resetFreeCheck()
                note = "Your free check is available again."
            }
        } header: {
            Text("Testing")
        } footer: {
            Text("Only shown in TestFlight and development builds. App Store customers never see this.")
        }
    }

    private var developerSection: some View {
        Section {
            NavigationLink("Sensor lab") { LabView() }
        } header: {
            Text("Developer")
        } footer: {
            Text("Tap the version number five times to hide this again.")
        }
    }

    private func setRecheck(_ on: Bool) {
        guard pro.isPro else { showPaywall = true; return }
        Task {
            let ok = await store.setRecheckReminder(on)
            if !ok { note = "Notifications are off for TrueStance. Turn them on in Settings to get reminders." }
        }
    }

    private func log(_ kind: CarEventKind) {
        guard pro.isPro else { showPaywall = true; return }
        Task {
            let ok = await store.log(kind)
            note = ok
                ? "Noted. We'll remind you in about \(Int(kind.delayDays)) days to re-check."
                : "Notifications are off for TrueStance. Turn them on in Settings to get reminders."
        }
    }
}
