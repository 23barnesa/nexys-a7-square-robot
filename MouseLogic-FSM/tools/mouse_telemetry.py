#!/usr/bin/env python3
"""
mouse_telemetry.py - log and diagnose the MouseLogic robot over Pmod BLE.

The FPGA sends one line every 25 ms (see rtl/ble_telemetry.vhd):

    >TTTTNNNEEESSSWWWHFOYPRRRMXSAW

Usage
    pip install pyserial            (matplotlib too, if you want --plot)

    python mouse_telemetry.py ports
    python mouse_telemetry.py live -p COM8 -o run1.csv
        Logs to run1.csv, prints a live status line and warnings.
        Ctrl-C stops and prints the full report.
    python mouse_telemetry.py analyze run1.csv [--plot run1.png]
        Report on a saved run.

What the report checks
  1. Link:      dropped/garbled lines.
  2. Sensors:   per side (N/E/S/W): valid %, timeouts, failures,
                SPIKES (one reading far from its neighbours -> crosstalk or
                noise; a short spike makes the car think something is close),
                BLIND (a close reading followed by a timeout -> the echo was
                missed, e.g. an angled wall; the logic treats it as open space).
  3. Decisions: driving forward while the front is close or blind,
                turning toward a side that last read close,
                and why every turn started (which sensor, real or spike).
  4. Motion:    compares sensor readings before and after each move to see
                what the car actually did (forward/back/rotate/still) versus
                what was commanded. A mismatch pattern points at a motor side
                or sensor side that is wired or labelled wrong.
"""

import argparse
import csv
import math
import statistics
import sys
import time
from collections import Counter

SIDES = "NESW"                     # bit 0..3 in the H/F/O/Y fields
PHASES = ["settle", "choose", "drive", "req_turn", "finish_turn", "?", "?", "?"]
ROUTES = ["stop", "forward", "right", "reverse", "left", "?", "?", "?"]
MOTION_BY_PINS = {0xA: "FWD", 0x5: "REV", 0x6: "CW", 0x9: "CCW"}   # IN1..IN4
OPEN_CM = 400                      # value used for "timed out = open" in comparisons

# thresholds (cm / ms) - match the RTL defaults
NEAR_CM = 25
CLEAR_CM = 40
BLIND_NEAR_CM = 60                 # close reading that then turns into a timeout
SPIKE_CM = 30
MIN_MOVE_CM = 5


# --------------------------------------------------------------------- parsing
class Sample:
    __slots__ = ("t", "host", "dist", "has", "fail", "open", "near", "speed",
                 "turn", "pins", "permit", "ena", "enb", "armed", "phase",
                 "active", "wanted", "motion")

    def valid(self, i):
        return bool(self.has >> i & 1) and not (self.fail >> i & 1)

    def is_open(self, i):
        return bool(self.open >> i & 1)

    def value(self, i):
        """cm if valid, OPEN_CM if an open-route timeout, else None."""
        if self.valid(i):
            return self.dist[i]
        if self.is_open(i):
            return OPEN_CM
        return None


def parse_line(line):
    line = line.strip()
    if len(line) != 30 or line[0] != ">":
        return None
    try:
        n = [int(c, 16) for c in line[1:]]
    except ValueError:
        return None
    s = Sample()
    s.t = (n[0] << 12) | (n[1] << 8) | (n[2] << 4) | n[3]
    s.dist = [(n[4 + 3 * k] << 8) | (n[5 + 3 * k] << 4) | n[6 + 3 * k] for k in range(4)]
    s.has, s.fail, s.open, s.near = n[16], n[17], n[18], n[19]
    s.speed = n[20]
    s.turn = (n[21] << 8) | (n[22] << 4) | n[23]
    s.pins = n[24]
    x = n[25]
    s.permit, s.ena, s.enb, s.armed = bool(x & 8), bool(x & 4), bool(x & 2), bool(x & 1)
    s.phase, s.active, s.wanted = n[26] & 7, n[27] & 7, n[28] & 7
    driving = s.permit and s.ena and s.enb
    s.motion = MOTION_BY_PINS.get(s.pins, "?") if driving else "STOP"
    return s


