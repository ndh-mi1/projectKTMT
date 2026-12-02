#!/usr/bin/env python3
"""
make_env.py — Tự sinh file results/env_<owner>.json (cấu hình máy đo) theo env.template.json.
Tác giả: Nguyễn Thanh Cương (P5, MSSV 202418857) — Nhóm 15 (MI4344)

Cách chạy (từ thư mục gốc repo):
  python scripts/make_env.py --owner cuong
  python scripts/make_env.py --owner cuong --compiler "N/A (chi chay scripts Python)"

Tự phát hiện: tên CPU, số lõi logic, RAM (GB), hệ điều hành, phiên bản Python, gcc (nếu có).
Các trường gpu / cuda / icarus mặc định "N/A" — Long/Huy truyền thêm --gpu, --cuda, --icarus.
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import platform
import shutil
import subprocess
import sys
from pathlib import Path


def cpu_name() -> str:
    system = platform.system()
    try:
        if system == "Windows":
            import winreg
            key = winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE,
                                 r"HARDWARE\DESCRIPTION\System\CentralProcessor\0")
            return winreg.QueryValueEx(key, "ProcessorNameString")[0].strip()
        if system == "Linux":
            for line in Path("/proc/cpuinfo").read_text().splitlines():
                if line.startswith("model name"):
                    return line.split(":", 1)[1].strip()
        if system == "Darwin":
            return subprocess.check_output(["sysctl", "-n", "machdep.cpu.brand_string"], text=True).strip()
    except Exception:
        pass
    return platform.processor() or "unknown"


def ram_gb() -> float:
    system = platform.system()
    try:
        if system == "Windows":
            import ctypes

            class MEMSTAT(ctypes.Structure):
                _fields_ = [("dwLength", ctypes.c_ulong), ("dwMemoryLoad", ctypes.c_ulong),
                            ("ullTotalPhys", ctypes.c_ulonglong), ("ullAvailPhys", ctypes.c_ulonglong),
                            ("ullTotalPageFile", ctypes.c_ulonglong), ("ullAvailPageFile", ctypes.c_ulonglong),
                            ("ullTotalVirtual", ctypes.c_ulonglong), ("ullAvailVirtual", ctypes.c_ulonglong),
                            ("ullAvailExtendedVirtual", ctypes.c_ulonglong)]
            m = MEMSTAT()
            m.dwLength = ctypes.sizeof(MEMSTAT)
            ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
            return round(m.ullTotalPhys / 2**30, 1)
        if system == "Linux":
            for line in Path("/proc/meminfo").read_text().splitlines():
                if line.startswith("MemTotal"):
                    return round(int(line.split()[1]) / 2**20, 1)
        if system == "Darwin":
            return round(int(subprocess.check_output(["sysctl", "-n", "hw.memsize"], text=True)) / 2**30, 1)
    except Exception:
        pass
    return 0


def os_name() -> str:
    system = platform.system()
    if system == "Windows":
        # Windows 11 vẫn báo release "10"; build >= 22000 là Windows 11
        build = int(platform.version().split(".")[-1]) if platform.version() else 0
        return f"Windows {'11' if build >= 22000 else platform.release()} (build {build})"
    if system == "Darwin":
        return f"macOS {platform.mac_ver()[0]}"
    return f"{system} {platform.release()}"


def gcc_version() -> str:
    gcc = shutil.which("gcc")
    if not gcc:
        return "N/A"
    try:
        return subprocess.check_output([gcc, "--version"], text=True).splitlines()[0].strip()
    except Exception:
        return "N/A"


def main() -> None:
    try:  # tránh lỗi in tiếng Việt trên console Windows cũ
        sys.stdout.reconfigure(errors="replace")
        sys.stderr.reconfigure(errors="replace")
    except Exception:
        pass
    repo = Path(__file__).resolve().parent.parent
    ap = argparse.ArgumentParser(description="Sinh results/env_<owner>.json")
    ap.add_argument("--owner", required=True, help="tên không dấu: nam | khuong | long | huy | cuong")
    ap.add_argument("--compiler", default=None, help="mặc định: dòng đầu của gcc --version (nếu có)")
    ap.add_argument("--gpu", default="N/A")
    ap.add_argument("--cuda", default="N/A")
    ap.add_argument("--icarus", default="N/A")
    ap.add_argument("--force", action="store_true", help="ghi đè nếu file đã tồn tại")
    a = ap.parse_args()

    env = {
        "owner": a.owner,
        "cpu": cpu_name(),
        "cores": os.cpu_count() or 0,
        "ram_gb": ram_gb(),
        "os": os_name(),
        "compiler": a.compiler or gcc_version(),
        "gpu": a.gpu,
        "cuda": a.cuda,
        "icarus": a.icarus,
        "python": platform.python_version(),
        "date": dt.date.today().isoformat(),
    }
    out = repo / "results" / f"env_{a.owner}.json"
    if out.exists() and not a.force:
        sys.exit(f"{out} đã tồn tại. Thêm --force để ghi đè.")
    out.write_text(json.dumps(env, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Đã ghi {out}:")
    print(json.dumps(env, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
