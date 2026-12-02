"""网格搜索 expected 的精确生成公式:
自由度: x打包(2) x 通道映射(2) x 移位(20/21) x 舍入(4) x 卷积方向(2)
"""
import numpy as np
from convert_coe import parse_coe
import os

BASE = os.path.join(os.path.dirname(__file__), "..", "FIR_DSP", "FIR_DSP.ip_user_files", "mem_init_files")


def s16(v):
    return v - 0x10000 if v >= 0x8000 else v


def segs320(word):
    return [s16((word >> (16 * k)) & 0xFFFF) for k in range(20)]


inputs = parse_coe(os.path.join(BASE, "input_opt_mem_320.coe"))
expected = parse_coe(os.path.join(BASE, "expected_output_opt_mem_320.coe"))
coeffs = parse_coe(os.path.join(BASE, "coeff_opt_mem.coe"))
h = np.array([s16(c) for c in coeffs], dtype=np.int64)
exp_ch = np.array([segs320(e) for e in expected])

seg_all = [segs320(w) for w in inputs]  # seg_all[g][k] = input_data[16k+:16]

results = []
for x_pack in ("hi_first", "lo_first"):
    # x 序列: hi_first => x[n] = seg[19-(n%20)] (高位最早); lo_first => x[n] = seg[n%20]
    x = []
    for g in range(12):
        s = seg_all[g]
        x.extend(s[::-1] if x_pack == "hi_first" else s)
    x = np.array(x, dtype=np.int64)

    for conv_dir in ("conv", "corr"):
        hh = h if conv_dir == "conv" else h[::-1]
        full = np.concatenate([np.zeros(31, dtype=np.int64), x])
        y = np.convolve(full, hh)[31:31 + 240]  # y[n], n=0..239

        for ch_map in ("ch_i=y[20g+i]", "ch_i=y[20g+19-i]"):
            for shift in (20, 21):
                for rnd in ("floor", "round", "bit20", "ceil"):
                    ok = 0
                    for g in range(12):
                        for i in range(20):
                            n = 20 * g + i if ch_map.endswith("+i]") else 20 * g + 19 - i
                            t = int(y[n])
                            if rnd == "floor":
                                v = t >> shift
                            elif rnd == "round":
                                v = (t + (1 << (shift - 1))) >> shift
                            elif rnd == "bit20":
                                v = (t >> shift) + (1 if (t >> (shift - 1)) & 1 else 0)
                            else:
                                v = -((-t) >> shift) if t < 0 else (t + (1 << shift) - 1) >> shift
                            v = ((v + 0x8000) & 0xFFFF) - 0x8000  # 16位饱和截断
                            if v == exp_ch[g][i]:
                                ok += 1
                    if ok > 100:
                        results.append((ok, x_pack, conv_dir, ch_map, shift, rnd))

results.sort(reverse=True)
for r in results[:10]:
    print(f"match {r[0]}/240: x={r[1]} conv={r[2]} map={r[3]} shift={r[4]} round={r[5]}")
if not results:
    print("no combination matches > 100/240")