def clean(samples):
    """Put raw samples on one continuous ms timeline and drop bad ones.

    Two things go wrong on the BLE link:
      * replays - when the RN4871's buffer overflows it re-sends old data, so
        an exact copy of a line from ~1 s earlier arrives in place of a
        current one;
      * corrupted characters - a line can still be valid hex but carry a
        wrong digit, e.g. in the timestamp.
    Every line has its own 16-bit ms timestamp and the laptop's arrival time.
    The FPGA clock and the laptop clock advance together, so each line's
    timestamp must sit close to (arrival time + a fixed offset). Lines far
    from that are corrupted; lines not newer than the newest kept line are
    replays. Returns (kept_samples, dropped_count)."""
    if not samples:
        return [], 0
    have_host = all(getattr(s, "host", 0) for s in samples)

    def unwrap_near(raw, target):
        # pick raw + k*65536 closest to target
        k = round((target - raw) / 65536)
        return raw + k * 65536

    out, dropped = [], 0
    newest = None
    if have_host:
        # anchor: first run of 5 lines whose timestamps step consistently
        offset = None
        for i in range(len(samples) - 4):
            ts = [samples[i + k].t for k in range(5)]
            steps = [(b - a) % 65536 for a, b in zip(ts, ts[1:])]
            if all(0 < st <= 300 for st in steps):
                offset = samples[i].t - samples[i].host * 1000
                break
        if offset is None:
            return [], len(samples)
        for s in samples:
            pred = s.host * 1000 + offset
            t = unwrap_near(s.t, pred)
            # BLE delivers in bursts and lags a little; >1.5 s off = bad line
            if abs(t - pred) > 1500:
                dropped += 1
                continue
            if newest is not None and t <= newest:
                dropped += 1
                continue
            s.t = t
            newest = t
            # follow slow drift between the two clocks
            offset += 0.02 * ((t - s.host * 1000) - offset)
            out.append(s)
    else:
        base = 0
        for s in samples:
            t = s.t + base
            if newest is not None and t < newest - 32768:
                base += 65536
                t += 65536
            if newest is not None and t <= newest:
                dropped += 1
                continue
            s.t = t
            newest = t
            out.append(s)
    return out, dropped


def load_csv(path):
    samples, bad = [], 0
    with open(path, newline="") as f:
        for row in csv.reader(f):
            if not row or row[0].startswith("#"):
                continue
            s = parse_line(row[-1])
            if s is None:
                bad += 1
                continue
            s.host = float(row[0]) if len(row) > 1 else 0.0
            samples.append(s)
    return samples, bad


def fmt_t(ms):
    return f"{ms / 1000:7.2f}s"


# --------------------------------------------------------------------- helpers
def segments(samples, key):
    """Runs of consecutive samples with the same key(s). -> (value, i0, i1)"""
    out, i0 = [], 0
    for i in range(1, len(samples) + 1):
        if i == len(samples) or key(samples[i]) != key(samples[i0]):
            out.append((key(samples[i0]), i0, i - 1))
            i0 = i
    return out


def rotating(s):
    return s.motion in ("CW", "CCW") or s.phase in (3, 4)


def readings(samples, side):
    """Distinct readings for one side: list of (t, value_or_None, kind, idx).
    kind is 'ok', 'open', 'fail'. A new entry starts whenever the reported
    state changes (the sensor updates slower than the telemetry rate)."""
    out, prev = [], None
    for k, s in enumerate(samples):
        if s.valid(side):
            cur = ("ok", s.dist[side])
        elif s.is_open(side):
            cur = ("open", None)
        elif s.has >> side & 1:
            cur = ("fail", None)
        else:
            cur = ("none", None)
        if cur != prev:
            out.append((s.t, cur[1], cur[0], k))
            prev = cur
    return out


