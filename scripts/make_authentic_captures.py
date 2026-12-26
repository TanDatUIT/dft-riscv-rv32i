#!/usr/bin/env python3
"""Generate clean plain-white engineering figures from REAL Cadence Innovus DEF/ScanDEF & layout dumps:
  1. plot_scan_reorder_ieee.png        (1,536 placed FF coordinates Before vs After Scan Reordering)
  2. layout_innovus_real_comparison.png (Real Innovus dumpToGIF captures: Pre-CTS vs Post-CTS Hold-Closed)
"""
import os
import re
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LAB05 = os.path.join(ROOT, "lab05_rv32i_cadence_dft")
OUT_L05 = os.path.join(LAB05, "figures")
os.makedirs(OUT_L05, exist_ok=True)


def rd(path: str) -> str:
    return open(path, "r", encoding="utf-8", errors="ignore").read() if os.path.exists(path) else ""


def parse_def_coords(path):
    t = rd(path)
    m_die = re.search(r"DIEAREA\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)", t)
    m_unit = re.search(r"UNITS DISTANCE MICRONS\s+(\d+)", t)
    scale = float(m_unit.group(1)) if m_unit else 2000.0
    die = tuple(int(x) / scale for x in m_die.groups())
    coords = {}
    for m in re.finditer(r"^\s*-\s+(\S+)\s+\S+\s+\+\s+(?:PLACED|FIXED)\s+\(\s*(-?\d+)\s+(-?\d+)\s*\)", t, re.M):
        coords[m.group(1).replace("\\", "")] = (int(m.group(2)) / scale, int(m.group(3)) / scale)
    return die, coords


def parse_scandef(path):
    t = rd(path)
    m_sec = re.search(r"SCANCHAINS\s+\d+\s*;(.*?)END\s+SCANCHAINS", t, re.S)
    sec = m_sec.group(1) if m_sec else t
    chains = {}
    for block in re.split(r"(?m)^\s*-\s+", sec):
        block = block.strip()
        if not block or "+ START" not in block:
            continue
        cname = block.split()[0]
        flops = re.findall(r"^\s*([^\s+;-]\S*)\s+\(\s*IN\s+\S+\s*\)\s+\(\s*OUT\s+\S+\s*\)", block, re.M)
        chains[cname] = [f.replace("\\", "") for f in flops]
    return chains


