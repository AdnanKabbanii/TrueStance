import Foundation
import simd
import UIKit

struct Guidance: Equatable {
    enum Tone { case info, ok, warn }

    var title: String
    var detail: String
    var tone: Tone = .info
}

final class AlignmentSession: ObservableObject {
    enum Step: Equatable {
        case checklist
        case calibrateUp
        case calibrateDown
        case wheel(Int)
        case results
    }

    static let order: [WheelPosition] = [.frontLeft, .frontRight, .rearRight, .rearLeft, .frontLeft]

    static let checklistItems: [(icon: String, title: String, detail: String)] = [
        ("road.lanes", "Flat, level ground", "A garage floor or flat driveway. Slopes change camber."),
        ("gauge.with.needle", "Tyre pressures set", "Use the pressures on the driver's door sticker."),
        ("steeringwheel", "Steering wheel straight", "Roll the car forward a metre and stop with the wheel centred."),
        ("circle.dashed", "Rim edges clean", "Wipe the outer metal edge of each rim. Avoid kerb-rashed spots."),
        ("iphone.gen3", "Phone case removed", "Cases and camera bumps tilt the phone."),
    ]

    @Published private(set) var step: Step = .checklist
    @Published var checked: [Bool] = Array(repeating: false, count: AlignmentSession.checklistItems.count)
    @Published private(set) var guidance = Guidance(title: "", detail: "")
    @Published private(set) var poseOK = false
    @Published private(set) var readings: [WheelReading] = []
    @Published private(set) var calibration: Calibration?
    @Published private(set) var result: AlignmentResult?
    @Published private(set) var justCaptured: WheelPosition?
    @Published private(set) var liveCamber: Double?
    @Published private(set) var walking = false
    @Published private(set) var walkProgress: Double?
    @Published private(set) var pass = 0
    @Published private(set) var contactFailed = false

    private weak var hub: SensorHub?
    private let store: AlignmentStore
    private let spatial = SpatialTracker()
    private var capturing = false
    private var faceUpZ = 0.0
    private var floorTilt = 0.0
    private var pauseUntil = Date.distantPast
    private var arrived = false
    private var firstCapture: Capture?
    private let camberAgreement = 0.15
    private let headingAgreement = 0.25

    private let verticalTolerance = sin(12 * Double.pi / 180)
    private let headingTolerance = 35.0

    init(hub: SensorHub, store: AlignmentStore) {
        self.hub = hub
        self.store = store
        Feedback.shared.voiceEnabled = store.voiceEnabled
    }

    var allChecked: Bool { checked.allSatisfy { $0 } }

    var useBar: Bool { store.useBar }

    func setUseBar(_ on: Bool) {
        store.useBar = on
        contactFailed = false
        guard case .wheel(let i) = step else { return }
        cancelCapture()
        pass = 0
        firstCapture = nil
        let text = placement(i)
        guidance = Guidance(title: text.title, detail: text.detail)
        Feedback.shared.say(text.voice, force: true)
    }

    var currentWheel: WheelPosition? {
        if case .wheel(let i) = step { return Self.order[i] }
        return nil
    }

    var wheelIndex: Int? {
        if case .wheel(let i) = step { return i }
        return nil
    }

    var completedWheels: Set<WheelPosition> { Set(readings.map(\.position)) }

    var previousWheel: WheelPosition? {
        guard let i = wheelIndex, i > 0 else { return nil }
        return Self.order[i - 1]
    }

    var isClosingStep: Bool { wheelIndex == 4 }

    func begin() {
        UIApplication.shared.isIdleTimerDisabled = true
        spatial.start()
        go(.calibrateUp)
    }

    func restart() {
        cancelCapture()
        readings = []
        result = nil
        calibration = nil
        checked = Array(repeating: false, count: Self.checklistItems.count)
        go(.checklist)
    }

    func remeasure() {
        cancelCapture()
        readings = []
        result = nil
        go(.wheel(0))
    }

