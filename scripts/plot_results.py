#!/usr/bin/env python3
"""Plot RX baud-rate tolerance directly from results/tb_baud_sweep.log (stdlib only)."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOG = ROOT / "results" / "tb_baud_sweep.log"
OUT = ROOT / "docs" / "baud_sweep.svg"

SANS = "Inter, 'Segoe UI', Helvetica, Arial, sans-serif"
MONO = "'JetBrains Mono', Consolas, Menlo, monospace"
INK, SUB, MUTED, RULE, SURFACE = "#0F172A", "#475569", "#94A3B8", "#E2E8F0", "#F8FAFC"
BLUE, BLUE_BG, AMBER = "#1D4ED8", "#EFF6FF", "#B45309"


def main():
    pts = {}
    for line in LOG.read_text(encoding="utf-8").splitlines():
        m = re.match(r"DATA\s+(-?\d+(?:\.\d+)?)\s+(\d+)\s+(\d+)", line)
        if m:
            err, sent, ok = float(m.group(1)), int(m.group(2)), int(m.group(3))
            pts[err] = 100.0 * ok / sent
    data = sorted(pts.items())
    assert data, "No DATA lines found"

    W, H = 760, 320
    x0, x1, y0, y1 = 66, 728, 72, 260
    X = lambda e: x0 + (e + 8.0) / 16.0 * (x1 - x0)
    Y = lambda p: y1 - (p / 100.0) * (y1 - y0)

    out = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">',
        f'<rect width="{W}" height="{H}" fill="#FFFFFF"/>',
        f'<text x="28" y="28" font-family="{SANS}" font-size="15" font-weight="bold" fill="{INK}">UART RX Baud-Rate Tolerance (CLKS_PER_BIT = 434)</text>',
        f'<text x="28" y="46" font-family="{SANS}" font-size="10.5" fill="{SUB}">Source: results/tb_baud_sweep.log  ·  64 frames / point  ·  back-to-back, bit 7 = 0 included</text>',
        f'<line x1="28" y1="56" x2="{W-28}" y2="56" stroke="{RULE}" stroke-width="1"/>',
        # Promised +-4% band
        f'<rect x="{X(-4.0):.1f}" y="{y0}" width="{X(4.0)-X(-4.0):.1f}" height="{y1-y0}" fill="{BLUE_BG}"/>',
        f'<text x="{X(0):.1f}" y="{y0+16}" font-family="{SANS}" font-size="9.5" font-weight="600" fill="{BLUE}" text-anchor="middle">promised ±4.0%</text>',
    ]
    # Horizontal grid
    for p in (0, 25, 50, 75, 100):
        yp = Y(p)
        out.append(f'<line x1="{x0}" y1="{yp:.1f}" x2="{x1}" y2="{yp:.1f}" stroke="{RULE}" stroke-width="1"/>')
        out.append(f'<text x="{x0-8}" y="{yp+3.5:.1f}" font-family="{MONO}" font-size="9.5" fill="{SUB}" text-anchor="end">{p}%</text>')
    # Theoretical +-5.26% lines
    for tv, lbl, anc, dx in [(-5.26, "−5.26% theory", "end", -5), (5.26, "+5.26% theory", "start", 5)]:
        xt = X(tv)
        out.append(f'<line x1="{xt:.1f}" y1="{y0}" x2="{xt:.1f}" y2="{y1}" stroke="{AMBER}" stroke-width="1.2" stroke-dasharray="4,3"/>')
        out.append(f'<text x="{xt+dx:.1f}" y="{y0+32}" font-family="{SANS}" font-size="9" font-weight="600" fill="{AMBER}" text-anchor="{anc}">{lbl}</text>')
    # Measured window annotation
    out.append(f'<text x="{X(0):.1f}" y="{y0+32}" font-family="{MONO}" font-size="9" fill="{BLUE}" text-anchor="middle">measured 64/64: −5.25% .. +5.20%</text>')
    # Axes
    out.append(f'<line x1="{x0}" y1="{y1}" x2="{x1}" y2="{y1}" stroke="{SUB}" stroke-width="1.2"/>')
    out.append(f'<line x1="{x0}" y1="{y0}" x2="{x0}" y2="{y1}" stroke="{SUB}" stroke-width="1.2"/>')
    for e in range(-8, 9, 2):
        xe = X(e)
        out.append(f'<line x1="{xe:.1f}" y1="{y1}" x2="{xe:.1f}" y2="{y1+4}" stroke="{SUB}" stroke-width="1"/>')
        s = f"+{e}%" if e > 0 else f"{e}%"
        out.append(f'<text x="{xe:.1f}" y="{y1+17}" font-family="{MONO}" font-size="9.5" fill="{SUB}" text-anchor="middle">{s}</text>')
    out.append(f'<text x="{(x0+x1)/2:.1f}" y="{y1+36}" font-family="{SANS}" font-size="10.5" fill="{SUB}" text-anchor="middle">Sender baud-rate error</text>')
    out.append(f'<text x="18" y="{(y0+y1)/2:.1f}" font-family="{SANS}" font-size="10.5" fill="{SUB}" text-anchor="middle" transform="rotate(-90 18 {(y0+y1)/2:.1f})">Frames OK (%)</text>')
    # Data polyline & dots
    poly = " ".join(f"{X(e):.1f},{Y(p):.1f}" for e, p in data)
    out.append(f'<polyline points="{poly}" fill="none" stroke="{BLUE}" stroke-width="2.2" stroke-linejoin="round"/>')
    for e, p in data:
        if abs(e * 2 - round(e * 2)) < 1e-6:
            out.append(f'<circle cx="{X(e):.1f}" cy="{Y(p):.1f}" r="2.6" fill="{BLUE}"/>')
    out.append('</svg>\n')
    OUT.write_text("\n".join(out), encoding="utf-8")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