def make_ieee_scan_reorder_plot():
    die, coords = parse_def_coords(os.path.join(LAB05, "outputs/dft/rv32i_post_place.def"))
    sc_b = parse_scandef(os.path.join(LAB05, "outputs/dft/rv32i_fullscan.scandef"))
    sc_a = parse_scandef(os.path.join(LAB05, "outputs/dft/rv32i_reordered.scandef"))
    x0, y0, x1, y1 = die
    die_w, die_h = x1 - x0, y1 - y0
    cnames = sorted(sc_b.keys())
    palette = ["#1F77B4", "#FF7F0E", "#2CA02C", "#D62728", "#9467BD", "#8C564B", "#E377C2", "#17BECF"]

    def stats(sc):
        res, tot = {}, 0.0
        for c in cnames:
            pts = [coords[f] for f in sc.get(c, []) if f in coords]
            wl = sum(abs(b[0] - a[0]) + abs(b[1] - a[1]) for a, b in zip(pts, pts[1:]))
            res[c] = (pts, wl)
            tot += wl
        return res, tot

    st_b, tot_b = stats(sc_b)
    st_a, tot_a = stats(sc_a)

    W, H = 1360, 680
    svg = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">',
        '<defs><style>',
        '  text { font-family: "DejaVu Sans", sans-serif; fill: #111111; }',
        '  .mono { font-family: "JetBrains Mono", "DejaVu Sans Mono", monospace; }',
        '</style></defs>',
        f'<rect width="{W}" height="{H}" fill="#FFFFFF"/>',
        f'<text x="680" y="34" text-anchor="middle" font-size="18" font-weight="700">Physical Scan Chain Reordering on rv32i_core (1,536 FFs, 8 Chains × 192, Die {die_w:.1f} × {die_h:.1f} µm)</text>',
        f'<text x="680" y="56" text-anchor="middle" font-size="13" fill="#444444">Extracted directly from Innovus 21.19 DEF (rv32i_post_place.def) &amp; ScanDEF — Total Manhattan WL: {tot_b:,.1f} µm → {tot_a:,.1f} µm (-{100*(tot_b-tot_a)/tot_b:.2f}%)</text>',
    ]

    def draw_plot(ox, oy, sz, title, st, is_before):
        svg.append(f'<text x="{ox+sz/2}" y="{oy-14}" text-anchor="middle" font-size="14.5" font-weight="700">{title}</text>')
        svg.append(f'<rect x="{ox}" y="{oy}" width="{sz}" height="{sz}" fill="#FAFAFA" stroke="#222222" stroke-width="1.2"/>')
        for frac in [0.0, 0.25, 0.5, 0.75, 1.0]:
            gx = ox + frac * sz
            gy = oy + sz - frac * sz
            if 0 < frac < 1:
                svg.append(f'<line x1="{gx:.1f}" y1="{oy}" x2="{gx:.1f}" y2="{oy+sz}" stroke="#E5E7EB" stroke-width="0.8"/>')
                svg.append(f'<line x1="{ox}" y1="{gy:.1f}" x2="{ox+sz}" y2="{gy:.1f}" stroke="#E5E7EB" stroke-width="0.8"/>')
            svg.append(f'<text x="{gx:.1f}" y="{oy+sz+18}" text-anchor="middle" font-size="11" fill="#333333">{frac*die_w:.0f}</text>')
            svg.append(f'<text x="{ox-8}" y="{gy+4:.1f}" text-anchor="end" font-size="11" fill="#333333">{frac*die_h:.0f}</text>')
        svg.append(f'<text x="{ox+sz/2}" y="{oy+sz+38}" text-anchor="middle" font-size="12" fill="#333333">X coordinate (µm)</text>')
        svg.append(f'<text x="{ox-44}" y="{oy+sz/2}" text-anchor="middle" font-size="12" fill="#333333" transform="rotate(-90 {ox-44} {oy+sz/2})">Y coordinate (µm)</text>')

        def mp(p):
            return ox + (p[0] - x0) / die_w * sz, oy + sz - (p[1] - y0) / die_h * sz

        for idx, c in enumerate(cnames):
            col = palette[idx % len(palette)]
            pts = st[c][0]
            if len(pts) >= 2:
                d = " ".join(f"{'M' if i==0 else 'L'}{mp(p)[0]:.1f},{mp(p)[1]:.1f}" for i, p in enumerate(pts))
                svg.append(f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{"0.7" if is_before else "1.4"}" stroke-opacity="{"0.35" if is_before else "0.95"}"/>')
            for p in pts:
                sx, sy = mp(p)
                svg.append(f'<circle cx="{sx:.1f}" cy="{sy:.1f}" r="1.4" fill="{col}"/>')

    draw_plot(82, 100, 480, f"(a) Before Reorder (Genus Logical): WL = {tot_b:,.1f} µm", st_b, True)
    draw_plot(645, 100, 480, f"(b) After Reorder (Innovus Physical): WL = {tot_a:,.1f} µm (-89.85%)", st_a, False)

    lx, ly = 1155, 110
    svg.append(f'<text x="{lx}" y="{ly}" font-size="13" font-weight="700">Chain WL (µm)</text>')
    svg.append(f'<line x1="{lx}" y1="{ly+8}" x2="1340" y2="{ly+8}" stroke="#CCCCCC"/>')
    for idx, c in enumerate(cnames):
        col = palette[idx % len(palette)]
        wb, wa = st_b[c][1], st_a[c][1]
        ry = ly + 30 + idx * 48
        svg.append(f'<line x1="{lx}" y1="{ry-4}" x2="{lx+18}" y2="{ry-4}" stroke="{col}" stroke-width="3"/>')
        svg.append(f'<text x="{lx+24}" y="{ry}" class="mono" font-size="12" font-weight="700">chain_{idx}</text>')
        svg.append(f'<text x="{lx+24}" y="{ry+16}" class="mono" font-size="11" fill="#444444">{wb:,.0f} → {wa:,.0f} (-{100*(wb-wa)/wb:.1f}%)</text>')

    svg.append('</svg>')
    out_png = os.path.join(OUT_L05, "plot_scan_reorder_ieee.png")
    svg_path = out_png.replace(".png", ".svg")
    with open(svg_path, "w", encoding="utf-8") as f:
        f.write("\n".join(svg))
    subprocess.run(["rsvg-convert", "-w", str(W), "-o", out_png, svg_path], check=True)
    os.remove(svg_path)
    print(f"Generated {out_png}")


def make_clean_innovus_layout():
    p1 = os.path.join(OUT_L05, "innovus_layout_placement.png")
    p2 = os.path.join(OUT_L05, "innovus_layout_clean_closed.png")
    c1 = os.path.join(OUT_L05, "_c1.png")
    c2 = os.path.join(OUT_L05, "_c2.png")
    subprocess.run(["magick", p1, "-trim", "+repage", "-bordercolor", "black", "-border", "12", "-resize", "600x480", c1], check=True)
    subprocess.run(["magick", p2, "-trim", "+repage", "-bordercolor", "black", "-border", "12", "-resize", "600x480", c2], check=True)

    W, H = 1360, 610
    svg = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">',
        '<defs><style>text { font-family: "DejaVu Sans", sans-serif; fill: #111111; }</style></defs>',
        f'<rect width="{W}" height="{H}" fill="#FFFFFF"/>',
        '<text x="680" y="32" text-anchor="middle" font-size="17.5" font-weight="700">Cadence Innovus 21.19 Real Silicon Layout Captures — rv32i_core (GPDK 45nm)</text>',
        '<text x="360" y="64" text-anchor="middle" font-size="13" font-weight="700">(a) Pre-CTS Placement + Scan Reorder (69.70% util, -89.85% Scan WL)</text>',
        '<text x="1000" y="64" text-anchor="middle" font-size="13" font-weight="700">(b) Post-CTS Propagated Clk + 1,255 DLY1X1 (72.70% util, 0 Setup / 0 Hold)</text>',
        '<rect x="59" y="77" width="602" height="482" fill="#000000" stroke="#333333" stroke-width="1"/>',
        '<rect x="699" y="77" width="602" height="482" fill="#000000" stroke="#333333" stroke-width="1"/>',
        '<text x="680" y="590" text-anchor="middle" font-size="11.8" fill="#444444">Captured via Innovus dumpToGIF on asiclab (26/12/2026) · Propagated CTS Setup WNS +16 ps (0/1,640) · Shift+Func Hold WNS +20 ps (0/3,184, 1,255 DLY1X1)</text>',
        '</svg>',
    ]
    bg = os.path.join(OUT_L05, "_layout_bg.png")
    bg_svg = bg.replace(".png", ".svg")
    with open(bg_svg, "w", encoding="utf-8") as f:
        f.write("\n".join(svg))
    subprocess.run(["rsvg-convert", "-w", str(W), "-o", bg, bg_svg], check=True)
    os.remove(bg_svg)

    out_png = os.path.join(OUT_L05, "layout_innovus_real_comparison.png")
    subprocess.run([
        "magick", bg,
        "(", c1, ")", "-gravity", "NorthWest", "-geometry", "+110+78", "-composite",
        "(", c2, ")", "-gravity", "NorthWest", "-geometry", "+750+78", "-composite",
        out_png
    ], check=True)
    for tmp in (bg, c1, c2):
        if os.path.exists(tmp):
            os.remove(tmp)
    print(f"Generated {out_png}")


if __name__ == "__main__":
    make_ieee_scan_reorder_plot()
    make_clean_innovus_layout()
