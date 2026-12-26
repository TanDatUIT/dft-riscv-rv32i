#!/usr/bin/env python3
"""Parse real Cadence Genus / LEC / Innovus / Modus 23.12 / Xcelium logs from Lab DFT-05."""
import os
import re
import sys


def rd(path: str) -> str:
    return open(path, "r", encoding="utf-8", errors="ignore").read() if os.path.exists(path) else ""


def parse_qor(path: str):
    t = rd(path)
    m_slk = re.search(r"i_clk\s+([-\d.]+)\s+([-\d.]+)\s+(\d+)", t)
    m_seq = re.search(r"Sequential Instance Count\s+(\d+)", t)
    m_tot = re.search(r"Leaf Instance Count\s+(\d+)", t)
    m_are = re.search(r"Total Cell Area \(Cell\+Physical\)\s+([\d.]+)", t)
    return {
        "slack": float(m_slk.group(1)) if m_slk else None,
        "seq": int(m_seq.group(1)) if m_seq else None,
        "leaf": int(m_tot.group(1)) if m_tot else None,
        "area": float(m_are.group(1)) if m_are else None,
    }


def parse_modus_atcov(log_path: str):
    t = rd(log_path)
    st = re.findall(r"Total Static\s+([\d.]+)\s+([\d.]+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)", t)
    dy = re.findall(r"Total Dynamic\s+([\d.]+)\s+([\d.]+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)", t)
    return (st[-1] if st else None), (dy[-1] if dy else None)


def parse_scan_cycles_tve005(log_path: str):
    """Extract exact scan-shift cycles from Modus TVE-005 (first 3 occurrences = write_vectors stil)."""
    t = rd(log_path)
    matches = re.findall(r"INFO \(TVE-005\): Created (\d+) total cycles, of which \d+ are test cycles, (\d+) are scan cycles", t)
    # First 3 entries correspond to Flush + Stuck-At + Transition LOC (next 3 are identical for verilog export)
    first3 = matches[:3]
    return sum(int(x[1]) for x in first3) if first3 else None


def parse_xrun(log_path: str):
    t = rd(log_path)
    m = re.search(
        r"Cumulative Results:\s+Number of Files Simulated:\s+(\d+)\s+"
        r"Total Number of Cycles:\s+(\d+)\s+Total Number of Tests:\s+(\d+)\s+"
        r"- Total Passed Tests:\s+(\d+)\s+- Total Failed Tests:\s+(\d+)\s+"
        r"Total Number of Compares:\s+(\d+)\s+- Total Good Compares:\s+(\d+)\s+- Total Miscompares:\s+(\d+)",
        t,
    )
    return m.groups() if m else None


def parse_lec(log_path: str):
    t = rd(log_path)
    m_eq = re.search(r"Equivalent\s+\d+\s+\d+\s+(\d+)", t)
    m_neq = re.search(r"Non-equivalent\s+\d+\s+\d+\s+(\d+)", t)
    return (int(m_eq.group(1)) if m_eq else None), (int(m_neq.group(1)) if m_neq else 0)


def main() -> int:
    tags = sys.argv[1:] if len(sys.argv) > 1 else ["baseline", "fullscan", "pnr", "comp"]
    base = parse_qor("reports/baseline/qor_baseline.rpt")
    base_area = base["area"]
    si_pins = {"fullscan": 8, "pnr": 8, "comp": 2}

    print("=== Lab DFT-05 Measured Summary (rv32i_core | GPDK 45nm | Real vm1 Logs) ===")
    for tag in tags:
        if tag == "baseline":
            print(f"[baseline] FFs={base['seq']} | Cells={base['leaf']} | Area={base['area']:.3f} um^2 | Setup WNS={base['slack']:+.1f} ps")
            continue
        if tag in ("fullscan", "comp"):
            qor = parse_qor(f"reports/dft/qor_{tag}.rpt")
            ovh = f" ({100.0*(qor['area']-base_area)/base_area:+.2f}%)" if (qor["area"] and base_area) else ""
            lec_file = "reports/dft/lec_dft.log" if tag == "fullscan" else "reports/dft/lec_comp.log"
            eq, neq = parse_lec(lec_file)
            print(f"[{tag}] FFs={qor['seq']} | Cells={qor['leaf']} | Area={qor['area']:.3f} um^2{ovh} | Setup WNS={qor['slack']:+.1f} ps | LEC={eq} Eq / {neq} Non-eq")
        else:
            eq, neq = parse_lec("reports/pnr/lec_post_pnr.log")
            print(f"[{tag}] Post-PnR Innovus Reordered Netlist | LEC={eq} Eq / {neq} Non-eq")

        st, dy = parse_modus_atcov(f"logs/modus_{tag}.log")
        if st:
            print(f"   Stuck-At (Static)   : ATCov={st[0]}% (Tested={st[3]}/{st[2]}, Red={st[5]}, Untested={st[6]})")
        if dy:
            print(f"   Transition LOC (Dyn): ATCov={dy[0]}% | Global={dy[1]}% (Tested={dy[3]}/{dy[2]}, Untested={dy[6]})")
        sc = parse_scan_cycles_tve005(f"logs/modus_{tag}.log")
        xr = parse_xrun(f"logs/xrun_{tag}.log")
        if xr:
            tdv_str = f" | Scan-In TDV={sc*si_pins[tag]:,} bits ({sc:,} shift cyc x {si_pins[tag]} SI)" if sc else ""
            print(f"   Xcelium GLS         : {xr[3]}/{xr[2]} PASS | {xr[1]} Total Cyc | {xr[6]} Cmp | {xr[7]} Fail{tdv_str}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
