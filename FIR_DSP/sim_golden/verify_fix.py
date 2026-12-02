"""验证修复方案: 延迟线改为 all[k]=seg[k] (k=0..19), all[j]=all_old[j-20] (j=20..50)
ch_i = sum_m h[m]*all[i+m], 截断 bit20 round, 对比 expected 应 240/240
"""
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
h = [s16(c) for c in coeffs]
exp_ch = [segs320(e) for e in expected]

all_reg = [0] * 51
match = 0
for g in range(12):
    seg = segs320(inputs[g])
    # 修复后的移位: 新数据放 [0..19], 历史向高索引移
    new_all = [0] * 51
    for j in range(20, 51):
        new_all[j] = all_reg[j - 20]
    for k in range(20):
        new_all[k] = seg[k]
    all_reg = new_all

    for i in range(20):
        total = sum(h[m] * all_reg[i + m] for m in range(32))
        t = total & 0x1FFFFFFFFF if total < 0 else total
        bit20 = (t >> 20) & 1
        hi = (t >> 21) & 0xFFFF
        if hi >= 0x8000:
            hi -= 0x10000
        val = (hi + 1) & 0xFFFF if bit20 else hi & 0xFFFF
        val_s = val - 0x10000 if val >= 0x8000 else val
        if val_s == exp_ch[g][i]:
            match += 1
        elif g == 0:
            print(f"g0 ch{i}: got {val_s}, exp {exp_ch[g][i]}")


print(f"fixed RTL model match: {match}/240")