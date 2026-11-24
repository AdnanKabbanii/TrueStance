import SwiftUI

struct SessionFlowView: View {
    @ObservedObject var hub: SensorHub
    @ObservedObject var store: AlignmentStore
    @StateObject private var session: AlignmentSession
    @Environment(\.dismiss) private var dismiss
    @State private var confirmExit = false

    init(hub: SensorHub, store: AlignmentStore) {
        self.hub = hub
        self.store = store
        _session = StateObject(wrappedValue: AlignmentSession(hub: hub, store: store))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                switch session.step {
                case .checklist:
                    ChecklistStep(session: session)
                        .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
                case .calibrateUp, .calibrateDown:
                    CalibrationStep(session: session, hub: hub)
                        .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
                case .wheel:
                    WheelStep(session: session, hub: hub)
                        .transition(.opacity)
                case .results:
                    if let r = session.result {
                        ResultsView(result: r, onRemeasure: { session.remeasure() }, onDone: close)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.85), value: session.step)
        }
        .background(Theme.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onReceive(hub.$live) { session.update($0) }
        .onDisappear { session.end() }
        .confirmationDialog("Stop this check?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button("Stop and discard", role: .destructive, action: close)
            Button("Keep going", role: .cancel) {}
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                if session.step == .results || session.step == .checklist { close() } else { confirmExit = true }
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Theme.card, in: Circle())
            }
            Spacer()
            StepDots(step: session.step)
            Spacer()
            Button {
                store.voiceEnabled.toggle()
                Feedback.shared.voiceEnabled = store.voiceEnabled
            } label: {
                Image(systemName: store.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.headline)
                    .foregroundStyle(store.voiceEnabled ? Theme.green : Theme.faint)
                    .frame(width: 40, height: 40)
                    .background(Theme.card, in: Circle())
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private func close() {
        session.end()
        dismiss()
    }
}

struct StepDots: View {
    let step: AlignmentSession.Step

    private var index: Int {
        switch step {
        case .checklist: 0
        case .calibrateUp, .calibrateDown: 1
        case .wheel: 2
        case .results: 3
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { i in
                Capsule()
                    .fill(i <= index ? Theme.green : Color.white.opacity(0.15))
                    .frame(width: i == index ? 26 : 8, height: 8)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: index)
    }
}

struct ChecklistStep: View {
    @ObservedObject var session: AlignmentSession

    var body: some View {
        VStack(spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Before you start").font(.largeTitle.bold())
                    Text("Small things here make a big difference to accuracy. Tap each one when it's done.")
                        .foregroundStyle(Theme.muted)
                        .padding(.bottom, 6)
                    ForEach(Array(AlignmentSession.checklistItems.enumerated()), id: \.offset) { i, item in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { session.checked[i].toggle() }
                            Feedback.shared.tick()
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: item.icon)
                                    .font(.title3)
                                    .foregroundStyle(session.checked[i] ? Theme.green : Theme.muted)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.title).font(.headline).foregroundStyle(.white)
                                    Text(item.detail).font(.caption).foregroundStyle(Theme.muted)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: session.checked[i] ? "checkmark.circle.fill" : "circle")
                                    .font(.title2)
                                    .foregroundStyle(session.checked[i] ? Theme.green : Theme.faint)
                                    .symbolEffect(.bounce, value: session.checked[i])
                            }
                            .card(highlight: session.checked[i] ? Theme.green.opacity(0.6) : nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            HoldMethodPicker(useBar: Binding(get: { session.useBar }, set: { session.setUseBar($0) }))
                .padding(.horizontal, 20)
            Button {
                session.begin()
            } label: {
                Text(session.allChecked ? "Start calibration" : "Tick all items to continue")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!session.allChecked)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .animation(.easeInOut, value: session.allChecked)
        }
    }
}

struct HoldMethodPicker: View {
    @Binding var useBar: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How will you hold the phone?").font(.headline)
            HStack(spacing: 10) {
                option(false, "iphone.gen3", "On the rim", "Flat rims")
                option(true, "ruler", "On a bar", "Deep or stepped rims")
            }
            Text(useBar
                 ? "Any straight bar longer than the rim: a ruler, a level or a straight board. It must touch the metal rim edge at both ends."
                 : "If your rims are deep-dished, stepped, or the tyre sticks out past the rim edge, choose On a bar.")
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .card()
    }

    private func option(_ value: Bool, _ icon: String, _ title: String, _ note: String) -> some View {
        let selected = useBar == value
        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { useBar = value }
            Feedback.shared.tick()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title2)
                Text(title).font(.subheadline.bold())
                Text(note).font(.caption2).foregroundStyle(Theme.muted)
            }
            .foregroundStyle(selected ? Theme.green : .white)
            .frame(maxWidth: .infinity, minHeight: 86)
            .background(selected ? Theme.green.opacity(0.12) : Theme.cardRaised,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? Theme.green : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

struct CalibrationStep: View {
    @ObservedObject var session: AlignmentSession
    @ObservedObject var hub: SensorHub

    private var faceUp: Bool { session.step == .calibrateUp }

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text("Calibrate").font(.largeTitle.bold())
                Text(faceUp ? "Step 1 of 2" : "Step 2 of 2").foregroundStyle(Theme.muted)
            }
            .padding(.top, 10)
            Spacer()
            FlipIllustration(faceUp: faceUp)
                .id(faceUp)
            Spacer()
            GuidanceCard(guidance: session.guidance)
            CaptureRing(progress: progress, active: session.poseOK, tone: session.poseOK ? Theme.green : Theme.faint)
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 20)
    }

    private var progress: Double {
        if case .collecting(_, let p) = hub.captureState { return p }
        return 0
    }
}

