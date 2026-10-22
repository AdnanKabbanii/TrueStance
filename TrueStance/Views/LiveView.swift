import simd
import SwiftUI

struct LiveView: View {
    @EnvironmentObject var hub: SensorHub
    @State private var ownZero = 0.0
    @State private var cmZero = 0.0

    var body: some View {
        let s = hub.live
        NavigationStack {
            List {
                if !hub.sensorsAvailable {
                    Text("This device has no gyroscope/accelerometer access.")
                        .foregroundStyle(.red)
                }
                Section("Status") {
                    StillBadge(live: s)
                    row("Estimator", s.initialized ? "running" : "waiting for first still period")
                    row("Gyro bias", s.biasValid ? "estimated" : "not yet")
                    row("Transit peak", "\(fmt(s.transitPeakDPS, 1)) °/s")
                }
                Section("Tilt (gravity, 1 s average)") {
                    row("Tilt X", "\(fmt(s.tiltX, 3))°")
                    row("Tilt Y", "\(fmt(s.tiltY, 3))°")
                }
                Section("Heading (gyro only)") {
                    row("Own estimate", "\(fmt(wrapDegrees(s.ownYaw - ownZero), 3))°")
                    row("CoreMotion", "\(fmt(wrapDegrees(s.cmYaw - cmZero), 3))°")
                    Button("Zero headings") {
                        ownZero = s.ownYaw
                        cmZero = s.cmYaw
                    }
                }
                Section("Raw") {
                    row("Accel (g)", "\(fmt(s.accel.x, 4))  \(fmt(s.accel.y, 4))  \(fmt(s.accel.z, 4))")
                    row("|a| (g)", fmt(simd_length(s.accel), 5))
                    row("Gyro (°/s)", "\(fmt(s.gyroDPS.x, 3))  \(fmt(s.gyroDPS.y, 3))  \(fmt(s.gyroDPS.z, 3))")
                    row("Bias (°/s)", "\(fmt(s.biasDPS.x, 4))  \(fmt(s.biasDPS.y, 4))  \(fmt(s.biasDPS.z, 4))")
                    row("Bias Z (°/h)", fmt(s.biasDPS.z * 3600, 1))
                }
                Section("Sample rates (Hz)") {
                    row("Accel / Gyro / Motion",
                        "\(fmt(s.accelHz, 0)) / \(fmt(s.gyroHz, 0)) / \(fmt(s.motionHz, 0))")
                    row("Device", DeviceInfo.model)
                }
                Section {
                    Button("Reset estimator", role: .destructive) { hub.resetEstimator() }
                } footer: {
                    Text("Re-learns gravity and gyro bias. Don't use during a loop.")
                }
            }
            .navigationTitle("Live sensors")
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k)
            Spacer()
            Text(v).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}
