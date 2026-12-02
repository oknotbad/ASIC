import re
import os

BASE = os.path.join(os.path.dirname(__file__), "..", "FIR_DSP", "FIR_DSP.ip_user_files", "mem_init_files")
OUT = os.path.dirname(__file__)


def parse_coe(path):
    with open(path, "r") as f:
        content = f.read()
    m = re.search(r"memory_initialization_radix\s*=\s*(\d+)\s*;", content)
    if not m:
        raise ValueError(f"radix not found in {path}")
    radix = int(m.group(1))
    m = re.search(r"memory_initialization_vector\s*=\s*(.*)", content, re.S)
    if not m:
        raise ValueError(f"vector not found in {path}")
    vec = m.group(1)
    tokens = [t.strip() for t in re.split(r"[,\s]+", vec) if t.strip()]
    values = []
    for t in tokens:
        t = t.rstrip(";,")
        if not t:
            continue
        values.append(int(t, radix))
    return values


def write_hex(values, width, filename):
    path = os.path.join(OUT, filename)
    with open(path, "w") as f:
        for v in values:
            f.write(f"{v:0{width // 4}X}\n")
    print(f"{filename}: {len(values)} entries, width={width}")


if __name__ == "__main__":
    inputs = parse_coe(os.path.join(BASE, "input_opt_mem_320.coe"))
    expected = parse_coe(os.path.join(BASE, "expected_output_opt_mem_320.coe"))
    coeffs = parse_coe(os.path.join(BASE, "coeff_opt_mem.coe"))

    assert len(inputs) == 12, f"expect 12 input groups, got {len(inputs)}"
    assert len(expected) == 12, f"expect 12 expected groups, got {len(expected)}"
    assert len(coeffs) == 32, f"expect 32 coefficients, got {len(coeffs)}"

    write_hex(inputs, 320, "input.txt")
    write_hex(expected, 320, "expected.txt")
    write_hex(coeffs, 16, "coeff.txt")

    print("coeff values (signed 16-bit):")
    print([v - 0x10000 if v >= 0x8000 else v for v in coeffs])