# --------------------------------------------------------------------- checks
def link_report(samples, bad, stale=0):
    lines = []
    if len(samples) < 2:
        return ["not enough data"]
    dts = [b.t - a.t for a, b in zip(samples, samples[1:])]
    period = statistics.median(dts)
    gaps = [(samples[i].t, d) for i, d in enumerate(dts) if d > 1.5 * period]
    dur = samples[-1].t - samples[0].t
    lost = sum(round(d / period) - 1 for _, d in gaps)
    lines.append(f"duration {dur / 1000:.1f} s, {len(samples)} lines, period {period:.0f} ms")
    lines.append(f"missing lines ~{lost} ({100 * lost / max(1, lost + len(samples)):.1f}%) "
                 f"in {len(gaps)} gaps, garbled lines {bad}")
    rx = len(samples) + stale + bad
    lines.append(f"replayed or corrupted lines dropped {stale} ({100 * stale / max(1, rx):.1f}% of received)")
    if stale + bad > 0.05 * rx:
        lines.append("-> the BLE link is losing data (overloaded or weak signal). If this is a "
                     "bench run, raise BLE_SAMPLE_MS; if the car was driving away, it is range.")
    return lines


def sensor_report(samples):
    rows, events = [], []
    total = len(samples)
    for side in range(4):
        valid = sum(s.valid(side) for s in samples)
        opn = sum(s.is_open(side) for s in samples)
        fail = sum((s.fail >> side & 1) and not s.is_open(side) for s in samples)
        rd = readings(samples, side)

        # spikes: one valid reading far from both neighbours, neighbours agree,
        # car not rotating (rotation legitimately changes distances fast)
        spikes = []
        ok = [r for r in rd if r[2] == "ok"]
        for a, b, c in zip(ok, ok[1:], ok[2:]):
            if c[0] - a[0] > 600 or rotating(samples[b[3]]):
                continue
            if (abs(b[1] - a[1]) > SPIKE_CM and abs(b[1] - c[1]) > SPIKE_CM
                    and abs(a[1] - c[1]) < SPIKE_CM / 2):
                kind = "short" if b[1] < a[1] else "long"
                spikes.append((b[0], b[1], a[1], kind))
                events.append((b[0], SIDES[side],
                               f"SPIKE {kind}: read {b[1]} cm between {a[1]} and {c[1]} cm"))

        # blind: close valid reading, then a timeout, within 400 ms, not rotating
        blinds = []
        for a, b in zip(rd, rd[1:]):
            if (a[2] == "ok" and a[1] <= BLIND_NEAR_CM and b[2] == "open"
                    and b[0] - a[0] <= 400 and not rotating(samples[b[3]])):
                blinds.append(b[0])
                events.append((b[0], SIDES[side],
                               f"BLIND: {a[1]} cm then timeout (treated as open)"))

        # stuck: same value > 3 s while the car was moving
        stuck = 0
        for (v, i0, i1) in segments(samples, lambda s, sd=side: s.value(sd)):
            if v is None or v == OPEN_CM:
                continue
            if samples[i1].t - samples[i0].t > 3000:
                moving = sum(1 for s in samples[i0:i1 + 1] if s.motion not in ("STOP", "?"))
                if moving * 25 > 500:
                    stuck += 1
                    events.append((samples[i0].t, SIDES[side],
                                   f"STUCK at {v} cm for {(samples[i1].t - samples[i0].t) / 1000:.1f} s while moving"))

        short = sum(1 for sp in spikes if sp[3] == "short")
        rows.append((SIDES[side], 100 * valid / total, 100 * opn / total, 100 * fail / total,
                     len(spikes), short, len(blinds), stuck))
    return rows, events


