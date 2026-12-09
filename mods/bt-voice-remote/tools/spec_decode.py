import wave, numpy as np

d = open("voice3.raw", "rb").read()
raw = [d[i + 1:i + 21] for i in range(0, len(d) - 20, 21) if d[i] == 0xFC]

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


def decode(packets, reset_when=None, use_dec=True, hi=True):
    """packets: 每个元素是 [(blk, part), ...]，按报告顺序"""
    pred = idx = 0
    out = []
    for i, (blk, part) in enumerate(packets):
        b = dec(blk) if use_dec else blk
        if reset_when is not None and part == reset_when:
            pred = idx = 0
        for by in b[4:]:
            for n in ([(by >> 4) & 15, by & 15] if hi else [by & 15, (by >> 4) & 15]):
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
    rms = float(np.sqrt((f ** 2).mean()))
    clip = float((np.abs(y) > 32000).mean())
    nz = float(np.mean(np.abs(y) > 200))
    return rms, clip, nz


reports = [(b, b[2]) for b in raw]          # 帧头第3字节是 part 号 0/1/2
res = []
for use_dec in (True, False):
    for reset in (None, 0, 1):
        y = decode(reports, reset, use_dec)
        res.append((score(y), use_dec, reset, y))

res.sort(key=lambda r: r[0][1])
print(f'{"rms":>7} {"clip":>6} {"actv":>6}  dec  reset')
for (rms, clip, nz), use_dec, reset, _ in res:
    print(f"{rms:7.0f} {clip:6.3f} {nz:6.3f}  {str(use_dec):5s} {str(reset)}")

(s, use_dec, reset, y) = res[0]
print("\nBEST dec=", use_dec, "reset=", reset, s)
for rate in (16000, 8000):
    w = wave.open(f"spec_{rate}.wav", "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
    w.writeframes(y.tobytes()); w.close()
print("已导出 spec_16000.wav / spec_8000.wav")

# 检查帧头 byte0/byte1 是否符合规范：byte0 [7:3]=Seq [2:0]=ID(1), byte1=SI
print("\n规范符合性抽查（raw）：")
for b in raw[:6]:
    print("  seq|ID=0x%02x -> Seq=%d ID=%d ; H1(SI)=%d H2=%d H3=%d ; part=%d"
          % (b[0], b[0] >> 3, b[0] & 7, b[1], b[2], b[3], b[2]))
print("\n解密后抽查：")
for b in raw[:6]:
    t = dec(b)
    print("  seq|ID=0x%02x -> Seq=%d ID=%d ; H1(SI)=%d H2=%d H3=%d"
          % (t[0], t[0] >> 3, t[0] & 7, t[1], t[2], t[3]))