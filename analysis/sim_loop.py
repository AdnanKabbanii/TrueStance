import argparse
import math

import numpy as np


D2R = math.pi / 180


def qmul(a, b):
    w1, x1, y1, z1 = a
    w2, x2, y2, z2 = b
    return np.array([w1*w2 - x1*x2 - y1*y2 - z1*z2,
                     w1*x2 + x1*w2 + y1*z2 - z1*y2,
                     w1*y2 - x1*z2 + y1*w2 + z1*x2,
                     w1*z2 + x1*y2 - y1*x2 + z1*w2])


def qinv(q):
    return np.array([q[0], -q[1], -q[2], -q[3]])


def qnorm(q):
    return q / np.linalg.norm(q)


def qaxis(angle, axis):
    s = math.sin(angle / 2)
    return np.array([math.cos(angle / 2), *(axis * s)])


def qact(q, v):
    return qmul(qmul(q, np.array([0, *v])), qinv(q))[1:]


def qfromto(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
    c = np.cross(a, b); d = float(np.dot(a, b))
    return qnorm(np.array([1 + d, *c]))


def slerp_identity(q, t):
    if q[0] < 0: q = -q
    ang = 2 * math.acos(min(1.0, q[0]))
    if ang < 1e-12: return np.array([1.0, 0, 0, 0])
    axis = q[1:] / math.sin(ang / 2)
    return qaxis(ang * t, axis)


def euler(yaw, pitch, roll):
    return qmul(qmul(qaxis(yaw, np.array([0, 0, 1.])), qaxis(pitch, np.array([1., 0, 0]))),
                qaxis(roll, np.array([0, 1., 0])))


def twist_z_deg(q):
    return 2 * math.atan2(q[3], q[0]) / D2R


def wrap(a):
    return (a + 180) % 360 - 180


def simulate(rng, true_deg, transit, arw, drift_dph=2.0, fs=100.0, still=6.0):
    stations = [(0.0, 0.2, -0.1), (true_deg, -0.3, 0.25), (0.0, 0.2, -0.1)]
    segs = []
    for i, st in enumerate(stations):
        segs.append(("still", st, st, still))
        if i < len(stations) - 1:
            segs.append(("move", st, stations[i + 1], transit))
    t_all, q_all, ua_all = [], [], []
    t0 = 0.0
    for kind, a, b, dur in segs:
        n = int(dur * fs)
        ph = rng.uniform(0, 2 * math.pi, 6)
        for k in range(n):
            s = k / n
            u = min(max((s - 0.1) / 0.8, 0.0), 1.0)
            u = u * u * (3 - 2 * u)
            yaw, pitch, roll = [(1 - u) * x + u * y for x, y in zip(a, b)]
            ua = np.zeros(3)
            if kind == "move":
                env = math.sin(math.pi * s) ** 2
                tt = k / fs
                yaw += 12 * env * math.sin(2 * math.pi * 0.4 * tt + ph[0])
                pitch += 15 * env * math.sin(2 * math.pi * 0.7 * tt + ph[1])
                roll += 15 * env * math.sin(2 * math.pi * 0.9 * tt + ph[2])
                ua = 0.08 * env * np.sin(2 * math.pi * 1.8 * tt + ph[3:6])
            t_all.append(t0 + k / fs)
            q_all.append(euler(yaw * D2R, pitch * D2R, roll * D2R))
            ua_all.append(ua)
        t0 += n / fs
    t = np.array(t_all); n = len(t)
    w = np.zeros((n, 3))
    for i in range(n - 1):
        dq = qmul(qinv(q_all[i]), q_all[i + 1])
        if dq[0] < 0: dq = -dq
        ang = 2 * math.acos(min(1.0, dq[0]))
        if ang > 1e-15:
            w[i] = dq[1:] / math.sin(ang / 2) * ang * fs
    w[-1] = w[-2]
    sd = arw / 60 * D2R * math.sqrt(fs)
    bias0 = rng.normal(0, 0.3 * D2R, 3)
    step = drift_dph / 3600 * D2R / math.sqrt(60 * fs)
    bias_walk = np.cumsum(rng.normal(0, step, (n, 3)), axis=0)
    gyro = w + bias0 + bias_walk + rng.normal(0, sd, (n, 3))
    accel = np.array([qact(qinv(q), np.array([0, 0, -1.0])) for q in q_all])
    accel += np.array([qact(qinv(q), u) for q, u in zip(q_all, ua_all)])
    accel += rng.normal(0, 0.001, (n, 3)) + np.array([0.004, -0.003, 0.002])
    return t, gyro, accel


def run_estimator(t, gyro, accel, fs=100.0):
    win = int(1.0 * fs)
    q = np.array([1.0, 0, 0, 0]); init = False
    bias = np.zeros(3); bias_valid = False
    segments = []; cur = None; pending = []; still_prev = False; still_since = None
    captures = []; coll = None
    for i in range(len(t)):
        lo = max(0, i - win + 1)
        gw = gyro[lo:i + 1]; aw = accel[lo:i + 1]
        still = False
        if i - lo + 1 >= int(0.9 * win):
            mean = gw.mean(axis=0)
            jitter = np.linalg.norm(gw - mean, axis=1).max()
            drift = np.linalg.norm(mean - (bias if bias_valid else 0))
            lim = (0.06 if bias_valid else 5.0) * D2R
            still = jitter < 0.35 * D2R and drift < lim and np.linalg.norm(aw, axis=1).std() < 0.004
        if still and not still_prev:
            still_since = t[i]; cur = None; pending = []
        if not still and still_prev:
            if cur and cur[1] >= 100: segments.append(cur)
            cur = None; still_since = None; pending = []
        still_prev = still
        if still and t[i] - still_since >= 1.0:
            pending.append((t[i], gyro[i]))
            while pending and t[i] - pending[0][0] >= 0.5:
                _, w0 = pending.pop(0)
                cur = (cur[0] + w0, cur[1] + 1) if cur else (w0.copy(), 1)
            pool = [s for s in segments] + ([cur] if cur and cur[1] >= 100 else [])
            cnt = sum(s[1] for s in pool)
            if cnt >= 100:
                bias = sum(s[0] for s in pool) / cnt; bias_valid = True
        if i > 0 and init:
            wc = gyro[i] - (bias if bias_valid else 0)
            r = np.linalg.norm(wc)
            if r > 1e-12:
                q = qnorm(qmul(q, qaxis(r / fs, wc / r)))
        down = aw.sum(axis=0); down /= np.linalg.norm(down)
        if still and bias_valid:
            if not init:
                q = qfromto(down, np.array([0, 0, -1.0])); init = True
            else:
                pred = qact(qinv(q), np.array([0, 0, -1.0]))
                q = qnorm(qmul(q, slerp_identity(qfromto(down, pred), 0.05)))
        if init and still and still_since is not None and t[i] - still_since >= 0.8:
            if coll is None and (not captures or captures[-1][2] != still_since):
                coll = [t[i], np.zeros(4), None, 0]
            if coll is not None:
                qq = q if coll[2] is None or np.dot(q, coll[2]) >= 0 else -q
                if coll[2] is None: coll[2] = q
                coll[1] += qq; coll[3] += 1
                if t[i] - coll[0] >= 2.0:
                    captures.append((coll[0] + (t[i] - coll[0]) / 2, qnorm(coll[1]), still_since))
                    coll = None
        elif coll is not None:
            coll = None
    return captures


def loop_result(caps):
    t0, q0, _ = caps[0]; tn, qn, _ = caps[-1]
    rel = lambda q: wrap(twist_z_deg(qmul(q, qinv(q0))))
    closure = rel(qn)
    out = []
    for tc, qc, _ in caps[1:-1]:
        out.append((rel(qc), rel(qc) - closure * (tc - t0) / (tn - t0)))
    return closure, out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=30)
    ap.add_argument("--arw", type=float, default=0.2, help="gyro ARW, deg/sqrt(h)")
    ap.add_argument("--transit", type=float, default=20.0, help="seconds per transit")
    ap.add_argument("--true", type=float, default=2.5, help="true S2-S1 heading, deg")
    ap.add_argument("--drift", type=float, default=2.0, help="bias wander per minute, deg/h")
    args = ap.parse_args()
    rng = np.random.default_rng(7)
    raw_err, cor_err, closures = [], [], []
    for _ in range(args.runs):
        t, g, a = simulate(rng, args.true, args.transit, args.arw, args.drift)
        caps = run_estimator(t, g, a)
        if len(caps) != 3:
            print(f"run skipped: {len(caps)} captures"); continue
        closure, st = loop_result(caps)
        closures.append(closure)
        raw_err.append(st[0][0] - args.true)
        cor_err.append(st[0][1] - args.true)
    r = np.array(raw_err); c = np.array(cor_err)
    print(f"runs={len(c)}  true S2-S1 = {args.true} deg  ARW={args.arw}  drift={args.drift} deg/h/min  transit={args.transit}s")
    print(f"closure       mean {np.mean(closures):+.4f}  sd {np.std(closures):.4f} deg")
    print(f"raw error     mean {r.mean():+.4f}  sd {r.std():.4f} deg")
    print(f"corrected err mean {c.mean():+.4f}  sd {c.std():.4f} deg   max |err| {np.abs(c).max():.4f}")


if __name__ == "__main__":
    main()
