# TrueStance Phase 0

iOS app (SwiftUI, CoreMotion, iOS 17+, iPhone only) for measuring whether an iPhone's
accelerometer and gyro can support ±0.05° camber and toe measurements.

| Tab | Purpose | Pass |
|---|---|---|
| Live | Raw sensors, tilt, heading, stillness, gyro bias, sample rates | |
| Flip | Capture, turn the phone 180°, capture again: surface tilt and sensor offset | σ ≤ 0.02° over 5+ pairs |
| Loop | Heading loop S1 → … → SN → S1 with closure correction | σ ≤ 0.03° over 5+ loops |
| Record | 100 Hz raw CSV logging, timed static runs, markers | |
| Files | Share or delete recordings and `results.csv` | |

## Layout

```
TrueStance.xcodeproj  Xcode 16+ project with a synchronized TrueStance/ folder
TrueStance/           app source
Config/Info.plist     extra Info.plist keys
analysis/allan.py     Allan deviation of a static recording
analysis/sim_loop.py  simulation of the Loop algorithm
codemagic.yaml        signed build and TestFlight upload on Codemagic
.github/workflows/    unsigned compile check on GitHub Actions
```

## Building

Push to a private GitHub repo. The GitHub Actions workflow compiles the app on every push.

### Codemagic (no Mac needed)

The free tier gives 500 Mac mini M2 minutes per month.

1. On developer.apple.com, register an App ID (for example `com.yourcompany.truestance`).
   Replace `com.CHANGEME.truestance` with it in `project.pbxproj` (two places) and `codemagic.yaml`.
2. In App Store Connect, create the app. Copy its Apple ID into `APP_STORE_APPLE_ID` in `codemagic.yaml`.
3. In App Store Connect, go to Users and Access, then Integrations, and create an API key with the App Manager role.
   Keep the Issuer ID, the Key ID and the `.p8` file.
4. In Codemagic, add the repo and add the API key under Team integrations as `TrueStance ASC Key`.
   Under Code signing identities, generate an Apple Distribution certificate (keep the `.p12`) and fetch the App Store profile.
5. In TestFlight, create an internal testing group that includes you.
6. Push to `main`. Install the build from the TestFlight app.

### Xcode Cloud (needs a Mac once)

Xcode Cloud is included with the developer membership (25 hours per month). Apple requires the first workflow to be set up in Xcode:

1. Open the project in Xcode 16+ and set the team and bundle ID.
2. In the Report navigator, open Cloud, click Get Started and connect GitHub. Add a TestFlight post-action.

After that, every push builds and uploads to TestFlight.
Choose one service only. Running both would upload duplicate builds with clashing build numbers.

## Tests

- **Static:** In the Record tab, record for 2–6 h with the phone flat, plugged in, in Airplane Mode and untouched. Then run
  `python analysis/allan.py <file.csv> --plot allan.png`.
- **Flip:** Use a straight edge taped to a table. Do 10 pairs.
- **Loop:** Use 2–4 straight edges taped to the floor a few metres apart. Keep the phone pointing the same way the whole time
  and keep each walk under 20 s. Do 10 loops with a recording running.

## Simulation results

These come from `analysis/sim_loop.py`, with ARW 0.2°/√h, 2°/h bias wander, ±15° hand wobble and walking bounce:

| Case | σ | max |
|---|---|---|
| 20 s walks | 0.014° | 0.043° |
| 40 s walks | 0.032° | 0.076° |
| ARW 0.4°/√h | 0.023° | 0.056° |

## CSV format

`t` is the CoreMotion timestamp, in seconds since boot.

| Row | Fields |
|---|---|
| `A` | `t, ax, ay, az`: raw accelerometer (g) |
| `G` | `t, gx, gy, gz`: raw gyro (rad/s, bias included) |
| `M` | `t, qw, qx, qy, qz, rx, ry, rz, grx, gry, grz, ux, uy, uz`: CoreMotion attitude, corrected rate, gravity, user acceleration |
| `E` | `t, "text"`: event or marker |
| `C` | `t, label, qw, qx, qy, qz, cmYawDeg, downX, downY, downZ, tiltNoiseDeg, peakDPS, rotDeg, samples`: capture |
