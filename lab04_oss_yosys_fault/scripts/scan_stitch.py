#!/usr/bin/env python3
"""
Lab DFT-04: Automatic Muxed-Scan Chain Stitcher on Yosys JSON Netlist.
Reads outputs/alu_synth.json, inserts a 2:1 $_MUX_ before every DFF's D pin,
stitches Q -> SI across all FFs, exposes (i_se, i_scan_in, o_scan_out),
writes outputs/alu_scan.json and reports/scan_chains.rpt.
"""
import json
import os
import sys

IN_JSON = "outputs/alu_synth.json"
OUT_JSON = "outputs/alu_scan.json"
OUT_RPT = "reports/scan_chains.rpt"
OUT_LEN = "outputs/scan_chain_len.vh"


def find_max_bit_id(mod: dict) -> int:
    max_id = 1
    for p in mod.get("ports", {}).values():
        for b in p.get("bits", []):
            if isinstance(b, int) and b > max_id:
                max_id = b
    for c in mod.get("cells", {}).values():
        for conns in c.get("connections", {}).values():
            for b in conns:
                if isinstance(b, int) and b > max_id:
                    max_id = b
    for n in mod.get("netnames", {}).values():
        for b in n.get("bits", []):
            if isinstance(b, int) and b > max_id:
                max_id = b
    return max_id


def is_dff_cell(ctype: str) -> bool:
    return ctype.startswith("$_DFF_") or ctype.startswith("$_ADFF_") or ctype.startswith("$_SDFF_")


def main() -> int:
    with open(IN_JSON, "r", encoding="utf-8") as f:
        data = json.load(f)

    top_name = "alu_pipe"
    mod = data["modules"][top_name]
    cells = mod["cells"]

    dff_names = sorted([name for name, c in cells.items() if is_dff_cell(c["type"])])
    if not dff_names:
        print("[ERROR] No DFF cells found in Yosys netlist!", file=sys.stderr)
        return 1

    # Sanity check: ensure single rising-edge clock domain (matches EDA Scan DRC!)
    clk_nets = set()
    for name in dff_names:
        ctype = cells[name]["type"]
        if "_N" in ctype.split("DFF_")[1][:1]:
            print(f"[ERROR] Negedge FF {name} ({ctype}) requires clock-mixing/lockup handling!", file=sys.stderr)
            return 1
        clk_nets.add(cells[name]["connections"]["C"][0])
    if len(clk_nets) != 1:
        print(f"[ERROR] Multi-clock design detected ({len(clk_nets)} clocks); add lockup latches!", file=sys.stderr)
        return 1

    next_bit = find_max_bit_id(mod) + 1

    def alloc_bit() -> int:
        nonlocal next_bit
        b = next_bit
        next_bit += 1
        return b

    se_bit = alloc_bit()
    si_bit = alloc_bit()

    # Add DFT top-level ports
    mod["ports"]["i_se"] = {"direction": "input", "bits": [se_bit]}
    mod["ports"]["i_scan_in"] = {"direction": "input", "bits": [si_bit]}

    mod["netnames"]["i_se"] = {"hide_name": 0, "bits": [se_bit], "attributes": {}}
    mod["netnames"]["i_scan_in"] = {"hide_name": 0, "bits": [si_bit], "attributes": {}}

    prev_q = si_bit
    new_cells = {}
    chain_rows = []

    for idx, dff_name in enumerate(dff_names):
        cell = cells[dff_name]
        orig_d = cell["connections"]["D"][0]
        q_bit = cell["connections"]["Q"][0]
        mux_y = alloc_bit()

        mux_name = f"$dft_scan_mux_{idx}"
        new_cells[mux_name] = {
            "hide_name": 1,
            "type": "$_MUX_",
            "parameters": {},
            "attributes": {},
            "port_directions": {"A": "input", "B": "input", "S": "input", "Y": "output"},
            "connections": {
                "A": [orig_d],   # S == 0 -> Functional D
                "B": [prev_q],   # S == 1 -> Scan In (previous Q or i_scan_in)
                "S": [se_bit],
                "Y": [mux_y],
            },
        }
        cell["connections"]["D"] = [mux_y]
        chain_rows.append((idx, dff_name, cell["type"], prev_q, q_bit))
        prev_q = q_bit

    cells.update(new_cells)

    # Connect final Q to o_scan_out
    mod["ports"]["o_scan_out"] = {"direction": "output", "bits": [prev_q]}
    mod["netnames"]["o_scan_out"] = {"hide_name": 0, "bits": [prev_q], "attributes": {}}

    os.makedirs("outputs", exist_ok=True)
    os.makedirs("reports", exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)

    with open(OUT_LEN, "w", encoding="utf-8") as f:
        f.write(f"localparam integer LP_SCAN_LEN = {len(chain_rows)};\n")

    with open(OUT_RPT, "w", encoding="utf-8") as f:
        f.write("=" * 78 + "\n")
        f.write(f"Open-Source DFT Scan Chain Report | Top: {top_name} | Length: {len(chain_rows)} FFs\n")
        f.write("Shift Enable: i_se (active high) | Scan In: i_scan_in | Scan Out: o_scan_out\n")
        f.write("-" * 78 + "\n")
        f.write(f"{'Idx':<5} {'DFF Cell Instance':<42} {'Primitive':<16} {'SI->Q'}\n")
        f.write("-" * 78 + "\n")
        for idx, name, ctype, si_b, q_b in chain_rows:
            f.write(f"{idx:<5} {name:<42} {ctype:<16} {si_b}->{q_b}\n")
        f.write("=" * 78 + "\n")

    print(f"[SCAN_STITCH] Stitched {len(chain_rows)} FFs into 1 scan chain -> {OUT_JSON}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
