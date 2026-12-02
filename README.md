# TrueStance

iOS app (SwiftUI, CoreMotion, iOS 17+, iPhone only) that checks a car's camber and toe with the iPhone's
accelerometer and gyro. You place the phone on each wheel in turn, and the app compares the readings with the
car's own alignment specs.

The app has three tabs: Align (vehicles and the guided check), History (past checks) and More.

## Lab

The hidden Lab holds the sensor tests used to find out whether an iPhone can reach ±0.05° accuracy.

| Tool | Purpose | Pass |
|---|---|---|
| Live | Raw sensors, tilt, heading, stillness, gyro bias, sample rates | |
| Flip | Capture, turn the phone 180°, capture again: surface tilt and sensor offset | σ ≤ 0.02° over 5+ pairs |
| Loop | Heading loop S1 → … → SN → S1 with closure correction | σ ≤ 0.03° over 5+ loops |
| Record | 100 Hz raw CSV logging, timed static runs, markers | |
| Files | Share or delete recordings and `results.csv` | |

## Release setup

- **Pro unlock:** a non-consumable in-app purchase with product ID `com.kabbani.truestance.pro`. Create it in App Store Connect
  (Monetization, In-App Purchases) and submit it with the first build. For local testing select `Config/Products.storekit`
  under Edit Scheme, Run, Options, StoreKit Configuration.
- **Free tier:** one full check. Pro adds unlimited checks, before and after, PDF reports, toe in mm, repeatability,
  multiple cars and reminders.
- **Built-in specs:** `TrueStance/Alignment/specs.json` is empty on purpose. Add only entries you have verified against a
  published source, each with a `source`. See `SpecEntry` for the format.
- **Privacy policy:** `docs/privacy-policy.md`. Host it and add the URL and a support email in App Store Connect.
- **Developer tools:** the Lab is hidden. Tap the version number in More five times to show it.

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

The GitHub Actions workflow compiles the app on every push. To build it yourself, open the project in Xcode 16+,
set your own team and bundle ID, and run on an iPhone (the motion sensors are not available in the Simulator).

The bundle ID, team and App Store Connect IDs below belong to the official TrueStance release. If you fork the
project, replace them with your own in the Xcode project and `codemagic.yaml`.

### Codemagic (no Mac needed)

The free tier gives 500 Mac mini M2 minutes per month.

1. Bundle ID `com.kabbani.truestance`, team `D6Y88SC2GX`, App Store Connect Apple ID `6825995514`.
2. The App ID and App Store Connect app record already exist.
3. In App Store Connect, go to Users and Access, then Integrations, and create an API key with the App Manager role.
   Keep the Issuer ID, the Key ID and the `.p8` file.
4. In Codemagic, add the repo and add the API key under Team integrations as `TrueStance`.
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

## Contributing

Pull requests need a passing GitHub Actions build.

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Adnan Kabbani.