def decision_report(samples):
    events, turns = [], []

    def last_valid(side, t_end, window=1000):
        for s in reversed(samples):
            if s.t > t_end:
                continue
            if t_end - s.t > window:
                break
            if s.valid(side):
                return s.dist[side], s.t
        return None, None

    # forward into near / blind front
    for (m, i0, i1) in segments(samples, lambda s: s.motion):
        if m != "FWD":
            continue
        seg = samples[i0:i1 + 1]
        near = [s for s in seg if s.valid(0) and s.dist[0] <= NEAR_CM]
        if near:
            events.append((near[0].t, "N", f"FWD with front at {min(s.dist[0] for s in near)} cm "
                                         f"for {len(near) * 25} ms"))
        blind = [s for s in seg if s.is_open(0)]
        if blind:
            v, tv = last_valid(0, blind[0].t)
            if v is not None and v <= BLIND_NEAR_CM:
                events.append((blind[0].t, "N",
                               f"FWD with front TIMEOUT {len(blind) * 25} ms after a {v} cm reading "
                               f"-> likely drove into it"))

    # turn starts
    prev = None
    for k, s in enumerate(samples):
        if s.motion in ("CW", "CCW") and (prev is None or prev.motion not in ("CW", "CCW")):
            look = samples[max(0, k - 8):k]            # 200 ms before
            near_bits = 0
            for p in look:
                near_bits |= p.near
            cause = []
            for side in range(4):
                if near_bits >> side & 1:
                    # closest reading in the second before the turn = what triggered it
                    vals = [p.dist[side] for p in samples[max(0, k - 40):k] if p.valid(side)]
                    cause.append(f"{SIDES[side]}={min(vals) if vals else '?'}")
            target = 1 if s.motion == "CW" else 3          # CW turns toward E, CCW toward W
            tv, _ = last_valid(target, s.t, 1500)
            now_open = s.is_open(target)
            dists = " ".join(f"{SIDES[i]}={s.value(i) if s.value(i) is not None else '-'}"
                             for i in range(4))
            turns.append((s.t, s.motion, ",".join(cause) or "none", dists))
            if tv is not None and tv < CLEAR_CM and (now_open or not s.valid(target)):
                events.append((s.t, SIDES[target],
                               f"{s.motion} turn toward {SIDES[target]} which last read {tv} cm "
                               f"(now {'timeout' if now_open else 'no reading'})"))
        prev = s
    return events, turns


def snapshot(samples, t0, t1, pick_last):
    """Per side: the last (or first) value seen in [t0, t1] while not moving."""
    vals = [None] * 4
    rng = [s for s in samples if t0 <= s.t <= t1 and s.motion == "STOP"]
    if pick_last:
        rng = list(reversed(rng))
    for side in range(4):
        for s in rng:
            v = s.value(side)
            if v is not None:
                vals[side] = min(v, OPEN_CM)
                break
    return vals


def score(pre, post, mapping, shift=(0, 0, 0, 0)):
    errs = []
    for i in range(4):
        a = pre[mapping[i]]
        b = post[i]
        if a is None or b is None:
            continue
        if a == OPEN_CM and b == OPEN_CM:
            errs.append(0)
            continue
        errs.append(min(abs(b - (a + shift[i])), 100))
    if len(errs) < 2:
        return None
    return sum(errs) / len(errs)


def classify(pre, post):
    """What did the car do between two snapshots? -> (label, error_cm)"""
    hyps = {
        "STILL": (0, 1, 2, 3),
        "CW": (1, 2, 3, 0),      # new N = old E, new E = old S, ...
        "CCW": (3, 0, 1, 2),
        "180": (2, 3, 0, 1),
    }
    res = {k: score(pre, post, m) for k, m in hyps.items()}

    # straight translation along N/S by d cm
    ds = []
    if pre[0] not in (None, OPEN_CM) and post[0] not in (None, OPEN_CM):
        ds.append(pre[0] - post[0])
    if pre[2] not in (None, OPEN_CM) and post[2] not in (None, OPEN_CM):
        ds.append(post[2] - pre[2])
    if ds:
        d = sum(ds) / len(ds)
        e = score(pre, post, (0, 1, 2, 3), (-d, 0, d, 0))
        if e is not None and abs(d) >= MIN_MOVE_CM:
            res["FWD" if d > 0 else "BACK"] = e
    res = {k: v for k, v in res.items() if v is not None}
    if not res:
        return "no data", None
    best = min(res, key=res.get)
    if res[best] > 25:
        return "unclear", res[best]
    return best, res[best]


def motion_report(samples):
    rows = []
    for (m, i0, i1) in segments(samples, lambda s: s.motion):
        if m not in ("FWD", "REV", "CW", "CCW"):
            continue
        t0, t1 = samples[i0].t, samples[i1].t
        if t1 - t0 < 150:
            continue
        pre = snapshot(samples, t0 - 500, t0, pick_last=True)
        post = snapshot(samples, t1 + 150, t1 + 1000, pick_last=False)
        obs, err = classify(pre, post)
        rows.append((t0, m, t1 - t0, obs, err, pre, post))
    return rows


