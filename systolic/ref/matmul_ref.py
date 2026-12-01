"""
matmul_ref.py - Golden Reference Model (int16 -> int32) cho Systolic Array 8x8.
Project: Do an Kien truc May tinh (MI4344) - Nhom 15
Tac gia: Nguyen Dinh Huy (P4 - Truong nhom)

Mo ta:
  Sinh 3 bo ma tran kiem thu (8x8, kieu signed int16):
    - TC1: Ma tran so nho de kiem tra thu cong va doc song GTKWave truc quan.
    - TC2: Ma tran ngau nhien co dau int16 trong dai [-10000, 10000] (seed=42).
    - TC3: Ma tran cuong do cao gan bien int16 ([-16000, 16000]) thu kha nang
           tich luy lon cua bo cong int32 (khong tran so).
  Tinh tich chuan C = A x B bang NumPy int64, kiem tra khong vuot nguong int32,
  va xuat ra cac file hex trong thu muc systolic/ref/ de tb_systolic.v doc vao.
"""

from pathlib import Path
import numpy as np

ARRAY_SIZE = 8
INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1


def to_hex16(val: int) -> str:
    return f"{int(val) & 0xFFFF:04x}"


def to_hex32(val: int) -> str:
    return f"{int(val) & 0xFFFFFFFF:08x}"


def build_test_cases():
    rng = np.random.default_rng(seed=42)

    # TC1: So nguyen nho de nhin ro tren GTKWave (gia tri 1..4 va so am nho)
    a1 = np.array([
        [1, 2, 3, 4, 1, 0, 2, 1],
        [2, 1, 0, 3, 2, 1, 1, 0],
        [0, 3, 2, 1, 4, 2, 0, 1],
        [4, 1, 2, 0, 1, 3, 2, 2],
        [1, 0, 1, 2, 3, 1, 4, 1],
        [2, 2, 1, 1, 0, 2, 3, 4],
        [3, 1, 4, 2, 1, 0, 1, 2],
        [1, 4, 2, 3, 2, 1, 2, 0],
    ], dtype=np.int16)

    b1 = np.array([
        [ 1,  0,  2, -1,  1,  2,  0,  1],
        [ 0,  2,  1,  0,  2, -1,  1,  0],
        [ 2,  1,  0,  1, -1,  0,  2,  1],
        [ 1, -1,  2,  2,  0,  1,  1,  2],
        [ 0,  1, -1,  1,  2,  1,  0, -1],
        [ 1,  2,  0,  2,  1,  0, -1,  1],
        [-1,  0,  1,  1,  2,  1,  2,  0],
        [ 2,  1,  1,  0, -1,  2,  1,  2],
    ], dtype=np.int16)

    # TC2: Ngau nhien int16 trong dai [-10000, 10000] (ca am va duong)
    a2 = rng.integers(-10000, 10001, size=(ARRAY_SIZE, ARRAY_SIZE), dtype=np.int16)
    b2 = rng.integers(-10000, 10001, size=(ARRAY_SIZE, ARRAY_SIZE), dtype=np.int16)

    # TC3: Stress test gia tri lon gan gioi han an toan cho phep cong 8 tich trong int32
    # |a|, |b| <= 16000 => |sum(8 tich)| <= 8 * 16000^2 = 2,048,000,000 < 2,147,483,647
    a3 = rng.choice(np.array([-16000, -12345, -8192, 8192, 12345, 16000], dtype=np.int16),
                    size=(ARRAY_SIZE, ARRAY_SIZE))
    b3 = rng.choice(np.array([-16000, -15000, 15000, 16000], dtype=np.int16),
                    size=(ARRAY_SIZE, ARRAY_SIZE))
    # Chen them cap bien +-32767 o mot so vi tri co kiem soat de kiem tra full 16-bit sign-extension
    a3[0, 0] = -32768
    b3[0, 0] = 1000
    a3[7, 7] = 32767
    b3[7, 7] = -1000

    return [
        ("TC1_Basic_Small", a1, b1),
        ("TC2_Random_Int16", a2, b2),
        ("TC3_HighMag_Stress", a3, b3),
    ]


def main():
    ref_dir = Path(__file__).resolve().parent
    test_cases = build_test_cases()

    hex_a_lines = []
    hex_b_lines = []
    hex_c_lines = []

    print("=" * 68)
    print("GOLDEN REFERENCE MODEL (Python/NumPy int16 -> int32) - Systolic 8x8")
    print("=" * 68)

    for name, a, b in test_cases:
        c_i64 = a.astype(np.int64) @ b.astype(np.int64)
        min_val = int(c_i64.min())
        max_val = int(c_i64.max())
        if min_val < INT32_MIN or max_val > INT32_MAX:
            raise OverflowError(f"{name} exceeds signed int32 range: [{min_val}, {max_val}]")
        c_ref = c_i64.astype(np.int32)

        print(f"[{name}] int32 range: [{min_val}, {max_val}] (safe in int32)")
        if name == "TC1_Basic_Small":
            print("  TC1 Reference Matrix C[0..7][0..7]:")
            for row in c_ref:
                print("   ", " ".join(f"{int(v):5d}" for v in row))

        for r in range(ARRAY_SIZE):
            for c in range(ARRAY_SIZE):
                hex_a_lines.append(to_hex16(a[r, c]))
                hex_b_lines.append(to_hex16(b[r, c]))
                hex_c_lines.append(to_hex32(c_ref[r, c]))

    (ref_dir / "tc_a.hex").write_text("\n".join(hex_a_lines) + "\n", encoding="utf-8")
    (ref_dir / "tc_b.hex").write_text("\n".join(hex_b_lines) + "\n", encoding="utf-8")
    (ref_dir / "tc_c_ref.hex").write_text("\n".join(hex_c_lines) + "\n", encoding="utf-8")

    print(f"Generated 3 test cases ({len(hex_c_lines)} elements) -> {ref_dir}")


if __name__ == "__main__":
    main()
