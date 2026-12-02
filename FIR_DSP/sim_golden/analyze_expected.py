"""分析 expected 输出的生成公式：
1. 解析 input/coeff/expected coe
2. 尝试不同的样本打包顺序 + 截移位组合
3. 找出与 expected 匹配的公式
"""
import numpy as np
from convert_coe import parse_coe
import os

BASE = os.path.join(os.path.dirname(__file__), "..", "FIR_DSP", "FIR_DSP.ip_user_files", "mem_init_files")


def unpack320(word):
    """320位 -> 20个16位, 返回 [段19..段0] (高位在前)"""
    return [(word >> (16 * k)) & 0xFFFF for k in range(20)]  # index k: input_data[16k+:16]


inputs = parse_coe(os.path.join(BASE, "input_opt_mem_320.coe"))
expected = parse_coe(os.path.join(BASE, "expected_output_opt_mem_320.coe"))
coeffs = parse_coe(os.path.join(BASE, "coeff_opt_mem.coe"))

h = np.array([c - 0x10000 if c >= 0x8000 else c for c in coeffs], dtype=np.int64)

# 输入样本两种打包假设
# 假设A: input_data[16k+:16] = x[19-k]  (高位=最早样本)
# 假设B: input_data[16k+:16] = x[k]     (低位=最早样本)
x_A = []
x_B = []
for g in range(12):
    segs = unpack320(inputs[g])  # segs[k] = input_data[16k+:16]
    x_A.extend([s - 0x10000 if s >= 0x8000 else s for s in reversed(segs)])  # A: x = seg19..seg0
    x_B.extend([s - 0x10000 if s >= 0x8000 else s for s in segs])            # B: x = seg0..seg19

x_A = np.array(x_A, dtype=np.int64)
x_B = np.array(x_B, dtype=np.int64)

# expected 通道两种假设
exp_ch = []  # exp_ch[g][i] = 通道i (output_data[16i+:16])
for g in range(12):
    segs = unpack320(expected[g])
    exp_ch.append([s - 0x10000 if s >= 0x8000 else s for s in segs])
exp_ch = np.array(exp_ch, dtype=np.int64)

full = np.concatenate([np.zeros(31, dtype=np.int64), x_A])
y_full = np.convolve(full, h)[:240 + 31]  # y[n] = sum h[m] x[n-m], x负索引=0

print("expected group0 ch0..ch19:", exp_ch[0])
print()
print("y[n] (x负=0, 标准卷积) n=0..19:")
print(y_full[31:51])

# 尝试匹配: 通道i对应y[n=?], 移位>>20 or >>21, 舍入round/floor
for shift in (20, 21):
    yq_floor = y_full >> shift
    yq_round = (y_full + (1 << (shift - 1))) >> shift
    for name, yq in (("floor", yq_floor), ("round", yq_round)):
        # 假设: 组g通道i = y[g*20 + i] 或 y[g*20 + 19 - i]
        for order, idx in (("ch_i=y[20g+i]", lambda g, i: 20 * g + i),
                           ("ch_i=y[20g+19-i]", lambda g, i: 20 * g + 19 - i)):
            ok = 0
            for g in range(12):
                for i in range(20):
                    n = idx(g, i)
                    if n < len(yq) and yq[n] == exp_ch[g][i]:
                        ok += 1
            print(f"shift={shift} {name} {order}: match {ok}/240")