EXPECT = {"FWD": "FWD", "REV": "BACK", "CW": "CW", "CCW": "CCW"}


def diagnose(rows):
    tally = {m: Counter() for m in EXPECT}
    for _, m, _, obs, _, _, _ in rows:
        tally[m][obs] += 1

    def mostly(cmd, obs):
        c = tally[cmd]
        n = sum(v for k, v in c.items() if k not in ("unclear", "no data"))
        return n >= 2 and c[obs] >= max(2, 0.6 * n)

    hints = []
    if mostly("FWD", "CW"):
        hints.append("Forward command rotates CLOCKWISE -> RIGHT motor runs backwards. "
                     "Swap the right motor leads (or IN1/IN2, JD1/JD2).")
    if mostly("FWD", "CCW"):
        hints.append("Forward command rotates COUNTER-CLOCKWISE -> LEFT motor runs backwards. "
                     "Swap the left motor leads (or IN3/IN4, JD7/JD8).")
    if mostly("CW", "FWD") or mostly("CCW", "BACK"):
        hints.append("Turn commands drive straight (CW->forward / CCW->back) -> RIGHT motor reversed.")
    if mostly("CW", "BACK") or mostly("CCW", "FWD"):
        hints.append("Turn commands drive straight (CW->back / CCW->forward) -> LEFT motor reversed.")
    turns_flipped = mostly("CW", "CCW") or mostly("CCW", "CW")
    fwd_flipped = mostly("FWD", "BACK")
    if turns_flipped and fwd_flipped:
        hints.append("Forward goes backward AND turns go the wrong way -> BOTH motors reversed "
                     "(or the robot's front is really its back).")
    elif turns_flipped:
        hints.append("Turns go the wrong way but straight driving is fine -> LEFT/RIGHT motors swapped "
                     "(JD1-3 vs JD7-9), or the E/W sensors are swapped. Lift the wheels and send a "
                     "right turn: the RIGHT wheel should spin backwards.")
    elif fwd_flipped:
        hints.append("Forward looks like backward but turns are right -> N/S sensors are swapped "
                     "(front sensor is on the back), not the motors.")
    if mostly("FWD", "STILL"):
        hints.append("Forward command but nothing moved -> motors not driving (power, PWM duty, wiring).")
    if mostly("CW", "180") or mostly("CCW", "180"):
        hints.append("90-degree turns look like ~180 -> turns too long (TICKS_PER_45 in MoveCmd).")
    if mostly("CW", "STILL") or mostly("CCW", "STILL"):
        hints.append("Turns barely rotate -> turns too short or wheels slipping (TICKS_PER_45, battery).")
    return tally, hints


