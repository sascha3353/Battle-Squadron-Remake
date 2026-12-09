#!/usr/bin/env python3
"""Find IDENTICAL (sample-exact) repetitions in a WAV file and optionally cut it up.

How it works
  1. Autocorrelation proposes candidate loop lengths (fast, but only "similar").
  2. Each candidate is verified on the raw samples: x[t] == x[t+lag] for every
     channel. The longest exact run is the identical region.
  3. The shortest lag that explains the identical region is the loop length.

Usage
  python find_loop.py file.wav
  python find_loop.py file.wav --split --outdir parts [--one] [--lag N] [--tol 0]

Requires: numpy, scipy
"""
import argparse
import os
import numpy as np
from scipy.io import wavfile
from scipy.signal import fftconvolve, find_peaks


def load_raw(path):
    sr, raw = wavfile.read(path)
    return sr, raw, (raw[:, None] if raw.ndim == 1 else raw)


def candidate_lags(x2d, min_lag, count):
    x = x2d.astype(np.float64).mean(axis=1)
    x -= x.mean()
    ac = fftconvolve(x, x[::-1], mode="full")[len(x) - 1:]
    ac /= np.arange(len(x), 0, -1)
    if ac[0] == 0:
        return []
    ac /= ac[0]
    seg = ac[: len(x) // 2]
    peaks, _ = find_peaks(seg, height=0.02)
    peaks = peaks[peaks >= min_lag]
    return sorted(int(p) for p in peaks[np.argsort(seg[peaks])[::-1][:count]])


def exact_run(x2d, lag, tol):
    """Longest run where x[t]==x[t+lag] (all channels). Ignores digital silence
    when ranking, since silence matches itself at any lag.
    Returns (start, run_len, nonsilent_count)."""
    n = len(x2d) - lag
    a, b = x2d[:n], x2d[lag:]
    if tol == 0:
        eq = np.all(a == b, axis=1)
    else:
        eq = np.all(np.abs(a.astype(np.int64) - b.astype(np.int64)) <= tol, axis=1)
    nz = np.any(a != 0, axis=1)
    m = np.concatenate([[False], eq, [False]]).astype(np.int8)
    d = np.diff(m)
    starts, ends = np.where(d == 1)[0], np.where(d == -1)[0]
    if len(starts) == 0:
        return 0, 0, 0
    cs = np.concatenate([[0], np.cumsum(nz)])
    nzc = cs[ends] - cs[starts]
    i = int(np.argmax(nzc))
    return int(starts[i]), int(ends[i] - starts[i]), int(nzc[i])


def find_identical(x2d, sr, min_sec, cands, tol):
    results = []
    for lag in candidate_lags(x2d, int(min_sec * sr), cands):
        s, run, nzc = exact_run(x2d, lag, tol)
        if run >= lag and nzc >= lag * 0.25:
            results.append(dict(lag=lag, start=s, run=run, nz=nzc,
                                copies=(run + lag) // lag))
    if not results:
        return [], None
    best_nz = max(r["nz"] for r in results)
    fundamental = min((r for r in results if r["nz"] >= 0.9 * best_nz),
                      key=lambda r: r["lag"])
    return sorted(results, key=lambda r: r["lag"]), fundamental


def split_file(raw, lag, start, copies, outdir, sr, one):
    os.makedirs(outdir, exist_ok=True)
    out = []

    def save(name, seg):
        p = os.path.join(outdir, name)
        wavfile.write(p, sr, seg)
        out.append((p, len(seg) / sr))

    first = raw[start:start + lag]
    for i in range(copies):          # safety: confirm they really are identical
        assert np.array_equal(raw[start + i * lag: start + (i + 1) * lag], first)
    if start > 0:
        save("intro.wav", raw[:start])
    if one:
        save("loop.wav", first)
    else:
        for i in range(copies):
            save(f"loop_{i+1:02d}.wav", raw[start + i * lag: start + (i + 1) * lag])
    end = start + copies * lag
    if end < len(raw):
        save("tail.wav", raw[end:])
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("wav")
    ap.add_argument("--min-sec", type=float, default=0.05, help="shortest loop to consider")
    ap.add_argument("--cands", type=int, default=100, help="autocorr candidates to verify")
    ap.add_argument("--tol", type=int, default=0,
                    help="max allowed sample difference (0 = bit-exact)")
    ap.add_argument("--lag", type=int, default=None, help="force loop length in samples")
    ap.add_argument("--split", action="store_true")
    ap.add_argument("--one", action="store_true", help="write a single loop.wav, not every copy")
    ap.add_argument("--outdir", default="loop_parts")
    a = ap.parse_args()

    sr, raw, x2d = load_raw(a.wav)
    print(f"{len(raw)/sr:.3f}s @ {sr} Hz, {x2d.shape[1]} ch, {raw.dtype}")

    if a.lag:
        s, run, nzc = exact_run(x2d, a.lag, a.tol)
        res = [dict(lag=a.lag, start=s, run=run, nz=nzc, copies=(run + a.lag) // a.lag)]
        fund = res[0] if run >= a.lag else None
    else:
        res, fund = find_identical(x2d, sr, a.min_sec, a.cands, a.tol)

    if not fund:
        print("No identical repetition found (tol=%d). The repeats are only similar, "
              "or the file was re-encoded/processed after looping." % a.tol)
        raise SystemExit(1)

    print("\nIdentical-repeat candidates:")
    for r in res:
        mark = "  <-- loop" if r is fund or r["lag"] == fund["lag"] else ""
        print(f"  lag {r['lag']:>9} smp = {r['lag']/sr:9.4f}s | identical from "
              f"{r['start']/sr:8.4f}s for {(r['run']+r['lag'])/sr:8.4f}s "
              f"({r['copies']} copies){mark}")

    if a.split:
        print(f"\nSplitting: loop {fund['lag']} samples, start {fund['start']}, "
              f"{fund['copies']} identical copies")
        for p, dur in split_file(raw, fund["lag"], fund["start"], fund["copies"],
                                 a.outdir, sr, a.one):
            print(f"  {p}  ({dur:.3f}s)")
