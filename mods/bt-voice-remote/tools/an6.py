import collections
import numpy as np

d = open("hrec.raw", "rb").read()
pos = 0
frames = []
while pos < len(d):
    n = d[pos]
    frames.append(d[pos + 1:pos + 1 + n])
    pos += 1 + n
fc = [f for f in frames if f[0] == 0xFC and len(f) == 21]
print("0xFC 帧", len(fc))

data = [f[5:21] for f in fc]
flat = b"".join(data)
a = np.frombuffer(flat, dtype=np.uint8).astype(int)

print("\n[1] 字节熵")
h = np.bincount(a, minlength=256)
p = h / h.sum()
print("  熵 = %.3f bits/byte （随机=8.0，语音8bit≈6-7）" % float(-(p * np.log2(p + 1e-12)).sum()))

print("\n[2] 相邻字节相关")
print("  r = %.4f" % float(np.corrcoef(a[:-1], a[1:])[0, 1]))

print("\n[3] 16 字节块重复率（ECB/AES 特征）")
blocks = [bytes(b) for b in np.array_split(np.frombuffer(flat, dtype=np.uint8), len(flat) // 16)]
c = collections.Counter(blocks)
dup = sum(v - 1 for v in c.values() if v > 1)
print("  唯一块 %d / 总 %d, 重复块 %d (%.2f%%)" % (len(c), len(blocks), dup, 100.0 * dup / len(blocks)))

print("\n[4] nibble 分布与 IMA 的期望")
nib = np.concatenate([(np.frombuffer(x, dtype=np.uint8) >> 4),
                      (np.frombuffer(x, dtype=np.uint8) & 15)])
hh = np.bincount(nib, minlength=16)
print("  ", (hh / hh.sum() * 100).round(2).tolist())
print("   均匀=6.25%%；真实 IMA 语音通常 0/1/15 号桶明显偏高")

print("\n[5] seq 连续性")
seq = [f[1] | (f[2] << 8) for f in fc]
dd = collections.Counter((b - a2) & 0xFFFF for a2, b in zip(seq, seq[1:]))
print("  相邻差:", list(dd.items())[:5])
print("  part 序列前 9:", [f[3] for f in fc[:9]])