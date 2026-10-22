import AVFoundation
import AudioToolbox
import UIKit

final class Feedback {
    static let shared = Feedback()

    var voiceEnabled = true
    private let synth = AVSpeechSynthesizer()
    private var lastSpoken = ""
    private var lastSpokenAt = Date.distantPast

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers, .mixWithOthers])
    }

    func say(_ text: String, force: Bool = false) {
        guard voiceEnabled else { return }
        if !force, text == lastSpoken, Date().timeIntervalSince(lastSpokenAt) < 6 { return }
        lastSpoken = text
        lastSpokenAt = Date()
        try? AVAudioSession.sharedInstance().setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.rate = 0.5
        synth.speak(u)
    }

    func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioServicesPlaySystemSound(1057)
    }

    func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    func tick() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
