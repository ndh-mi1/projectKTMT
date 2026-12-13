#!/usr/bin/env python3
"""
plot_compare.py — Nhóm 15 (MI4344)
Tác giả: Nguyễn Thanh Cương (P5, MSSV 202418857)

Đọc 4 file CSV trong results/ (CHỈ ĐỌC, không ghi đè) và xuất vào results/plots/:
  01_cpu_time_naive_vs_tiled.png Biểu đồ 1: Thời gian naive vs tiled (1 luồng, log-log) — nền CPU
  02_cpu_ablation_gflops.png     Biểu đồ 2: GFLOPS theo N của naive/tiled/openmp/simd
  03_cpu_speedup_N<n>.png        Biểu đồ 3: Speedup so với naive tại một N cố định (ablation)
  04_gpu_time_breakdown.png      Biểu đồ 4: Tỷ trọng kernel vs truyền PCIe (H2D+D2H) theo N (cột 100%)
  05_gpu_vs_cpu_breakeven.png    Biểu đồ 5: Thời gian (log-log) CPU tốt nhất vs GPU kernel vs GPU E2E, đánh dấu N*
  06_systolic_cycles_util.png    Biểu đồ 6: C(N) và PE utilization theo N (2 panel chung trục N)
  summary.md                     Bảng số liệu cho Mục 3.4 (so sánh chéo) + N* cho Mục 3.2 / 3.4

Cách chạy (từ thư mục gốc repo):
  pip install -r scripts/requirements.txt
  python scripts/plot_compare.py                 # dùng số liệu thật trong results/
  python scripts/plot_compare.py --demo          # sinh dữ liệu GIẢ để chạy thử -> results/plots/demo/
  python scripts/plot_compare.py --fixed-n 2048 --gpu-impl cuda_naive

File CSV nào còn trống thì biểu đồ tương ứng được bỏ qua (in cảnh báo), các biểu đồ khác vẫn chạy.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import pandas as pd  # noqa: E402
from matplotlib.ticker import FixedLocator, FuncFormatter, NullLocator  # noqa: E402

# ----------------------------------------------------------------------------
# Schema theo METRICS.md
# ----------------------------------------------------------------------------
CPU_COLS = ["platform", "impl", "N", "time_ms", "gflops", "threads", "tile", "correct"]
GPU_COLS = ["platform", "impl", "N", "kernel_ms", "h2d_ms", "d2h_ms", "e2e_ms",
            "gflops_kernel", "gflops_e2e", "gpu_name", "correct"]
SYS_COLS = ["platform", "array_r", "array_c", "N", "cycles", "pe_count",
            "macs_per_cycle_peak", "utilization", "correct"]

CPU_ORDER = ["naive", "tiled", "openmp", "simd", "blas"]   # thứ tự cố định -> màu cố định

# ----------------------------------------------------------------------------
# Bảng màu (đã kiểm tra CVD theo thứ tự kề nhau) & kiểu chữ
# ----------------------------------------------------------------------------
SURFACE = "#fcfcfb"
TEXT_1 = "#0b0b0b"
TEXT_2 = "#52514e"
GRID = "#e4e3df"
SERIES = ["#2a78d6", "#eb6834", "#1baf7a", "#eda100", "#e87ba4"]  # blue, orange, aqua, yellow, magenta
CPU_COLOR = {impl: SERIES[i] for i, impl in enumerate(CPU_ORDER)}

plt.rcParams.update({
    "font.family": "DejaVu Sans",          # hỗ trợ đầy đủ dấu tiếng Việt
    "font.size": 10,
    "axes.facecolor": SURFACE,
    "figure.facecolor": SURFACE,
    "axes.edgecolor": GRID,
    "axes.labelcolor": TEXT_2,
    "axes.titlecolor": TEXT_1,
    "axes.titlesize": 12,
    "axes.titleweight": "bold",
    "axes.titlelocation": "left",
    "axes.spines.top": False,
    "axes.spines.right": False,
    "axes.grid": True,
    "axes.axisbelow": True,
    "grid.color": GRID,
    "grid.linewidth": 0.8,
    "xtick.color": TEXT_2,
    "ytick.color": TEXT_2,
    "legend.frameon": False,
    "legend.labelcolor": TEXT_1,
    "lines.linewidth": 2,
    "lines.markersize": 5,
    "savefig.dpi": 200,
    "savefig.bbox": "tight",
})


def warn(msg: str) -> None:
    print(f"[CANH BAO] {msg}", file=sys.stderr)


# ----------------------------------------------------------------------------
# Đọc & làm sạch
# ----------------------------------------------------------------------------
def load_csv(path: Path, cols: list[str], numeric: list[str]) -> pd.DataFrame | None:
    """Đọc CSV; trả None nếu thiếu file / chỉ có header / sai cột."""
    if not path.exists():
        warn(f"Không thấy {path.name} -> bỏ qua biểu đồ liên quan.")
        return None
    df = pd.read_csv(path)
    missing = [c for c in cols if c not in df.columns]
    if missing:
        warn(f"{path.name} thiếu cột {missing} (xem METRICS.md) -> bỏ qua.")
        return None
    if df.empty:
        warn(f"{path.name} mới có header, chưa có số liệu -> bỏ qua.")
        return None
    for c in numeric:
        df[c] = pd.to_numeric(df[c], errors="coerce")
    df["impl"] = df["impl"].astype(str).str.strip() if "impl" in df else None
    bad = df[df["correct"] != 1]
    if len(bad):
        warn(f"{path.name}: {len(bad)} dòng correct != 1 bị loại: "
             f"{bad[['impl', 'N']].drop_duplicates().values.tolist() if 'impl' in bad else bad['N'].tolist()}")
        df = df[df["correct"] == 1]
    return df


def median_by(df: pd.DataFrame, keys: list[str], vals: list[str]) -> pd.DataFrame:
    """Nếu một (impl, N) có nhiều dòng (nhiều lần đo) -> lấy trung vị, đúng METRICS.md."""
    return df.groupby(keys, as_index=False)[vals].median().sort_values(keys)


def load_all(results: Path):
    cpu_parts = []
    for name in ("cpu_bench.csv", "cpu_opt_bench.csv"):
        d = load_csv(results / name, CPU_COLS, ["N", "time_ms", "gflops", "threads", "tile", "correct"])
        if d is not None:
            cpu_parts.append(d)
    cpu = (median_by(pd.concat(cpu_parts), ["impl", "N"], ["time_ms", "gflops"])
           if cpu_parts else None)

    gpu = load_csv(results / "gpu_bench.csv", GPU_COLS,
                   ["N", "kernel_ms", "h2d_ms", "d2h_ms", "e2e_ms", "gflops_kernel", "gflops_e2e", "correct"])
    gpu_name = None
    if gpu is not None:
        gpu_name = ", ".join(sorted(gpu["gpu_name"].dropna().astype(str).unique()))
        gpu = median_by(gpu, ["impl", "N"],
                        ["kernel_ms", "h2d_ms", "d2h_ms", "e2e_ms", "gflops_kernel", "gflops_e2e"])

    sys_ = load_csv(results / "systolic_cycles.csv", SYS_COLS,
                    ["array_r", "array_c", "N", "cycles", "pe_count", "macs_per_cycle_peak", "utilization", "correct"])
    if sys_ is not None:
        sys_ = sys_.groupby("N", as_index=False)[["cycles", "utilization", "pe_count"]].median()
        # utilization có thể ghi dạng 0..1 hoặc 0..100 -> chuẩn hoá về %
        if sys_["utilization"].max() <= 1.0:
            sys_["util_pct"] = sys_["utilization"] * 100
        else:
            sys_["util_pct"] = sys_["utilization"]
    return cpu, gpu, gpu_name, sys_


# ----------------------------------------------------------------------------
# Tiện ích vẽ
# ----------------------------------------------------------------------------
def log2_x(ax, ns) -> None:
    ax.set_xscale("log", base=2)
    ax.xaxis.set_major_locator(FixedLocator(sorted(ns)))
    ax.xaxis.set_minor_locator(NullLocator())
    ax.xaxis.set_major_formatter(FuncFormatter(lambda v, _: f"{int(v)}"))
    ax.set_xlabel("Kích thước ma trận N")


def end_label(ax, x, y, text, color_dot) -> None:
    """Nhãn trực tiếp ở cuối đường: chữ màu mực, chấm màu series mang danh tính."""
    ax.annotate(f"● {text}", xy=(x, y), xytext=(8, 0), textcoords="offset points",
                va="center", fontsize=9, color=TEXT_1)
    # tô lại chấm bằng màu series (vẽ đè ký tự đầu)
    ax.annotate("●", xy=(x, y), xytext=(8, 0), textcoords="offset points",
                va="center", fontsize=9, color=color_dot)


def watermark(fig, demo: bool) -> None:
    if demo:
        fig.text(0.99, 0.01, "DỮ LIỆU GIẢ — chỉ để chạy thử script", ha="right", va="bottom",
                 fontsize=8, color="#d03b3b")


def short_num(v: float) -> str:
    """Rút gọn số lớn cho nhãn biểu đồ: 23, 5.06K, 277.5K, 2.16M, 17.0M, 135.2M."""
    v = float(v)
    for div, suf in ((1e9, "G"), (1e6, "M"), (1e3, "K")):
        if abs(v) >= div:
            x = v / div
            return f"{x:.2f}{suf}" if abs(x) < 10 else f"{x:.1f}{suf}"
    return f"{int(round(v))}"


def spread_labels(ys: list[float], min_ratio: float = 1.18) -> list[float]:
    """Giãn nhãn trên trục log để không đè nhau."""
    order = np.argsort(ys)
    out = list(ys)
    for a, b in zip(order[:-1], order[1:]):
        if out[b] < out[a] * min_ratio:
            out[b] = out[a] * min_ratio
    return out


# ----------------------------------------------------------------------------
# Biểu đồ 1 — CPU nền: thời gian naive vs tiled (1 luồng)
# ----------------------------------------------------------------------------
def _ms_label(y: float) -> str:
    """Nhãn thời gian gọn: 0.13 / 9.49 / 121 / 3,530 / 106,962."""
    if y >= 100:
        return f"{y:,.0f}"
    if y >= 1:
        return f"{y:.2f}"
    return f"{y:.2f}"


def plot_cpu_time(cpu: pd.DataFrame, out: Path, demo: bool) -> None:
    """Thời gian chạy naive vs tiled (1 luồng, T=32) theo N, thang log-log.
    Cho thấy cache tiling tách khỏi naive ở N lớn (giảm cache miss)."""
    sub = cpu[cpu["impl"].isin(["naive", "tiled"])]
    if sub.empty or "naive" not in set(sub["impl"]):
        warn("Thiếu naive/tiled -> bỏ qua biểu đồ 1 (thời gian nền CPU).")
        return
    fig, ax = plt.subplots(figsize=(7.5, 4.5))
    for impl in ("naive", "tiled"):
        d = sub[sub["impl"] == impl]
        if d.empty:
            continue
        ax.plot(d["N"], d["time_ms"], marker="o", color=CPU_COLOR[impl],
                label=f"{impl} (1 luồng)", markeredgecolor=SURFACE, markeredgewidth=1.5)
        for x, y in zip(d["N"], d["time_ms"]):
            ax.annotate(_ms_label(y), xy=(x, y), xytext=(0, 7), textcoords="offset points",
                        ha="center", fontsize=8, color=TEXT_2)
    log2_x(ax, sub["N"].unique())
    ax.set_yscale("log")
    ax.set_ylabel("Thời gian (ms, thang log)")
    ax.set_title("Biểu đồ 1 — CPU nền: thời gian naive vs tiled (1 luồng, T=32)")
    ax.legend(loc="upper left", fontsize=9)
    ax.margins(x=0.06)
    watermark(fig, demo)
    fig.savefig(out / "01_cpu_time_naive_vs_tiled.png")
    plt.close(fig)


# ----------------------------------------------------------------------------
# Biểu đồ 2 & 3 — CPU ablation (GFLOPS theo N + speedup tại N cố định)
# ----------------------------------------------------------------------------
def plot_cpu(cpu: pd.DataFrame, out: Path, fixed_n: int, demo: bool) -> dict:
    impls = [i for i in CPU_ORDER if i in set(cpu["impl"])]
    extra = sorted(set(cpu["impl"]) - set(CPU_ORDER))
    if extra:
        warn(f"impl CPU lạ {extra} (METRICS.md chỉ cho {CPU_ORDER}) -> bỏ qua.")

    fig, ax = plt.subplots(figsize=(7.5, 4.5))
    last_pts = []
    for impl in impls:
        d = cpu[cpu["impl"] == impl]
        ax.plot(d["N"], d["gflops"], marker="o", color=CPU_COLOR[impl], label=impl,
                markeredgecolor=SURFACE, markeredgewidth=1.5)
        last_pts.append((impl, d["N"].iloc[-1], d["gflops"].iloc[-1]))
    log2_x(ax, cpu["N"].unique())
    ax.set_yscale("log")
    ax.set_ylabel("GFLOPS (thang log)")
    ax.set_title("Biểu đồ 2 — CPU: hiệu năng 4 mức tối ưu theo N")
    ys = spread_labels([p[2] for p in last_pts])
    for (impl, x, _), y in zip(last_pts, ys):
        end_label(ax, x, y, impl, CPU_COLOR[impl])
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.14), ncols=len(impls), fontsize=9)
    ax.margins(x=0.08)
    watermark(fig, demo)
    fig.savefig(out / "02_cpu_ablation_gflops.png")
    plt.close(fig)

    # 1b: speedup tại N cố định
    res = {}
    d = cpu[cpu["N"] == fixed_n].set_index("impl")
    if "naive" not in d.index:
        warn(f"Không có naive tại N={fixed_n} -> bỏ qua biểu đồ 1b (chọn N khác bằng --fixed-n).")
        return res
    base = d.loc["naive", "time_ms"]
    rows = [(i, base / d.loc[i, "time_ms"], d.loc[i, "time_ms"], d.loc[i, "gflops"]) for i in impls if i in d.index]
    res = {"fixed_n": fixed_n, "rows": rows}

    fig, ax = plt.subplots(figsize=(6.5, 4))
    names = [r[0] for r in rows]
    vals = [r[1] for r in rows]
    bars = ax.bar(names, vals, color=[CPU_COLOR[n] for n in names], width=0.6,
                  edgecolor=SURFACE, linewidth=2)
    for b, v in zip(bars, vals):
        ax.annotate(f"×{v:.1f}", xy=(b.get_x() + b.get_width() / 2, v), xytext=(0, 4),
                    textcoords="offset points", ha="center", fontsize=9, color=TEXT_1)
    ax.set_ylabel("Speedup so với naive (lần)")
    ax.set_title(f"Biểu đồ 3 — Ablation: speedup so với naive tại N = {fixed_n}")
    ax.grid(axis="x", visible=False)
    ax.set_ylim(0, max(vals) * 1.15)
    watermark(fig, demo)
    fig.savefig(out / f"03_cpu_speedup_N{fixed_n}.png")
    plt.close(fig)
    return res


# ----------------------------------------------------------------------------
# Biểu đồ 4 — GPU: tỷ trọng kernel vs truyền PCIe (H2D+D2H), cột 100% theo N
# ----------------------------------------------------------------------------
def plot_gpu_breakdown(gpu: pd.DataFrame, gpu_name: str | None, gpu_impl: str,
                       out: Path, demo: bool) -> None:
    """Cột chồng 100%: mỗi N tách thành %T_kernel và %truyền PCIe (H2D+D2H).
    Cho thấy với GPU rời, phần lớn thời gian E2E là chép dữ liệu qua PCIe."""
    if gpu_impl not in set(gpu["impl"]):
        warn(f"gpu_bench.csv không có '{gpu_impl}' -> bỏ qua biểu đồ 4 (breakdown).")
        return
    g = gpu[gpu["impl"] == gpu_impl].sort_values("N")
    pcie = g["h2d_ms"] + g["d2h_ms"]
    total = pcie + g["kernel_ms"]
    kpct = (g["kernel_ms"] / total * 100).to_numpy()
    ppct = (pcie / total * 100).to_numpy()
    xs = [str(int(n)) for n in g["N"]]

    fig, ax = plt.subplots(figsize=(7.8, 4.6))
    ax.bar(xs, kpct, color=SERIES[2], label="T_kernel (%)", edgecolor=SURFACE, linewidth=1.5)
    ax.bar(xs, ppct, bottom=kpct, color=SERIES[1], label="Truyền PCIe H2D + D2H (%)",
           edgecolor=SURFACE, linewidth=1.5)
    for i in range(len(xs)):
        ax.annotate(f"{kpct[i]:.1f}%", (i, kpct[i] / 2), ha="center", va="center",
                    fontsize=8, color="white")
        ax.annotate(f"{ppct[i]:.1f}%", (i, kpct[i] + ppct[i] / 2), ha="center", va="center",
                    fontsize=8, color="white")
    ax.set_ylim(0, 100)
    ax.set_ylabel("Tỷ trọng thời gian E2E (%)")
    ax.set_xlabel(f"Kích thước ma trận N ({gpu_impl} trên {gpu_name or 'GPU'})")
    ax.set_title(f"Biểu đồ 4 — GPU: tỷ trọng truyền PCIe vs kernel ({gpu_impl})")
    ax.grid(axis="x", visible=False)
    ax.legend(loc="lower center", bbox_to_anchor=(0.5, -0.24), ncols=2, fontsize=9)
    watermark(fig, demo)
    fig.savefig(out / "04_gpu_time_breakdown.png")
    plt.close(fig)


# ----------------------------------------------------------------------------
# Biểu đồ 5 — GPU vs CPU, điểm hoà vốn N*
# ----------------------------------------------------------------------------
def cpu_best(cpu: pd.DataFrame) -> pd.DataFrame:
    """CPU tốt nhất tại mỗi N = impl có time_ms nhỏ nhất (thường là simd/openmp)."""
    idx = cpu.groupby("N")["time_ms"].idxmin()
    return cpu.loc[idx, ["N", "impl", "time_ms"]].sort_values("N").reset_index(drop=True)


def breakeven(cpu_t: pd.Series, gpu_t: pd.Series):
    """
    N* = N nhỏ nhất mà GPU nhanh hơn CPU VÀ tiếp tục nhanh hơn ở mọi N lớn hơn đã đo.
    Chỉ xét các N có ở cả 2 bên. Trả (N*, ghi_chú).
    """
    common = sorted(set(cpu_t.index) & set(gpu_t.index))
    if not common:
        return None, "không có N chung giữa CPU và GPU"
    wins = [gpu_t[n] < cpu_t[n] for n in common]
    if not wins[-1]:
        return None, f"GPU chưa thắng CPU ở N lớn nhất đo chung ({common[-1]})"
    k = len(wins) - 1
    while k > 0 and wins[k - 1]:
        k -= 1
    note = f"≤ {common[0]} (GPU thắng ở mọi N đã đo)" if k == 0 else ""
    return common[k], note


def plot_gpu(cpu: pd.DataFrame, gpu: pd.DataFrame, gpu_name: str | None, gpu_impl: str,
             out: Path, demo: bool) -> dict:
    best = cpu_best(cpu)
    cpu_t = best.set_index("N")["time_ms"]

    res = {"cpu_best": best, "nstar": {}}
    for impl in sorted(gpu["impl"].unique()):
        g = gpu[gpu["impl"] == impl].set_index("N")
        res["nstar"][impl] = {
            "kernel": breakeven(cpu_t, g["kernel_ms"]),
            "e2e": breakeven(cpu_t, g["e2e_ms"]),
        }

    if gpu_impl not in set(gpu["impl"]):
        warn(f"gpu_bench.csv không có impl '{gpu_impl}' -> bỏ qua biểu đồ 2.")
        return res
    g = gpu[gpu["impl"] == gpu_impl]

    fig, ax = plt.subplots(figsize=(7.5, 4.8))
    best_impls = "/".join(sorted(best["impl"].unique()))
    series = [
        (f"CPU tốt nhất ({best_impls})", best["N"], best["time_ms"], SERIES[0], "-"),
        (f"GPU {gpu_impl} — chỉ kernel", g["N"], g["kernel_ms"], SERIES[1], "-"),
        (f"GPU {gpu_impl} — E2E (H2D+kernel+D2H)", g["N"], g["e2e_ms"], SERIES[2], "--"),
    ]
    last = []
    for label, x, y, col, ls in series:
        ax.plot(x, y, marker="o", color=col, ls=ls, label=label,
                markeredgecolor=SURFACE, markeredgewidth=1.5)
        last.append((label.split(" (")[0].split(" — ")[-1] if "GPU" in label else "CPU", x.iloc[-1], y.iloc[-1], col))
    log2_x(ax, sorted(set(best["N"]) | set(g["N"])))
    ax.set_yscale("log")
    ax.set_ylabel("Thời gian (ms, thang log)")
    title_gpu = f" trên {gpu_name}" if gpu_name else ""
    ax.set_title(f"Biểu đồ 5 — GPU{title_gpu} vs CPU: điểm hoà vốn N*")

    ymax = ax.get_ylim()[1]
    # hai nhãn N* đặt so le theo chiều dọc để không đè nhau khi hai N* gần nhau
    for (key, txt, col), dy in zip((("kernel", "N*_kernel", SERIES[1]), ("e2e", "N*_E2E", SERIES[2])), (-4, -24)):
        n, note = res["nstar"][gpu_impl][key]
        if n is not None:
            ax.axvline(n, color=col, lw=1.2, ls=":", zorder=1)
            ax.annotate(f"{txt} {'≤' if note else '='} {n}", xy=(n, ymax), xytext=(5, dy),
                        textcoords="offset points", va="top", fontsize=9, color=TEXT_1,
                        bbox=dict(boxstyle="round,pad=0.25", fc=SURFACE, ec=col, lw=1))

    ax.legend(loc="lower right", fontsize=8.5)
    ax.margins(x=0.05)
    watermark(fig, demo)
    fig.savefig(out / "05_gpu_vs_cpu_breakeven.png")
    plt.close(fig)
    return res


# ----------------------------------------------------------------------------
# Biểu đồ 6 — Systolic: C(N) và utilization (2 panel, chung trục N — không dùng 2 trục y)
# ----------------------------------------------------------------------------
def plot_systolic(s: pd.DataFrame, out: Path, demo: bool) -> None:
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(7, 5.6), sharex=True,
                                 gridspec_kw={"height_ratios": [3, 2], "hspace": 0.12})
    a1.plot(s["N"], s["cycles"], marker="o", color=SERIES[0], markeredgecolor=SURFACE, markeredgewidth=1.5)
    a1.set_yscale("log")
    a1.set_ylabel("Số chu kỳ C(N)\n(thang log)")
    a1.set_title("Biểu đồ 6 — Systolic Array 8×8 WS: số chu kỳ và hiệu suất PE theo N")
    for x, y in zip(s["N"], s["cycles"]):
        a1.annotate(short_num(y), xy=(x, y), xytext=(0, 7), textcoords="offset points",
                    ha="center", fontsize=8, color=TEXT_2)

    a2.plot(s["N"], s["util_pct"], marker="o", color=SERIES[0], markeredgecolor=SURFACE, markeredgewidth=1.5)
    a2.set_ylabel("PE utilization (%)")
    a2.set_ylim(0, 115)                 # chừa chỗ cho nhãn gần 100% (vd 99.3% tại N = 2048)
    a2.set_yticks([0, 25, 50, 75, 100])
    for x, y in zip(s["N"], s["util_pct"]):
        a2.annotate(f"{y:.1f}%", xy=(x, y), xytext=(0, 7), textcoords="offset points",
                    ha="center", fontsize=8, color=TEXT_2)
    log2_x(a2, s["N"].unique())
    a1.margins(y=0.15)
    watermark(fig, demo)
    fig.savefig(out / "06_systolic_cycles_util.png")
    plt.close(fig)


# ----------------------------------------------------------------------------
# summary.md — số liệu cho Mục 3.4 (so sánh chéo)
# ----------------------------------------------------------------------------
def write_summary(out: Path, cpu, gpu, gpu_name, sys_, cpu_res, gpu_res, demo: bool) -> None:
    L = ["# Tóm tắt số liệu (sinh tự động bởi plot_compare.py)", ""]
    if demo:
        L += ["> **DỮ LIỆU GIẢ — KHÔNG đưa vào báo cáo.**", ""]

    L += ["## CPU — GFLOPS đỉnh của từng mức tối ưu", "",
          "| impl | GFLOPS max | tại N |", "|---|---|---|"]
    if cpu is not None:
        for impl in [i for i in CPU_ORDER if i in set(cpu["impl"])]:
            d = cpu[cpu["impl"] == impl]
            r = d.loc[d["gflops"].idxmax()]
            L.append(f"| {impl} | {r.gflops:.2f} | {int(r.N)} |")
    else:
        L.append("| (chưa có số liệu) | | |")

    if cpu_res.get("rows"):
        L += ["", f"## Ablation tại N = {cpu_res['fixed_n']}", "",
              "| impl | time_ms | GFLOPS | Speedup vs naive |", "|---|---|---|---|"]
        for impl, sp, t, gf in cpu_res["rows"]:
            L.append(f"| {impl} | {t:.3f} | {gf:.2f} | ×{sp:.1f} |")

    L += ["", f"## GPU{' — ' + gpu_name if gpu_name else ''}", ""]
    if gpu is not None:
        L += ["| impl | GFLOPS kernel max (tại N) | GFLOPS E2E max (tại N) | % copy PCIe (N nhỏ nhất) | % copy PCIe (N lớn nhất) |",
              "|---|---|---|---|---|"]
        pcie = lambda row: (row.h2d_ms + row.d2h_ms) / row.e2e_ms * 100  # noqa: E731
        for impl in sorted(gpu["impl"].unique()):
            d = gpu[gpu["impl"] == impl]
            r = d.loc[d["gflops_kernel"].idxmax()]
            re = d.loc[d["gflops_e2e"].idxmax()]
            small = d.loc[d["N"].idxmin()]
            big = d.loc[d["N"].idxmax()]
            L.append(f"| {impl} | {r.gflops_kernel:.1f} (N={int(r.N)}) | {re.gflops_e2e:.1f} (N={int(re.N)}) | "
                     f"{pcie(small):.1f}% (N={int(small.N)}) | {pcie(big):.1f}% (N={int(big.N)}) |")
        L += ["", "% copy PCIe = (T_H2D + T_D2H) / T_E2E × 100%."]
        if gpu_res.get("nstar"):
            L += ["", "### Điểm hoà vốn N* (so với CPU tốt nhất tại cùng N)", "",
                  "| GPU impl | N*_kernel | N*_E2E |", "|---|---|---|"]
            for impl, v in gpu_res["nstar"].items():
                def fmt(x):
                    n, note = x
                    return note if note else (str(n) if n else "—")
                L.append(f"| {impl} | {fmt(v['kernel'])} | {fmt(v['e2e'])} |")
    else:
        L.append("(chưa có số liệu)")

    L += ["", "## Systolic 8×8 WS (int16 MAC, acc int32)", ""]
    if sys_ is not None:
        L += ["| N | cycles | utilization |", "|---|---|---|"]
        for _, r in sys_.iterrows():
            L.append(f"| {int(r.N)} | {int(r.cycles):,} | {r.util_pct:.1f}% |")
        L += ["", "Thông lượng đỉnh lý thuyết: 64 MAC/chu kỳ = 128 ops/chu kỳ. "
              "Không đổi sang ms (theo METRICS.md)."]
    else:
        L.append("(chưa có số liệu)")

    (out / "summary.md").write_text("\n".join(L) + "\n", encoding="utf-8")


# ----------------------------------------------------------------------------
# Dữ liệu giả (chỉ để chạy thử khi các bạn chưa đẩy CSV)
# ----------------------------------------------------------------------------
def make_demo_data(d: Path) -> None:
    rng = np.random.default_rng(15)
    d.mkdir(parents=True, exist_ok=True)
    flops = lambda n: 2.0 * n ** 3  # noqa: E731

    cpu_n = [64, 128, 256, 512, 1024, 2048]
    peak = {"naive": 1.2, "tiled": 4.5, "openmp": 28.0, "simd": 75.0}
    rows_a, rows_b = [], []
    for n in cpu_n:
        for impl, p in peak.items():
            if impl == "naive":
                g = p * (1.6 if n <= 256 else 1.0 if n <= 512 else 0.55)
            else:
                g = p * n ** 2 / (n ** 2 + 180 ** 2)
            g *= rng.uniform(0.95, 1.05)
            t = flops(n) / (g * 1e9) * 1e3
            row = ["cpu", impl, n, round(t, 4), round(g, 3),
                   8 if impl in ("openmp", "simd") else 1, 64 if impl != "naive" else 0, 1]
            (rows_a if impl in ("naive", "tiled") else rows_b).append(row)
    pd.DataFrame(rows_a, columns=CPU_COLS).to_csv(d / "cpu_bench.csv", index=False)
    pd.DataFrame(rows_b, columns=CPU_COLS).to_csv(d / "cpu_opt_bench.csv", index=False)

    gpu_rows = []
    for n in [64, 128, 256, 512, 1024, 2048, 4096]:
        h2d = 0.06 + 2 * n * n * 4 / 6e9 * 1e3
        d2h = 0.04 + n * n * 4 / 6e9 * 1e3
        for impl, p, k0 in (("cuda_naive", 350.0, 0.02), ("cublas", 4200.0, 0.015)):
            g = p * n ** 2 / (n ** 2 + 400 ** 2)
            k = (flops(n) / (g * 1e9) * 1e3 + k0) * rng.uniform(0.95, 1.05)
            e2e = h2d + k + d2h
            gpu_rows.append(["gpu", impl, n, round(k, 4), round(h2d, 4), round(d2h, 4), round(e2e, 4),
                             round(flops(n) / (k * 1e6), 2), round(flops(n) / (e2e * 1e6), 2), "Tesla T4", 1])
    pd.DataFrame(gpu_rows, columns=GPU_COLS).to_csv(d / "gpu_bench.csv", index=False)

    sys_rows = []
    for n in [8, 64, 128, 256, 512, 1024, 2048]:
        k = int(np.ceil(n / 8))
        cyc = k ** 2 * (n + 15)             # mô hình WS streaming đã chốt: C(N) = K² × (N + 15)
        sys_rows.append(["systolic", 8, 8, n, cyc, 64, 64, round(n ** 3 / (64 * cyc), 6), 1])
    pd.DataFrame(sys_rows, columns=SYS_COLS).to_csv(d / "systolic_cycles.csv", index=False)


# ----------------------------------------------------------------------------
def main() -> None:
    try:  # tránh lỗi in tiếng Việt trên console Windows cũ
        sys.stdout.reconfigure(errors="replace")
        sys.stderr.reconfigure(errors="replace")
    except Exception:
        pass
    repo = Path(__file__).resolve().parent.parent
    ap = argparse.ArgumentParser(description="Vẽ biểu đồ so sánh CPU/GPU/Systolic (Nhóm 15)")
    ap.add_argument("--results", type=Path, default=repo / "results", help="thư mục chứa CSV")
    ap.add_argument("--out", type=Path, default=None, help="thư mục xuất ảnh (mặc định results/plots)")
    ap.add_argument("--fixed-n", type=int, default=1024, help="N cố định cho ablation (biểu đồ 1b)")
    ap.add_argument("--gpu-impl", default="cublas", help="impl GPU vẽ ở biểu đồ 2 (cublas|cuda_naive)")
    ap.add_argument("--demo", action="store_true", help="sinh dữ liệu GIẢ để chạy thử")
    a = ap.parse_args()

    results = a.results
    out = a.out or (repo / "results" / "plots")
    if a.demo:
        results = repo / "scripts" / "mock_data"
        make_demo_data(results)
        out = a.out or (repo / "results" / "plots" / "demo")
        print(f"[DEMO] Đã sinh dữ liệu giả vào {results}")
    out.mkdir(parents=True, exist_ok=True)

    cpu, gpu, gpu_name, sys_ = load_all(results)
    cpu_res, gpu_res = {}, {}
    if cpu is not None:
        plot_cpu_time(cpu, out, a.demo)                 # biểu đồ 1
        cpu_res = plot_cpu(cpu, out, a.fixed_n, a.demo)  # biểu đồ 2 & 3
    if gpu is not None:
        plot_gpu_breakdown(gpu, gpu_name, a.gpu_impl, out, a.demo)  # biểu đồ 4
    if cpu is not None and gpu is not None:
        gpu_res = plot_gpu(cpu, gpu, gpu_name, a.gpu_impl, out, a.demo)  # biểu đồ 5
    elif gpu is not None:
        warn("Có GPU nhưng chưa có CPU -> chưa tính được N*, bỏ qua biểu đồ 5.")
    if sys_ is not None:
        plot_systolic(sys_, out, a.demo)                # biểu đồ 6
    write_summary(out, cpu, gpu, gpu_name, sys_, cpu_res, gpu_res, a.demo)
    print(f"Xong. Ảnh và summary.md ở: {out}")


if __name__ == "__main__":
    main()