# --------------------------------------------------------------------- report
def report(samples, bad, plot=None):
    samples, stale = clean(samples)
    if len(samples) < 10:
        print("not enough telemetry to analyze")
        return
    t_start = samples[0].t
    rel = lambda t: fmt_t(t - t_start)

    print("\n================ LINK ================")
    for line in link_report(samples, bad, stale):
        print("  " + line)

    print("\n================ SENSORS ================")
    rows, s_events = sensor_report(samples)
    print("  side  valid%  timeout%  fail%  spikes(short)  blind  stuck")
    for side, v, o, f, sp, sh, bl, st in rows:
        print(f"   {side}    {v:5.1f}   {o:6.1f}   {f:5.1f}     {sp:3d} ({sh:3d})    {bl:4d}   {st:4d}")
    worst = max(rows, key=lambda r: r[5] + 2 * r[6] + 3 * r[7] + r[3] / 5)
    if worst[5] + worst[6] + worst[7] > 0 or worst[3] > 10:
        print(f"  -> most suspicious sensor: {worst[0]}")

    print("\n================ DECISIONS ================")
    d_events, turns = decision_report(samples)
    by_side = Counter(e[1] for e in d_events)
    if d_events:
        for t, side, msg in sorted(d_events)[:40]:
            print(f"  {rel(t)}  [{side}] {msg}")
        if len(d_events) > 40:
            print(f"  ... {len(d_events) - 40} more")
    else:
        print("  no forward-into-obstacle or turn-into-obstacle events")

    print(f"\n  turns: {len(turns)}  (cause = sensors flagged near just before the turn)")
    spike_at = {}
    for t, side, msg in s_events:
        if msg.startswith("SPIKE short"):
            spike_at.setdefault(side, []).append(t)
    phantom = 0
    for t, m, cause, dists in turns[:40]:
        flag = ""
        for c in cause.split(","):
            side = c[:1]
            if any(abs(t - ts) < 700 for ts in spike_at.get(side, [])):
                flag = "  <- caused by a SPIKE on " + side
                phantom += 1
                break
        print(f"  {rel(t)}  {m:3s}  near: {cause:16s}  {dists}{flag}")
    if phantom:
        print(f"  -> {phantom} turn(s) were triggered by a one-off short reading (phantom obstacle)")

    print("\n================ MOTION (commanded vs observed) ================")
    m_rows = motion_report(samples)
    for t, m, dur, obs, err, pre, post in m_rows[:40]:
        ok = "ok " if obs == EXPECT[m] else ("?? " if obs in ("unclear", "no data") else "BAD")
        e = f"{err:4.1f}" if err is not None else "   -"
        print(f"  {rel(t)}  {m:3s} {dur:5d} ms -> {obs:8s} {ok} err {e} cm   "
              f"pre {pre}  post {post}")
    tally, hints = diagnose(m_rows)
    print("\n  commanded -> observed")
    for m, c in tally.items():
        if c:
            print(f"   {m:3s}: " + ", ".join(f"{k} x{v}" for k, v in c.most_common()))

    print("\n================ DIAGNOSIS ================")
    found = False
    for h in hints:
        print("  * " + h)
        found = True
    sens = {r[0]: r for r in rows}
    for side in SIDES:
        r = sens[side]
        if r[6] >= 2:
            print(f"  * {side} sensor misses echoes after close readings ({r[6]}x). The logic counts a "
                  f"timeout as open space, so the car can drive/turn into that side. Angle the sensor "
                  f"or don't treat a timeout as open right after a close reading.")
            found = True
        if r[5] >= 2:
            print(f"  * {side} sensor gives one-off short readings ({r[5]}x). Each one lasts a full scan "
                  f"(longer than the 50 ms decision filter), so it can start a turn. Likely crosstalk "
                  f"(QUIET_CYCLES = 0 between sensors) or a loose echo wire.")
            found = True
        if r[7] >= 1:
            print(f"  * {side} sensor stuck at one value while moving - check its wiring.")
            found = True
    if by_side:
        side, n = by_side.most_common(1)[0]
        print(f"  * most decision problems involve side {side} ({n} events)")
        found = True
    if not found:
        print("  nothing stands out in this run")

    if plot:
        make_plot(samples, s_events + d_events, plot)


def make_plot(samples, events, path):
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("matplotlib not installed - skipping plot (pip install matplotlib)")
        return
    t0 = samples[0].t
    ts = [(s.t - t0) / 1000 for s in samples]
    fig, axes = plt.subplots(5, 1, sharex=True, figsize=(14, 10),
                             gridspec_kw={"height_ratios": [3, 3, 3, 3, 1]})
    colors = {"FWD": "#cfe8cf", "REV": "#f3d6d6", "CW": "#d6e0f3", "CCW": "#efe3c8"}
    for side, ax in enumerate(axes[:4]):
        v = [s.dist[side] if s.valid(side) else math.nan for s in samples]
        o = [OPEN_CM if s.is_open(side) else math.nan for s in samples]
        ax.plot(ts, v, lw=1, color="#333")
        ax.plot(ts, [min(x, 300) for x in o], ".", ms=2, color="#c44", label="timeout (open)")
        ax.axhline(NEAR_CM, color="#c44", lw=0.6, ls="--")
        ax.axhline(CLEAR_CM, color="#888", lw=0.6, ls=":")
        ax.set_ylabel(f"{SIDES[side]} cm")
        ax.set_ylim(0, 310)
        for t, sd, msg in events:
            if sd == SIDES[side]:
                ax.axvline((t - t0) / 1000, color="#c44" if "BLIND" in msg or "FWD" in msg else "#c90",
                           lw=0.8)
    for (m, i0, i1) in segments(samples, lambda s: s.motion):
        if m in colors:
            for ax in axes:
                ax.axvspan(ts[i0], ts[i1], color=colors[m], lw=0)
    axes[4].plot(ts, [s.phase for s in samples], drawstyle="steps-post", lw=1)
    axes[4].set_yticks(range(5))
    axes[4].set_yticklabels(PHASES[:5], fontsize=7)
    axes[4].set_xlabel("time (s)   shading: green FWD, red REV, blue CW, tan CCW")
    fig.tight_layout()
    fig.savefig(path, dpi=110)
    print(f"plot saved to {path}")


