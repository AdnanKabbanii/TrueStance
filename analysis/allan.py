import argparse
import math
import sys

import numpy as np


RAD2DEG = 180.0 / math.pi


def load(path):
    gyro, accel, header = [], [], []
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("#"):
                header.append(line[1:].strip())
                continue
            kind = line[:2]
            if kind == "G,":
                p = line.split(",")
                gyro.append((float(p[1]), float(p[2]), float(p[3]), float(p[4])))
            elif kind == "A,":
                p = line.split(",")
                accel.append((float(p[1]), float(p[2]), float(p[3]), float(p[4])))
    return np.array(gyro), np.array(accel), header


def overlapping_adev(rate, fs, n_taus=60):
    n = len(rate)
    theta = np.concatenate(([0.0], np.cumsum(rate))) / fs
    max_m = n // 3
    ms = np.unique(np.logspace(0, math.log10(max_m), n_taus).astype(int))
    taus, adevs = [], []
    for m in ms:
        tau = m / fs
        d = theta[2 * m:] - 2 * theta[m:-m] + theta[:-2 * m]
        avar = np.sum(d * d) / (2 * tau * tau * (n - 2 * m))
        taus.append(tau)
        adevs.append(math.sqrt(avar))
    return np.array(taus), np.array(adevs)


def value_at(taus, adevs, tau):
    return float(np.exp(np.interp(math.log(tau), np.log(taus), np.log(adevs))))


def analyse(data, fs, scale):
    out = []
    for axis in range(1, 4):
        x = data[:, axis] * scale
        x = x - x.mean()
        taus, ad = overlapping_adev(x, fs)
        i = int(np.argmin(ad))
        out.append(dict(taus=taus, adev=ad, at1=value_at(taus, ad, 1.0),
                        min=float(ad[i]), tau_min=float(taus[i])))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("csv")
    ap.add_argument("--plot", help="write a log-log Allan deviation plot (PNG)")
    ap.add_argument("--transit", type=float, default=25.0,
                    help="seconds the phone spends walking between two wheels")
    args = ap.parse_args()

    gyro, accel, header = load(args.csv)
    if len(gyro) < 1000:
        sys.exit("Not enough gyro samples - record at least 30 minutes for a useful result.")

    for h in header:
        print("#", h)
    dur = gyro[-1, 0] - gyro[0, 0]
    fs = (len(gyro) - 1) / dur
    dt = np.diff(gyro[:, 0])
    print(f"\nDuration {dur / 3600:.2f} h, gyro rate {fs:.1f} Hz "
          f"(dt jitter {dt.std() * 1000:.2f} ms, gaps > 50 ms: {(dt > 0.05).sum()})")

    g = analyse(gyro, fs, RAD2DEG)
    print("\nGYRO")
    print(f"{'axis':>5} {'mean bias deg/h':>14} {'ARW deg/sqrt(h)':>10} {'bias inst. deg/h':>15} {'@ tau s':>8}")
    arws = []
    for name, r, col in zip("xyz", g, range(1, 4)):
        arw = r["at1"] * 60.0
        bi = r["min"] / 0.664 * 3600.0
        arws.append(arw)
        print(f"{name:>5} {gyro[:, col].mean() * RAD2DEG * 3600:14.1f} {arw:10.3f} {bi:15.2f} {r['tau_min']:8.0f}")

    fs_a = (len(accel) - 1) / (accel[-1, 0] - accel[0, 0])
    a = analyse(accel, fs_a, 1.0)
    print("\nACCEL")
    print(f"{'axis':>5} {'noise @1s mg':>13} {'~tilt deg':>9} {'bias inst. mg':>14} {'~tilt deg':>9}")
    for name, r in zip("xyz", a):
        n1 = r["at1"] * 1000
        bi = r["min"] / 0.664 * 1000
        print(f"{name:>5} {n1:13.4f} {n1 * 0.0573:9.5f} {bi:14.4f} {bi * 0.0573:9.5f}")

    arw_z = arws[2]
    t = args.transit
    walk = arw_z / 60.0 * math.sqrt(t)
    print(f"\nTOE IMPLICATION (Z axis, transit {t:.0f} s):")
    print(f"  random-walk heading error per transit ~ {walk:.4f} deg (1sigma)")
    verdict = "GO" if walk <= 0.02 else "MARGINAL" if walk <= 0.04 else "NO-GO"
    print(f"  sensor-only verdict for +/-0.05 deg toe: {verdict}")

    if args.plot:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 5))
        for name, r in zip("xyz", g):
            ax1.loglog(r["taus"], r["adev"] * 3600, label=f"gyro {name}")
        ax1.set_xlabel("tau (s)"); ax1.set_ylabel("Allan dev (deg/h)"); ax1.grid(True, which="both", alpha=.3)
        ax1.legend(); ax1.set_title("Gyroscope")
        for name, r in zip("xyz", a):
            ax2.loglog(r["taus"], r["adev"] * 1000, label=f"accel {name}")
        ax2.set_xlabel("tau (s)"); ax2.set_ylabel("Allan dev (mg)"); ax2.grid(True, which="both", alpha=.3)
        ax2.legend(); ax2.set_title("Accelerometer")
        fig.tight_layout()
        fig.savefig(args.plot, dpi=120)
        print(f"\nPlot written to {args.plot}")


if __name__ == "__main__":
    main()