    func end() {
        cancelCapture()
        spatial.stop()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func update(_ live: LiveSnapshot) {
        guard Date() >= pauseUntil else { return }
        let down = simd_normalize(live.accel)
        switch step {
        case .checklist, .results:
            return
        case .calibrateUp:
            updateCalibration(live: live, down: down, faceUp: true)
        case .calibrateDown:
            updateCalibration(live: live, down: down, faceUp: false)
        case .wheel(let i):
            updateWheel(i, live: live, down: down)
        }
    }

    private func go(_ next: Step) {
        step = next
        poseOK = false
        liveCamber = nil
        arrived = false
        walkProgress = nil
        pass = 0
        firstCapture = nil
        contactFailed = false
        if case .wheel(let i) = next { walking = i > 0 } else { walking = false }
        switch next {
        case .checklist:
            guidance = Guidance(title: "Before you start", detail: "Tick each item once it's done.")
        case .calibrateUp:
            guidance = Guidance(title: "Lay the phone face up", detail: "Put it flat on the floor next to the car, screen up. Let go.")
            Feedback.shared.say("First, a quick calibration. Lay the phone flat on the floor, screen up, and let go.", force: true)
        case .calibrateDown:
            guidance = Guidance(title: "Now flip it face down", detail: "Same spot, screen facing the floor. Let go.")
            Feedback.shared.say("Now flip it over, face down, on the same spot.", force: true)
        case .wheel(let i) where i == 4:
            guidance = Guidance(title: "Back to the first wheel",
                                detail: "Measure the front left wheel once more. Comparing it with the first reading lets TrueStance cancel sensor drift.")
            Feedback.shared.say("Last step. Go back to the front left wheel, the one you started with, and measure it again. This lets the app cancel sensor drift.", force: true)
        case .wheel(let i):
            let text = placement(i)
            guidance = Guidance(title: wheelTitle(i), detail: text.detail)
            Feedback.shared.say(walkPrompt(i) + " " + text.voice, force: true)
        case .results:
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func placement(_ i: Int) -> (title: String, detail: String, voice: String) {
        let wheel = Self.order[i].title.lowercased()
        switch (useBar, pass) {
        case (false, 0):
            return ("Phone sideways on the rim",
                    "Hold the phone sideways at the top of the \(wheel) wheel. Rest its back only on the metal rim edge, not the tyre or the spokes.",
                    "Hold the phone sideways at the top of the wheel, with its back resting only on the metal rim edge, and keep still.")
        case (false, _):
            return ("Now turn it upright",
                    "Turn the phone upright and press it on the rim edge at the top again. This checks it's sitting flat.",
                    "Now turn the phone upright and press it on the rim edge again.")
        case (true, 0):
            return ("Bar across the rim",
                    "Lay the bar across the \(wheel) rim from edge to edge, touching the metal at both ends. Hold the phone flat on the bar.",
                    "Lay the bar across the rim, touching the metal edge at both ends, and hold the phone flat on it.")
        case (true, _):
            return ("Now turn the bar upright",
                    "Turn the bar so it runs top to bottom across the rim, then hold the phone flat on it again.",
                    "Now turn the bar upright, top to bottom across the rim, and hold the phone on it again.")
        }
    }

    private func wheelTitle(_ i: Int) -> String {
        i == 4 ? "Front left again" : Self.order[i].title
    }

    private func walkPrompt(_ i: Int) -> String {
        switch i {
        case 0: "Go to the front left wheel."
        case 1: "Walk around the front of the car to the front right wheel."
        case 2: "Walk along the car to the rear right wheel."
        case 3: "Walk around the back of the car to the rear left wheel."
        default: "Last one. Go back to the front left wheel to close the loop."
        }
    }

    private func updateCalibration(live: LiveSnapshot, down: Vec3, faceUp: Bool) {
        let ok = faceUp ? down.z < -0.97 : down.z > 0.97
        poseOK = ok
        if !ok {
            cancelCapture()
            if faceUp && down.z > 0.9 {
                setGuidance("Screen is facing down", "Turn it over so the screen faces up.", .warn)
            } else if !faceUp && down.z < -0.9 {
                setGuidance("Screen is facing up", "Flip the phone over so the screen faces the floor.", .warn)
            } else {
                setGuidance(faceUp ? "Lay the phone face up" : "Now flip it face down",
                            "Put it flat on the floor and let go.", .info)
            }
            return
        }
        if !live.initialized {
            setGuidance("Hold on…", "Learning your phone's sensors. Don't touch it.", .ok)
            return
        }
        setGuidance("Don't touch it", "Measuring…", .ok)
        startCapture(label: faceUp ? "cal_up" : "cal_down", strict: true) { [weak self] c in
            self?.finishCalibration(c, faceUp: faceUp)
        }
    }

    private func finishCalibration(_ c: Capture, faceUp: Bool) {
        if faceUp {
            guard c.down.z < -0.97 else { return retry("Phone moved", "Lay it flat, screen up, and let go.") }
            faceUpZ = c.accelMean.z
            floorTilt = acos(min(1, abs(c.down.z))) * degPerRad
            Feedback.shared.success()
            pause(0.8) { self.go(.calibrateDown) }
        } else {
            guard c.down.z > 0.97 else { return retry("Phone moved", "Lay it flat, screen down, and let go.") }
            let bias = (faceUpZ + c.accelMean.z) / 2
            guard abs(bias) < 0.06 else {
                Feedback.shared.warning()
                Feedback.shared.say("Calibration didn't work. Try a firmer, flatter spot.", force: true)
                pause(1.5) { self.go(.calibrateUp) }
                return
            }
            calibration = Calibration(accelBiasZ: bias, floorTiltDeg: floorTilt, date: Date())
            Feedback.shared.success()
            if floorTilt > 0.6 {
                Feedback.shared.say("Heads up: the floor is sloped by about \(fmt(floorTilt, 1)) degrees. Camber may be off.", force: true)
            }
            pause(floorTilt > 0.6 ? 4 : 1) { self.go(.wheel(0)) }
        }
    }

    private func updateWheel(_ i: Int, live: LiveSnapshot, down: Vec3) {
        let pos = Self.order[i]
        let move = movementStatus(i)
        walkProgress = move.progress
        let onRim = abs(down.z) <= verticalTolerance
        if !arrived {
            if let problem = move.problem {
                walking = i > 0
                poseOK = false
                cancelCapture()
                return setGuidance(problem.0, problem.1, onRim ? .warn : .info)
            }
            if !onRim {
                walking = i > 0
                poseOK = false
                return setGuidance(i == 0 ? "Go to the front left wheel" : "Walk to the \(pos.title.lowercased()) wheel",
                                   placement(i).detail, .info)
            }
            arrived = true
            walking = false
        }
        guard live.initialized else {
            setGuidance("Set the phone down for a moment", "It needs a few seconds of stillness to warm up.", .warn)
            return
        }
        if down.z < -0.5 {
            poseOK = false
            cancelCapture()
            return setGuidance("Stand the phone up", "Press its back flat against the rim, not lying on top of it.", .warn)
        }
        if down.z > 0.5 {
            poseOK = false
            cancelCapture()
            return setGuidance("Screen is facing down", "Turn it so the screen faces you and the back touches the rim.", .warn)
        }
        if abs(down.z) > verticalTolerance {
            poseOK = false
            cancelCapture()
            return setGuidance(useBar ? "Press it flat on the bar" : "Press it flat on the rim",
                               useBar ? "The phone is leaning. Hold it flat against the bar, and keep the bar touching the rim at both ends."
                                      : "The phone is leaning. Its back must rest on the metal rim edge.", .warn)
        }
        if let problem = move.problem {
            poseOK = false
            cancelCapture()
            return setGuidance(problem.0, problem.1, .warn)
        }
        if let problem = headingProblem(i, headingDeg: normalHeading(live.q)) {
            poseOK = false
            cancelCapture()
            return setGuidance(problem.0, problem.1, .warn)
        }
        if pass == 1, let first = firstCapture, inPlaneTurn(from: first.down, to: down) < 60 {
            poseOK = false
            cancelCapture()
            let text = placement(i)
            return setGuidance(text.title, text.detail, .info)
        }
        poseOK = true
        liveCamber = calibration.map { AlignmentMath.camber(accelMean: live.accel, biasZ: $0.accelBiasZ) }
        setGuidance(pass == 0 ? "Hold still" : "Hold still, second position",
                    useBar ? "Keep the phone flat on the bar." : "Keep the phone pressed on the \(pos.title.lowercased()) rim edge.", .ok)
        startCapture(label: "wheel_\(i)_\(pos.short)_\(pass)", strict: false) { [weak self] c in
            self?.finishWheel(i, capture: c)
        }
    }

    private func movementStatus(_ i: Int) -> (problem: (String, String)?, progress: Double?) {
        guard i > 0, spatial.available, spatial.running,
              let last = readings.last, let lx = last.spatialX, let lz = last.spatialZ else { return (nil, nil) }
        guard let here = spatial.recentPosition(within: 10) else {
            return (("Finding your position", "Keep the camera on the back of the phone uncovered for a moment as you walk up to the wheel."), nil)
        }
        let target = Self.order[i]
        let moved = SpatialTracker.horizontalDistance(here, SIMD3(Float(lx), here.y, Float(lz)))
        let needed: Double = target.isFront == last.position.isFront ? 0.9 : 1.6
        let progress = min(1, moved / needed)
        if moved < needed {
            return (("Walk to the \(target.title.lowercased()) wheel",
                     "You're still at the \(last.position.title.lowercased()) wheel. Move around the car first."), progress)
        }
        if i == 4, let first = readings.first, let fx = first.spatialX, let fz = first.spatialZ {
            let fromStart = SpatialTracker.horizontalDistance(here, SIMD3(Float(fx), here.y, Float(fz)))
            if fromStart > 0.8 {
                return (("Go back to the first wheel",
                         "Measure the same front left wheel you started with."), min(progress, 0.9))
            }
        }
        return (nil, 1)
    }

    private func headingProblem(_ i: Int, headingDeg h: Double) -> (String, String)? {
        guard i > 0, let first = readings.first else { return nil }
        let pos = Self.order[i]
        let expected = pos.isLeft ? first.headingDeg : first.headingDeg + 180
        let off = abs(wrapDegrees(h - expected))
        guard off > headingTolerance else { return nil }
        if off > 140 {
            return ("Wrong side?", "This should be the \(pos.title.lowercased()) wheel, with the screen facing away from the car.")
        }
        return ("Face the wheel square-on", "Hold the phone flat on the rim with the screen facing straight out from the car.")
    }

    private func finishWheel(_ i: Int, capture c: Capture) {
        guard abs(c.down.z) < verticalTolerance,
              headingProblem(i, headingDeg: c.normalHeadingDeg) == nil else {
            return retry("Didn't catch that", "Hold the phone flat on the rim and keep it still.")
        }
        let camber = AlignmentMath.camber(accelMean: c.accelMean, biasZ: calibration?.accelBiasZ ?? 0)
        guard abs(camber) < 8 else {
            return retry("That doesn't look like a wheel", "Press the phone's back flat on the rim edge.")
        }
        if movementStatus(i).problem != nil {
            return retry("Move to the next wheel", "Walk to the \(Self.order[i].title.lowercased()) wheel first.")
        }
        if pass == 0 {
            firstCapture = c
            pass = 1
            Feedback.shared.tick()
            let text = placement(i)
            Feedback.shared.say(text.voice, force: true)
            guidance = Guidance(title: text.title, detail: text.detail, tone: .info)
            pause(0.8) {}
            return
        }
        guard let first = firstCapture else { return }
        let firstCamber = AlignmentMath.camber(accelMean: first.accelMean, biasZ: calibration?.accelBiasZ ?? 0)
        let camberGap = abs(camber - firstCamber)
        let headingGap = abs(wrapDegrees(c.normalHeadingDeg - first.normalHeadingDeg))
        guard camberGap <= camberAgreement, headingGap <= headingAgreement else {
            return contactProblem()
        }
        let pos = Self.order[i]
        let here = spatial.recentPosition(within: 10)
        let reading = WheelReading(position: pos,
                                   headingDeg: first.normalHeadingDeg + wrapDegrees(c.normalHeadingDeg - first.normalHeadingDeg) / 2,
                                   rotationDeg: (first.verticalRotationDeg + c.verticalRotationDeg) / 2,
                                   time: (first.time + c.time) / 2,
                                   camberDeg: (firstCamber + camber) / 2,
                                   spatialX: here.map { Double($0.x) }, spatialZ: here.map { Double($0.z) })
        Feedback.shared.success()
        justCaptured = pos

        if i < 4 {
            readings.append(reading)
            Feedback.shared.say("\(pos.title) done.", force: true)
            pause(i == 3 ? 2.2 : 1.4) {
                self.justCaptured = nil
                self.go(.wheel(i + 1))
            }
        } else {
            finishLoop(closing: reading)
        }
    }

    private func contactProblem() {
        contactFailed = true
        pass = 0
        firstCapture = nil
        Feedback.shared.warning()
        if useBar {
            Feedback.shared.say("The two readings don't match. Make sure both ends of the bar touch the metal rim edge, then start this wheel again.", force: true)
            setGuidance("The bar isn't sitting flat",
                        "The two readings don't match. Check both ends of the bar touch the metal rim edge, not the tyre, then try again.", .warn)
        } else {
            Feedback.shared.say("The two readings don't match, so the phone isn't sitting flat. This rim's shape is in the way. Lay a straight bar across the rim and tap use a bar.", force: true)
            setGuidance("The rim's shape is in the way",
                        "The phone isn't sitting flat on the rim edge, so the two readings don't match. Lay a straight bar across the rim, edge to edge, and tap Use a bar.", .warn)
        }
        pause(2.5) {}
    }

    private func inPlaneTurn(from a: Vec3, to b: Vec3) -> Double {
        let angleA = atan2(a.x, a.y) * degPerRad
        let angleB = atan2(b.x, b.y) * degPerRad
        let diff = abs(wrapDegrees(angleB - angleA))
        return min(diff, 180 - diff)
    }

    private func finishLoop(closing: WheelReading) {
        guard let r = AlignmentMath.solve(readings: readings, closing: closing,
                                          profile: store.profile,
                                          floorTiltDeg: calibration?.floorTiltDeg ?? 0) else { return }
        if r.quality == .poor {
            Feedback.shared.warning()
            Feedback.shared.say("The measurements didn't line up. Let's go around once more, a little slower.", force: true)
            pause(3) {
                self.justCaptured = nil
                self.readings = []
                self.go(.wheel(0))
            }
            return
        }
        result = r
        store.add(r)
        let summary: String
        switch store.review(for: r).overall {
        case .good: summary = "All done. Your alignment looks healthy."
        case .marginal: summary = "All done. A couple of things are worth a closer look."
        case .bad: summary = "All done. Your car needs an alignment. The details are on screen."
        }
        Feedback.shared.say(summary, force: true)
        pause(1.2) {
            self.justCaptured = nil
            self.go(.results)
        }
    }

    private func normalHeading(_ q: Quat) -> Double {
        let n = q.act(Vec3(0, 0, 1))
        return atan2(n.y, n.x) * degPerRad
    }

    private func startCapture(label: String, strict: Bool, completion: @escaping (Capture) -> Void) {
        guard !capturing, let hub else { return }
        capturing = true
        hub.capture(label: label, strict: strict) { [weak self] c in
            self?.capturing = false
            completion(c)
        }
    }

    private func cancelCapture() {
        guard capturing else { return }
        capturing = false
        hub?.cancelCapture()
    }

    private func retry(_ title: String, _ detail: String) {
        Feedback.shared.warning()
        Feedback.shared.say(title + ". " + detail, force: true)
        setGuidance(title, detail, .warn)
        pause(2) {}
    }

    private func setGuidance(_ title: String, _ detail: String, _ tone: Guidance.Tone) {
        let g = Guidance(title: title, detail: detail, tone: tone)
        if g != guidance {
            if tone == .warn && guidance.tone != .warn {
                Feedback.shared.say(title + ". " + detail)
            }
            guidance = g
        }
    }

    private func pause(_ seconds: TimeInterval, then action: @escaping () -> Void) {
        pauseUntil = Date().addingTimeInterval(seconds)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { action() }
    }
}
