"""精确复刻 parallel_20_reduced RTL 行为，对比 expected：
- 延迟线 input_data_all[0..50]，每组新数据移入 [31..50]
- y_i = sum_m h[m] * input_data_all[i+m], i=0..19
- 截断: bit20 ? (total>>21)+1 : (total>>21)  (fir_4 的 output_data 逻辑)
同时对比标准卷积模型
"""
import numpy as np
from convert_coe import parse_coe
import os

BASE = os.path.join(os.path.dirname(__file__), "..", "FIR_DSP", "FIR_DSP.ip_user_files", "mem_init_files")


def s16(v):
    return v - 0x10000 if v >= 0x8000 else v


def segs320(word):
    return [s16((word >> (16 * k)) & 0xFFFF) for k in range(20)]  # segs[k] = input_data[16k+:16]


inputs = parse_coe(os.path.join(BASE, "input_opt_mem_320.coe"))
expected = parse_coe(os.path.join(BASE, "expected_output_opt_mem_320.coe"))
coeffs = parse_coe(os.path.join(BASE, "coeff_opt_mem.coe"))
h = [s16(c) for c in coeffs]

exp_ch = [segs320(e) for e in expected]  # exp_ch[g][i] = 通道i

for x_order_name, x_order in (("seg_k=x[19-k] (高位最早)", lambda s: s[::-1]),
                               ("seg_k=x[k] (低位最早)", lambda s: s)):
    # RTL 复刻
    delay = [0] * 51  # input_data_all[0..50]
    match = 0
    details = []
    for g in range(12):
        X = x_order(segs320(inputs[g]))  # X[0..19] = 本组样本, X[19]送入input_data_all[31]? 不, RTL: all[31+k]=seg_k
        # RTL 移位: all[j] <= all[j+20] (j<31); all[31+k] = input_data[16k+:16] = segs[k]
        new_all = [0] * 51
        for j in range(31):
            new_all[j] = delay[j + 20]
        for k in range(20):
            new_all[31 + k] = segs320(inputs[g])[k]  # 直接用 seg 顺序, 与RTL一致
        delay = new_all
        # 计算 20 个通道
        outs = []
        for i in range(20):
            total = sum(h[m] * delay[i + m] for m in range(32))
            # fir_4 截断
            if total < 0:
                # total_sum 是 37 位有符号; 取 total[36:21] 即算术右移21, bit20 判断
                t = total & 0x1FFFFFFFFF  # 37位补码
            else:
                t = total
            bit20 = (t >> 20) & 1
            hi = t >> 21
            if hi >= (1 << 16):
                hi -= (1 << 16)
            val = hi + 1 if bit20 else hi
            outs.append(val)
        for i in range(20):
            if outs[i] == exp_ch[g][i]:
                match += 1
        details.append(outs)
    print(f"\n=== RTL复刻, x打包: {x_order_name}: match {match}/240")
    print("  RTL  group0 ch0..19:", details[0])
    print("  EXP  group0 ch0..19:", exp_ch[0])
    print("  RTL  group1 ch0..19:", details[1])
    print("  EXP  group1 ch0..19:", exp_ch[1])