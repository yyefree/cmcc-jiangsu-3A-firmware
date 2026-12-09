import wave, numpy as np
from numpy.fft import rfft

d = open("voice3.raw", "rb").read()
rec = [(d[i + 1:i + 21], d[i + 1], d[i + 3]) for i in range(0, len(d) - 20, 21) if d[i] == 0xFC]
T = [0, 12, 13, 3, 4, 9, 10, 11, 16, 17, 18, 19, 5, 6, 14, 15, 1, 2, 7, 8]


def dec(blk, key=0x32):
    t = bytearray(blk)
    for i in range(19, 0, -1):
        t[T[i]] = ((t[T[i]] + t[T[i - 1]]) & 0xFF) ^ (i ^ key)
    t[0] = ((t[0] - 0x3E) & 0xFF) ^ key
    return bytes(t)


STEP = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37,
        41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173,
        190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658,
        724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066,
        2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894,
        6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289,
        16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
IDX = [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]


def ima(data, hi=True):
    pred, idx, out = 0, 0, []
    for b in data:
        for n in ([(b >> 4) & 15, b & 15] if hi else [b & 15, (b >> 4) & 15]):
            step = STEP[idx]
            diff = step >> 3
            if n & 4: diff += step
            if n & 2: diff += step >> 1
            if n & 1: diff += step >> 2
            pred = max(-32768, min(32767, pred + (-diff if n & 8 else diff)))
            idx = max(0, min(88, idx + IDX[n]))
            out.append(pred)
    return np.array(out, dtype=np.int16)


def score(y):
    f = y.astype(float)
    rms = np.sqrt((f ** 2).mean())
    clip = (np.abs(y) > 32000).mean()
    seg = y[:16000].astype(float)
    if len(seg) < 4096: return 9, 9, 9
    S = np.abs(rfft(seg)) ** 2 + 1e-12
    flat = np.exp(np.log(S).mean()) / S.mean()
    return rms, clip, flat


filt = {"all": lambda s: True, "drop_seg2": lambda s: s != 2, "only_seg1": lambda s: s == 1}
res = []
for fname, fn in filt.items():
    for skip in range(0, 9):
        for hi in (True, False):
            data = b"".join(dec(b)[skip:] for b, _, s in rec if fn(s))
            y = ima(data, hi)
            rms, clip, flat = score(y)
            res.append((flat, clip, rms, fname, skip, hi, y))

res.sort(key=lambda x: (x[0]))
print(f'{"flat":>6} {"clip":>6} {"rms":>7}  filter    skip hi')
for flat, clip, rms, fname, skip, hi, _ in res[:12]:
    print(f"{flat:6.3f} {clip:6.3f} {rms:7.0f}  {fname:9s} {skip:2d} {hi}")

flat, clip, rms, fname, skip, hi, y = res[0]
print("\nBEST:", fname, "skip", skip, "hi", hi, "flat", round(flat, 3), "clip", round(clip, 3))
for rate in (8000, 16000):
    w = wave.open(f"ok_{rate}.wav", "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
    w.writeframes(y.tobytes()); w.close()
print("已导出 ok_8000.wav / ok_16000.wav")