# --------------------------------------------------------------------- live
def live(port, baud, out_path, plot):
    try:
        import serial
    except ImportError:
        sys.exit("pyserial not installed - run:  pip install pyserial")
    samples, bad = [], 0
    out = open(out_path, "w", newline="")
    w = csv.writer(out)
    w.writerow(["# host_s", "line"])
    buf = b""
    last_print = 0
    print(f"logging to {out_path} - Ctrl-C to stop and analyze")
    with serial.Serial(port, baud, timeout=0.1) as ser:
        try:
            while True:
                buf += ser.read(ser.in_waiting or 1)
                while b"\n" in buf:
                    raw, buf = buf.split(b"\n", 1)
                    text = raw.decode("ascii", "replace").strip()
                    if not text:
                        continue
                    if text.startswith("%"):
                        print(f"\n--- module: {text} ---")
                        continue
                    s = parse_line(text)
                    if s is None:
                        bad += 1
                        continue
                    now = time.time()
                    w.writerow([f"{now:.3f}", text])
                    s.host = now
                    samples.append(s)
                    # live warnings
                    if s.motion == "FWD" and s.valid(0) and s.dist[0] <= NEAR_CM:
                        print(f"\n!! FWD with front at {s.dist[0]} cm")
                    if now - last_print > 0.25:
                        last_print = now
                        d = " ".join(f"{SIDES[i]}:{s.dist[i]:3d}{'*' if s.is_open(i) else ('x' if s.fail >> i & 1 else ' ')}"
                                     for i in range(4))
                        print(f"\r{d} | {s.motion:4s} | {PHASES[s.phase]:11s} act={ROUTES[s.active]:7s} "
                              f"want={ROUTES[s.wanted]:7s} near={s.near:04b} armed={int(s.armed)}   ",
                              end="", flush=True)
        except KeyboardInterrupt:
            pass
    out.close()
    print(f"\n\nsaved {len(samples)} lines to {out_path}")
    report(samples, bad, plot)


def main():
    ap = argparse.ArgumentParser(description="MouseLogic BLE telemetry logger / analyzer")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("ports", help="list serial ports")
    lv = sub.add_parser("live", help="log from the laptop Pmod BLE and analyze on Ctrl-C")
    lv.add_argument("-p", "--port", required=True)
    lv.add_argument("-b", "--baud", type=int, default=115200)
    lv.add_argument("-o", "--out", default=time.strftime("run_%Y%m%d_%H%M%S.csv"))
    lv.add_argument("--plot", help="also save a plot (png)")
    an = sub.add_parser("analyze", help="analyze a saved CSV")
    an.add_argument("csv")
    an.add_argument("--plot", help="save a plot (png)")
    args = ap.parse_args()

    if args.cmd == "ports":
        try:
            from serial.tools import list_ports
        except ImportError:
            sys.exit("pyserial not installed - run:  pip install pyserial")
        for p in list_ports.comports():
            print(f"{p.device:15s} {p.description}")
    elif args.cmd == "live":
        live(args.port, args.baud, args.out, args.plot)
    else:
        samples, bad = load_csv(args.csv)
        print(f"{args.csv}: {len(samples)} lines")
        report(samples, bad, args.plot)


if __name__ == "__main__":
    main()