struct GuidanceCard: View {
    let guidance: Guidance

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Theme.color(guidance.tone))
                .frame(width: 30)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 4) {
                Text(guidance.title).font(.title3.bold())
                Text(guidance.detail).font(.callout).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(highlight: guidance.tone == .warn ? Theme.amber.opacity(0.7) : (guidance.tone == .ok ? Theme.green.opacity(0.5) : nil))
        .animation(.easeInOut(duration: 0.25), value: guidance)
    }

    private var icon: String {
        switch guidance.tone {
        case .info: "info.circle.fill"
        case .ok: "checkmark.circle.fill"
        case .warn: "exclamationmark.triangle.fill"
        }
    }
}

struct WheelStep: View {
    @ObservedObject var session: AlignmentSession
    @ObservedObject var hub: SensorHub

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.largeTitle.bold())
                        .contentTransition(.opacity)
                    Text(verbatim: session.isClosingStep ? "Final check · repeat the first wheel" : "Wheel \((session.wheelIndex ?? 0) + 1) of 4")
                        .foregroundStyle(session.isClosingStep ? Theme.green : Theme.muted)
                }
                Spacer()
            }
            .padding(.top, 6)

            HStack(spacing: 16) {
                CarDiagram(current: session.currentWheel, completed: session.completedWheels,
                           from: session.justCaptured == nil ? session.previousWheel : nil,
                           repeatCurrent: session.isClosingStep,
                           walking: session.walking && session.justCaptured == nil,
                           walkProgress: session.walkProgress)
                    .frame(maxHeight: 280)
                ZStack {
                    if session.walking && session.justCaptured == nil, let to = session.currentWheel {
                        WalkPanel(to: to, progress: session.walkProgress, closing: session.isClosingStep)
                            .transition(.asymmetric(insertion: .scale(scale: 0.8).combined(with: .opacity),
                                                    removal: .move(edge: .bottom).combined(with: .opacity)))
                    } else {
                        VStack(spacing: 18) {
                            RimIllustration(active: session.poseOK, useBar: session.useBar, upright: session.pass == 1)
                            CaptureRing(progress: progress, active: session.poseOK,
                                        tone: session.justCaptured != nil ? Theme.green : (session.poseOK ? Theme.green : Theme.faint))
                        }
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                }
                .animation(.spring(response: 0.5, dampingFraction: 0.75), value: session.walking)
            }

            if session.isClosingStep && session.justCaptured == nil {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.title2)
                        .foregroundStyle(Theme.green)
                        .symbolEffect(.pulse)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Why measure it twice?").font(.headline)
                        Text("Your phone's motion sensor drifts a little as you walk. Measuring the first wheel again shows exactly how much, so TrueStance can remove it from every wheel.")
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(highlight: Theme.green.opacity(0.5))
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            GuidanceCard(guidance: capturedGuidance ?? session.guidance)

            if session.justCaptured == nil && !session.walking {
                HStack(spacing: 10) {
                    StatusChip(text: session.pass == 0 ? "Position 1 of 2" : "Position 2 of 2",
                               color: session.pass == 0 ? Theme.muted : Theme.green)
                    Spacer()
                    if session.contactFailed && !session.useBar {
                        Button {
                            withAnimation { session.setUseBar(true) }
                        } label: {
                            Label("Use a bar", systemImage: "ruler")
                                .font(.subheadline.bold())
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.amber)
                        .foregroundStyle(.black)
                    } else {
                        Toggle(isOn: Binding(get: { session.useBar }, set: { v in withAnimation { session.setUseBar(v) } })) {
                            Text("Using a bar").font(.subheadline)
                        }
                        .toggleStyle(.switch)
                        .tint(Theme.green)
                        .fixedSize()
                    }
                }
                .transition(.opacity)
            }

            if let c = session.liveCamber, session.poseOK {
                HStack {
                    Text("Camber now").foregroundStyle(Theme.muted)
                    Spacer()
                    Text("\(signed(c))°")
                        .font(.title2.monospacedDigit().bold())
                        .contentTransition(.numericText(value: c))
                }
                .card()
                .transition(.opacity)
            }
            Spacer(minLength: 0)
            Text("Walk around the car: FL → FR → RR → RL → back to FL")
                .font(.caption)
                .foregroundStyle(Theme.faint)
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 20)
        .animation(.easeInOut(duration: 0.25), value: session.poseOK)
    }

    private var title: String {
        guard let i = session.wheelIndex else { return "" }
        return i == 4 ? "Front left, again" : AlignmentSession.order[i].title
    }

    private var capturedGuidance: Guidance? {
        guard let w = session.justCaptured else { return nil }
        if session.isClosingStep {
            return Guidance(title: "All four wheels done", detail: "Working out your results…", tone: .ok)
        }
        if session.wheelIndex == 3 {
            return Guidance(title: "\(w.title) captured", detail: "One last step: back to the front left wheel.", tone: .ok)
        }
        return Guidance(title: "\(w.title) captured", detail: "Nice. Move to the next wheel.", tone: .ok)
    }

    private var progress: Double {
        if session.justCaptured != nil { return 1 }
        if case .collecting(_, let p) = hub.captureState { return p }
        return 0
    }
}
