# SPDX-License-Identifier: GPL-3.0-or-later
"""Reproducible visual & audio asset builder for ForzaVICE.

Generates:
  1. 14 crisp 64x64 pure-white anti-aliased RGBA PNG skill icons (8x supersampled)
     in mod/forzavice/assets/icons/ so hud.luau can tint them per skill tier.
  2. 13 short (< 0.65 s) 44.1 kHz 16-bit mono PCM .wav SFX fallback files
     in mod/forzavice/assets/sfx/ ONLY when --synth-fallback is passed
     (by default, Lumina-rendered WAVs from outils/build_lumina_sfx.mjs are preserved!).
  3. Horizontal italic motorsport wordmark marque/wordmark.png (transparent RGBA).
  4. Dark-mode ForzaVICE phone header logo mod/forzavice/assets/icons/forzavice_logo.png (320x68 RGBA).
  5. 2-tone Forza Horizon Skill Song emblem mod/forzavice/assets/icons/skillsong_fh.png (96x96 RGBA, 8x supersampled).
  6. Flat minimal native phone tile icon mod/forzavice/assets/icons/app_icon.png (128x128 RGBA)
     + marque/app_icon_256.png + marque/icon.ico.
  7. Native 3D handset render-target assets (690x1206 GTA VI phone):
       - mod/forzavice/assets/icons/phone_px.png (8x8 opaque white RGBA tile)
       - mod/forzavice/assets/icons/phone_grad.png (64x256 linear-light-tuned dark gradient)
       - mod/forzavice/assets/icons/phone_glyphs.png (1024x1024 RGBA multi-lang glyph atlas)
       - mod/forzavice/scripts/lib/phone_glyphs.luau (Unicode-codepoint keyed metrics + UVs)
  8. Contact sheet marque/icons_sheet.png to inspect all 14 skill icons visually.
"""

from __future__ import annotations

import argparse
import math
import struct
import wave
from collections import deque
from pathlib import Path
from typing import Callable

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
FONTS_DIR = REPO_ROOT / "mod" / "forzavice" / "assets" / "fonts"
ICONS_DIR = REPO_ROOT / "mod" / "forzavice" / "assets" / "icons"
SFX_DIR = REPO_ROOT / "mod" / "forzavice" / "assets" / "sfx"
MARQUE_DIR = REPO_ROOT / "marque"

SR = 44100
SS = 512  # 8x supersampling for razor-sharp 64x64 vector-like icons
ICON_OUT = 64
WHITE = (255, 255, 255, 255)
TRANSP = (0, 0, 0, 0)


# ---------------------------------------------------------------------------
# Vector drawing helpers (operating on 512x512 RGBA canvases)
# ---------------------------------------------------------------------------

def _new_icon() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    im = Image.new("RGBA", (SS, SS), TRANSP)
    return im, ImageDraw.Draw(im)


def _pts(coords: list[tuple[float, float]]) -> list[tuple[float, float]]:
    return [(x * SS, y * SS) for x, y in coords]


def _bezier(p0, p1, p2, p3, n: int = 36) -> list[tuple[float, float]]:
    out = []
    for i in range(n + 1):
        t = i / n
        mt = 1.0 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        out.append((x, y))
    return out


def _draw_thick_polyline(
    d: ImageDraw.ImageDraw,
    pts: list[tuple[float, float]],
    width_frac: float,
    color=WHITE,
    cap: bool = True,
) -> None:
    w = max(2, round(width_frac * SS))
    px = _pts(pts)
    d.line(px, fill=color, width=w, joint="curve")
    if cap:
        r = w / 2.0
        for x, y in (px[0], px[-1]):
            d.ellipse((x - r, y - r, x + r, y + r), fill=color)


def _draw_tapered_arc(
    d: ImageDraw.ImageDraw,
    pts: list[tuple[float, float]],
    w_start: float,
    w_end: float,
    color=WHITE,
) -> None:
    n = len(pts)
    if n < 2:
        return
    for i in range(n - 1):
        t = i / (n - 1)
        r = 0.5 * (w_start * (1.0 - t) + w_end * t) * SS
        x, y = pts[i][0] * SS, pts[i][1] * SS
        d.ellipse((x - r, y - r, x + r, y + r), fill=color)
        nx, ny = pts[i + 1][0] * SS, pts[i + 1][1] * SS
        d.line([(x, y), (nx, ny)], fill=color, width=max(1, round(r * 2.0)))


def _arrow_head(
    d: ImageDraw.ImageDraw,
    tip: tuple[float, float],
    angle_deg: float,
    length: float,
    spread_deg: float = 31.0,
    color=WHITE,
) -> None:
    a = math.radians(angle_deg)
    s = math.radians(spread_deg)
    p1 = (tip[0] - length * math.cos(a - s), tip[1] - length * math.sin(a - s))
    p2 = (tip[0] - length * math.cos(a + s), tip[1] - length * math.sin(a + s))
    d.polygon(_pts([tip, p1, p2]), fill=color)


def _subtract_mask(base: Image.Image, cutout: Image.Image) -> Image.Image:
    ba = np.array(base.getchannel("A"), dtype=np.int16)
    ca = np.array(cutout.getchannel("A"), dtype=np.int16)
    na = np.clip(ba - ca, 0, 255).astype(np.uint8)
    out = Image.new("RGBA", base.size, (255, 255, 255, 0))
    out.putalpha(Image.fromarray(na, mode="L"))
    return out


# ---------------------------------------------------------------------------
# 14 crisp white racing skill icons (unit coords 0..1)
# ---------------------------------------------------------------------------

def icon_drift() -> Image.Image:
    im, d = _new_icon()
    # Twin bold sweeping drift skid ribbons
    s1 = _bezier((0.08, 0.72), (0.28, 0.86), (0.50, 0.76), (0.62, 0.50))
    s2 = _bezier((0.12, 0.48), (0.30, 0.62), (0.46, 0.54), (0.55, 0.34))
    _draw_tapered_arc(d, s1, 0.025, 0.095)
    _draw_tapered_arc(d, s2, 0.020, 0.072)

    # Stylized tilted rear wheel / drifting car tail block
    car = Image.new("RGBA", (SS, SS), TRANSP)
    cd = ImageDraw.Draw(car)
    cd.rounded_rectangle([0.46 * SS, 0.16 * SS, 0.90 * SS, 0.42 * SS], radius=0.07 * SS, fill=WHITE)
    # Cabin windshield cutout + wheel notches
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    xd = ImageDraw.Draw(cut)
    xd.polygon(_pts([(0.58, 0.21), (0.78, 0.21), (0.83, 0.31), (0.54, 0.31)]), fill=WHITE)
    xd.line(_pts([(0.49, 0.35), (0.87, 0.35)]), fill=WHITE, width=round(0.025 * SS))
    car = _subtract_mask(car, cut)
    # Add angled racing stance
    car = car.rotate(26, resample=Image.Resampling.BICUBIC, center=(0.68 * SS, 0.32 * SS))
    im.alpha_composite(car)

    # Smoke puffs
    for cx, cy, r in ((0.44, 0.78, 0.075), (0.32, 0.82, 0.055), (0.56, 0.68, 0.055)):
        d.ellipse(((cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS), fill=WHITE)
    return im


def icon_edrift() -> Image.Image:
    im, d = _new_icon()
    # Curved twin skid ribbons
    s1 = _bezier((0.08, 0.80), (0.30, 0.90), (0.56, 0.80), (0.86, 0.56))
    s2 = _bezier((0.12, 0.58), (0.34, 0.68), (0.56, 0.60), (0.82, 0.40))
    _draw_tapered_arc(d, s1, 0.028, 0.095)
    _draw_tapered_arc(d, s2, 0.022, 0.078)

    # Punchy central handbrake lightning bolt (cut border first for separation)
    bolt = [
        (0.57, 0.07), (0.31, 0.48), (0.49, 0.48),
        (0.41, 0.86), (0.75, 0.38), (0.55, 0.38),
    ]
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    ImageDraw.Draw(cut).polygon(_pts(bolt), fill=WHITE)
    # Inflate cutout slightly so bolt stays crisp over ribbons
    cut_big = cut.filter(ImageFilter.MaxFilter(21))
    im = _subtract_mask(im, cut_big)
    ImageDraw.Draw(im).polygon(_pts(bolt), fill=WHITE)
    return im


def icon_nearmiss() -> Image.Image:
    im, d = _new_icon()
    # Left sleek top-down car going UP
    d.rounded_rectangle([0.11 * SS, 0.22 * SS, 0.37 * SS, 0.84 * SS], radius=0.08 * SS, fill=WHITE)
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    xd = ImageDraw.Draw(cut)
    # Left windshield
    xd.rounded_rectangle([0.16 * SS, 0.34 * SS, 0.32 * SS, 0.50 * SS], radius=0.03 * SS, fill=WHITE)
    xd.rounded_rectangle([0.17 * SS, 0.63 * SS, 0.31 * SS, 0.72 * SS], radius=0.02 * SS, fill=WHITE)
    # Right sleek top-down car going DOWN (staggered)
    d.rounded_rectangle([0.63 * SS, 0.16 * SS, 0.89 * SS, 0.78 * SS], radius=0.08 * SS, fill=WHITE)
    xd.rounded_rectangle([0.68 * SS, 0.50 * SS, 0.84 * SS, 0.66 * SS], radius=0.03 * SS, fill=WHITE)
    xd.rounded_rectangle([0.69 * SS, 0.28 * SS, 0.83 * SS, 0.37 * SS], radius=0.02 * SS, fill=WHITE)
    im = _subtract_mask(im, cut)
    d = ImageDraw.Draw(im)

    # Central razor-thin speed spark lines between the two vehicles
    _draw_thick_polyline(d, [(0.50, 0.12), (0.50, 0.42)], 0.042)
    _draw_thick_polyline(d, [(0.50, 0.58), (0.50, 0.88)], 0.042)
    # Mini diagonal near-miss spark diamond
    d.polygon(_pts([(0.50, 0.41), (0.57, 0.50), (0.50, 0.59), (0.43, 0.50)]), fill=WHITE)
    return im


def icon_wreckage() -> Image.Image:
    im, d = _new_icon()
    cx, cy = 0.50, 0.52
    spikes = 10
    pts = []
    radii_out = [0.43, 0.35, 0.44, 0.34, 0.40, 0.36, 0.42, 0.32, 0.41, 0.37]
    radii_in = [0.19, 0.16, 0.20, 0.17, 0.18, 0.15, 0.19, 0.16, 0.18, 0.17]
    for i in range(spikes):
        a0 = math.radians(i * (360 / spikes) - 90)
        a1 = math.radians((i + 0.5) * (360 / spikes) - 90)
        pts.append((cx + radii_out[i] * math.cos(a0), cy + radii_out[i] * math.sin(a0)))
        pts.append((cx + radii_in[i] * math.cos(a1), cy + radii_in[i] * math.sin(a1)))
    d.polygon(_pts(pts), fill=WHITE)
    # Crisp inner cutout star for punchy vector contrast
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    xd = ImageDraw.Draw(cut)
    in_pts = []
    for i in range(6):
        a0 = math.radians(i * 60 - 75)
        a1 = math.radians((i + 0.5) * 60 - 75)
        in_pts.append((cx + 0.13 * math.cos(a0), cy + 0.13 * math.sin(a0)))
        in_pts.append((cx + 0.05 * math.cos(a1), cy + 0.05 * math.sin(a1)))
    xd.polygon(_pts(in_pts), fill=WHITE)
    im = _subtract_mask(im, cut)
    d = ImageDraw.Draw(im)
    # Flying debris shards
    d.polygon(_pts([(0.13, 0.18), (0.23, 0.14), (0.19, 0.26)]), fill=WHITE)
    d.polygon(_pts([(0.82, 0.17), (0.91, 0.24), (0.81, 0.29)]), fill=WHITE)
    d.polygon(_pts([(0.12, 0.80), (0.21, 0.76), (0.19, 0.87)]), fill=WHITE)
    return im


def icon_air() -> Image.Image:
    im, d = _new_icon()
    # Ground ramp wedge on left-bottom
    d.polygon(_pts([(0.06, 0.85), (0.43, 0.85), (0.43, 0.63)]), fill=WHITE)
    # Parabolic jump arc cleanly underneath the soaring car
    arc = _bezier((0.28, 0.60), (0.46, 0.34), (0.68, 0.32), (0.85, 0.56))
    _draw_tapered_arc(d, arc, 0.036, 0.066)
    _arrow_head(d, (0.91, 0.65), 62, 0.16, 32)
    # Stylized soaring car capsule riding clearly above the arc
    car = Image.new("RGBA", (SS, SS), TRANSP)
    cd = ImageDraw.Draw(car)
    cd.rounded_rectangle([0.33 * SS, 0.15 * SS, 0.78 * SS, 0.34 * SS], radius=0.065 * SS, fill=WHITE)
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    ImageDraw.Draw(cut).polygon(_pts([(0.43, 0.185), (0.67, 0.185), (0.71, 0.26), (0.40, 0.26)]), fill=WHITE)
    car = _subtract_mask(car, cut)
    car = car.rotate(20, resample=Image.Resampling.BICUBIC, center=(0.55 * SS, 0.245 * SS))
    halo = car.filter(ImageFilter.MaxFilter(15))
    im = _subtract_mask(im, halo)
    im.alpha_composite(car)
    # Flat ground landing bar
    _draw_thick_polyline(ImageDraw.Draw(im), [(0.55, 0.85), (0.92, 0.85)], 0.068)
    return im


def icon_speed() -> Image.Image:
    im, d = _new_icon()
    cx, cy, r = 0.50, 0.56, 0.39
    # Outer tachometer horseshoe arc (135° to 405°)
    arc_pts = []
    for i in range(48):
        ang = math.radians(140 + i * (260 / 47))
        arc_pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    _draw_thick_polyline(d, arc_pts, 0.085)

    # Tick marks inside arc
    for deg in (160, 200, 240, 280, 320, 360):
        ang = math.radians(deg)
        p0 = (cx + 0.24 * math.cos(ang), cy + 0.24 * math.sin(ang))
        p1 = (cx + 0.31 * math.cos(ang), cy + 0.31 * math.sin(ang))
        _draw_thick_polyline(d, [p0, p1], 0.036)

    # Needle pegged hard right (335°)
    ang_n = math.radians(338)
    tip = (cx + 0.31 * math.cos(ang_n), cy + 0.31 * math.sin(ang_n))
    perp = ang_n + math.pi / 2
    base1 = (cx + 0.055 * math.cos(perp), cy + 0.055 * math.sin(perp))
    base2 = (cx - 0.055 * math.cos(perp), cy - 0.055 * math.sin(perp))
    d.polygon(_pts([tip, base1, base2]), fill=WHITE)
    d.ellipse(((cx - 0.085) * SS, (cy - 0.085) * SS, (cx + 0.085) * SS, (cy + 0.085) * SS), fill=WHITE)
    # Speed lines underneath
    _draw_thick_polyline(d, [(0.24, 0.85), (0.76, 0.85)], 0.062)
    return im


def icon_drafting() -> Image.Image:
    im, d = _new_icon()
    # Lead aerodynamic bullet shape (top)
    d.polygon(_pts([(0.50, 0.10), (0.68, 0.34), (0.62, 0.42), (0.38, 0.42), (0.32, 0.34)]), fill=WHITE)
    # Flowing symmetric slipstream ribbons fanning back into the draft cone
    left_r = _bezier((0.28, 0.34), (0.20, 0.54), (0.14, 0.72), (0.12, 0.88))
    right_r = _bezier((0.72, 0.34), (0.80, 0.54), (0.86, 0.72), (0.88, 0.88))
    _draw_tapered_arc(d, left_r, 0.058, 0.022)
    _draw_tapered_arc(d, right_r, 0.058, 0.022)
    # Twin crisp pull-forward chevrons inside the slipstream pocket
    _draw_thick_polyline(d, [(0.34, 0.65), (0.50, 0.50), (0.66, 0.65)], 0.072)
    _draw_thick_polyline(d, [(0.30, 0.86), (0.50, 0.67), (0.70, 0.86)], 0.072)
    return im


def icon_clean() -> Image.Image:
    im, d = _new_icon()
    # Lower converging spotless highway lanes (kept cleanly below checkmark)
    d.polygon(_pts([(0.10, 0.90), (0.28, 0.50), (0.38, 0.50), (0.26, 0.90)]), fill=WHITE)
    d.polygon(_pts([(0.90, 0.90), (0.72, 0.50), (0.62, 0.50), (0.74, 0.90)]), fill=WHITE)
    # Dashed center line on bottom highway
    _draw_thick_polyline(d, [(0.50, 0.58), (0.50, 0.70)], 0.056)
    _draw_thick_polyline(d, [(0.50, 0.79), (0.50, 0.89)], 0.056)
    # Crisp floating checkmark badge well above the road horizon
    _draw_thick_polyline(d, [(0.31, 0.29), (0.45, 0.43), (0.71, 0.14)], 0.095)
    # Small four-point gleam star top-left
    d.polygon(_pts([(0.20, 0.12), (0.228, 0.195), (0.30, 0.22), (0.228, 0.245), (0.20, 0.32), (0.172, 0.245), (0.10, 0.22), (0.172, 0.195)]), fill=WHITE)
    return im


def icon_overtake() -> Image.Image:
    im, d = _new_icon()
    # Traffic vehicle silhouette in right lane
    d.rounded_rectangle([0.56 * SS, 0.42 * SS, 0.86 * SS, 0.86 * SS], radius=0.07 * SS, fill=WHITE)
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    xd = ImageDraw.Draw(cut)
    xd.rounded_rectangle([0.61 * SS, 0.52 * SS, 0.81 * SS, 0.65 * SS], radius=0.025 * SS, fill=WHITE)
    im = _subtract_mask(im, cut)
    d = ImageDraw.Draw(im)

    # Swooping bold overtake arrow swinging cleanly left-and-ahead
    path = _bezier((0.52, 0.88), (0.16, 0.82), (0.18, 0.36), (0.54, 0.22))
    _draw_tapered_arc(d, path, 0.060, 0.092)
    _arrow_head(d, (0.69, 0.16), -22, 0.22, 31)
    # Subtle lane dash
    _draw_thick_polyline(d, [(0.48, 0.44), (0.48, 0.56)], 0.042)
    return im


def icon_barrel() -> Image.Image:
    im, d = _new_icon()
    cx, cy, r = 0.50, 0.50, 0.35
    # Dynamic 300-degree circular loop arrow
    pts = []
    for i in range(44):
        ang = math.radians(15 + i * (300 / 43))
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    _draw_thick_polyline(d, pts, 0.088)
    _arrow_head(d, (cx + r * math.cos(math.radians(330)), cy + r * math.sin(math.radians(330))), 56, 0.21, 32)
    # Inner tilted car capsule rolling mid-air
    bar = Image.new("RGBA", (SS, SS), TRANSP)
    bd = ImageDraw.Draw(bar)
    bd.rounded_rectangle([0.31 * SS, 0.40 * SS, 0.69 * SS, 0.60 * SS], radius=0.06 * SS, fill=WHITE)
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    ImageDraw.Draw(cut).rounded_rectangle([0.38 * SS, 0.44 * SS, 0.62 * SS, 0.51 * SS], radius=0.02 * SS, fill=WHITE)
    bar = _subtract_mask(bar, cut)
    bar = bar.rotate(-30, resample=Image.Resampling.BICUBIC, center=(0.50 * SS, 0.50 * SS))
    im.alpha_composite(bar)
    return im


def icon_combo() -> Image.Image:
    im, d = _new_icon()
    # Two bold clearly interlocking tilted chain links
    def make_link(cx, cy, rot_deg):
        lk = Image.new("RGBA", (SS, SS), TRANSP)
        ld = ImageDraw.Draw(lk)
        ld.rounded_rectangle([0.13 * SS, 0.33 * SS, 0.63 * SS, 0.67 * SS], radius=0.17 * SS, outline=WHITE, width=round(0.092 * SS))
        lk = lk.rotate(rot_deg, resample=Image.Resampling.BICUBIC, center=(0.38 * SS, 0.50 * SS))
        dx = round((cx - 0.38) * SS)
        dy = round((cy - 0.50) * SS)
        out = Image.new("RGBA", (SS, SS), TRANSP)
        out.alpha_composite(lk, (dx, dy))
        return out

    l1 = make_link(0.39, 0.59, -45)
    l2 = make_link(0.61, 0.41, -45)
    # Cut an over-under gap only where l2 overlaps l1 cleanly
    cut = l2.filter(ImageFilter.MaxFilter(21))
    im = _subtract_mask(l1, cut)
    im.alpha_composite(l2)
    # Two crisp sparkle diamonds at opposite corners
    d = ImageDraw.Draw(im)
    d.polygon(_pts([(0.18, 0.16), (0.225, 0.245), (0.18, 0.33), (0.135, 0.245)]), fill=WHITE)
    d.polygon(_pts([(0.82, 0.67), (0.865, 0.755), (0.82, 0.84), (0.775, 0.755)]), fill=WHITE)
    return im


def icon_shield() -> Image.Image:
    im, d = _new_icon()
    outer = [
        (0.50, 0.08), (0.86, 0.21), (0.83, 0.56),
        (0.69, 0.78), (0.50, 0.92), (0.31, 0.78),
        (0.17, 0.56), (0.14, 0.21),
    ]
    d.polygon(_pts(outer), fill=WHITE)
    # Clean inner cutout border + central lightning-fast check / crest
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    xd = ImageDraw.Draw(cut)
    inner = [
        (0.50, 0.19), (0.75, 0.28), (0.73, 0.54),
        (0.62, 0.70), (0.50, 0.80), (0.38, 0.70),
        (0.27, 0.54), (0.25, 0.28),
    ]
    xd.polygon(_pts(inner), fill=WHITE)
    # Restore a crisp central shield emblem inside the cutout
    im = _subtract_mask(im, cut)
    d = ImageDraw.Draw(im)
    d.polygon(_pts([(0.50, 0.27), (0.64, 0.38), (0.56, 0.50), (0.66, 0.50), (0.46, 0.73), (0.50, 0.54), (0.38, 0.54)]), fill=WHITE)
    return im


def icon_radio() -> Image.Image:
    im, d = _new_icon()
    # Sleek symmetric radio wave equalizer + broadcast dot (Skill Song!)
    cx, cy = 0.50, 0.54
    r_dot = 0.082
    d.ellipse(((cx - r_dot) * SS, (cy - r_dot) * SS, (cx + r_dot) * SS, (cy + r_dot) * SS), fill=WHITE)
    # Inner & outer radio broadcast arcs on both sides
    for radius, width in ((0.20, 0.068), (0.34, 0.068)):
        for start, end in ((-48, 48), (132, 228)):
            pts = [
                (cx + radius * math.cos(math.radians(a)), cy + radius * math.sin(math.radians(a)))
                for a in np.linspace(start, end, 26)
            ]
            _draw_thick_polyline(d, pts, width)
    # Broadcast base stand
    _draw_thick_polyline(d, [(0.50, 0.62), (0.50, 0.88)], 0.072)
    _draw_thick_polyline(d, [(0.34, 0.88), (0.66, 0.88)], 0.072)
    # Tiny musical gleam dot top
    d.polygon(_pts([(0.50, 0.09), (0.54, 0.17), (0.62, 0.21), (0.54, 0.25), (0.50, 0.33), (0.46, 0.25), (0.38, 0.21), (0.46, 0.17)]), fill=WHITE)
    return im


def icon_trophy() -> Image.Image:
    im, d = _new_icon()
    # Cup body
    cup = [
        (0.24, 0.14), (0.76, 0.14), (0.72, 0.44),
        (0.60, 0.58), (0.40, 0.58), (0.28, 0.44),
    ]
    d.polygon(_pts(cup), fill=WHITE)
    # Handles
    left_h = _bezier((0.26, 0.20), (0.06, 0.20), (0.08, 0.48), (0.29, 0.46))
    right_h = _bezier((0.74, 0.20), (0.94, 0.20), (0.92, 0.48), (0.71, 0.46))
    _draw_thick_polyline(d, left_h, 0.068)
    _draw_thick_polyline(d, right_h, 0.068)
    # Stem & stepped pedestal
    d.rectangle([0.44 * SS, 0.55 * SS, 0.56 * SS, 0.72 * SS], fill=WHITE)
    d.rounded_rectangle([0.33 * SS, 0.70 * SS, 0.67 * SS, 0.80 * SS], radius=0.03 * SS, fill=WHITE)
    d.rounded_rectangle([0.24 * SS, 0.80 * SS, 0.76 * SS, 0.90 * SS], radius=0.03 * SS, fill=WHITE)
    # Cutout star on the cup
    cut = Image.new("RGBA", (SS, SS), TRANSP)
    xd = ImageDraw.Draw(cut)
    star = []
    for i in range(10):
        ang = math.radians(i * 36 - 90)
        rad = 0.125 if i % 2 == 0 else 0.055
        star.append((0.50 + rad * math.cos(ang), 0.34 + rad * math.sin(ang)))
    xd.polygon(_pts(star), fill=WHITE)
    im = _subtract_mask(im, cut)
    return im


ICONS: dict[str, Callable[[], Image.Image]] = {
    "drift": icon_drift,
    "edrift": icon_edrift,
    "nearmiss": icon_nearmiss,
    "wreckage": icon_wreckage,
    "air": icon_air,
    "speed": icon_speed,
    "drafting": icon_drafting,
    "clean": icon_clean,
    "overtake": icon_overtake,
    "barrel": icon_barrel,
    "combo": icon_combo,
    "shield": icon_shield,
    "radio": icon_radio,
    "trophy": icon_trophy,
}


def build_icons() -> list[Path]:
    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    saved: list[Path] = []
    for name, fn in ICONS.items():
        hi = fn()
        # Keep RGB pure white everywhere so alpha-blended tinting never picks up dark fringes.
        alpha = hi.resize((ICON_OUT, ICON_OUT), Image.Resampling.LANCZOS).getchannel("A")
        out = Image.new("RGBA", (ICON_OUT, ICON_OUT), (255, 255, 255, 0))
        out.putalpha(alpha)
        path = ICONS_DIR / f"{name}.png"
        out.save(path, optimize=True)
        saved.append(path)
    return saved


def build_icons_contact_sheet() -> Path:
    MARQUE_DIR.mkdir(parents=True, exist_ok=True)
    cols = 7
    rows = 2
    cell = 136
    pad = 24
    w = cols * cell + pad * 2
    h = rows * (cell + 26) + pad * 2 + 54
    sheet = Image.new("RGBA", (w, h), (14, 12, 22, 255))
    draw = ImageDraw.Draw(sheet)

    font_title = ImageFont.truetype(str(FONTS_DIR / "Archivo-Bold.ttf"), 24)
    font_lbl = ImageFont.truetype(str(FONTS_DIR / "Archivo-SemiBold.ttf"), 14)
    draw.text((pad, 18), "FORZAVICE — 14 SKILL ICONS (64x64 RGBA, TINTABLE WHITE)", font=font_title, fill=(255, 210, 63, 255))

    tier_colors = [
        (56, 232, 255),   # Ice Cyan
        (77, 139, 255),   # Electric Blue
        (255, 59, 154),   # Vice Magenta
        (255, 210, 63),   # Radiant Gold
    ]

    for idx, name in enumerate(ICONS.keys()):
        r, c = divmod(idx, cols)
        x0 = pad + c * cell
        y0 = pad + 48 + r * (cell + 26)
        draw.rounded_rectangle([x0 + 6, y0 + 6, x0 + cell - 6, y0 + cell - 6], radius=16, fill=(28, 24, 42, 255), outline=(66, 56, 92, 255), width=2)
        icon = Image.open(ICONS_DIR / f"{name}.png").convert("RGBA")
        # Tint preview on bottom row or alternating colors so we test tintability directly
        tint = (255, 255, 255) if r == 0 else tier_colors[idx % len(tier_colors)]
        a = icon.getchannel("A")
        tinted = Image.new("RGBA", icon.size, (*tint, 255))
        tinted.putalpha(a)
        scaled = tinted.resize((88, 88), Image.Resampling.NEAREST)
        sheet.alpha_composite(scaled, (x0 + (cell - 88) // 2, y0 + (cell - 88) // 2))
        tw = draw.textlength(name, font=font_lbl)
        draw.text((x0 + (cell - tw) / 2, y0 + cell - 2), name, font=font_lbl, fill=(225, 225, 238, 255))

    out = MARQUE_DIR / "icons_sheet.png"
    sheet.convert("RGB").save(out, optimize=True)
    return out


# ---------------------------------------------------------------------------
# Wordmark generator (ForzaVICE transparent RGBA horizontal racing typography)
# ---------------------------------------------------------------------------

def _shear_image(im: Image.Image, shear: float = 0.16) -> Image.Image:
    w, h = im.size
    xshift = abs(shear) * h
    new_w = int(math.ceil(w + xshift))
    # Affine transform mapping output -> input: x_in = x_out + shear * (y_out - h/2)
    return im.transform(
        (new_w, h),
        Image.Transform.AFFINE,
        (1, shear, -xshift * 0.65, 0, 1, 0),
        resample=Image.Resampling.BICUBIC,
    )


FORZA_YELLOW = (246, 219, 18, 255)   # #F6DB12
FORZA_WHITE = (255, 255, 255, 255)   # #FFFFFF
FORZA_CHARCOAL = (18, 19, 22, 255)   # #121316
ICON_BG = (22, 24, 30, 255)          # #16181E
ICON_BORDER = (44, 48, 58, 255)      # subtle squircle hairline


def build_wordmark() -> Path:
    """Clean italic motorsport wordmark: FORZA (#FFFFFF) + VICE (#F6DB12), subtle dark shadow."""
    MARQUE_DIR.mkdir(parents=True, exist_ok=True)
    font_bold = ImageFont.truetype(str(FONTS_DIR / "Archivo-Bold.ttf"), 216)

    tmp = Image.new("RGBA", (2200, 360), TRANSP)
    x0, y0 = 80, 56

    def draw_tracked(draw, text, x, y, font, fill, tracking=-3):
        cx = float(x)
        for ch in text:
            draw.text((cx, y), ch, font=font, fill=fill)
            cx += font.getlength(ch) + tracking
        return cx

    m_left = Image.new("L", tmp.size, 0)
    x_mid = draw_tracked(ImageDraw.Draw(m_left), "FORZA", x0, y0, font_bold, 255, tracking=-2)
    m_right = Image.new("L", tmp.size, 0)
    draw_tracked(ImageDraw.Draw(m_right), "VICE", x_mid + 6, y0, font_bold, 255, tracking=-1)

    m_left = _shear_image(m_left, 0.19)
    m_right = _shear_image(m_right, 0.19)

    cw, ch = m_left.size
    forza_im = Image.new("RGBA", (cw, ch), FORZA_WHITE)
    forza_im.putalpha(m_left)
    vice_im = Image.new("RGBA", (cw, ch), FORZA_YELLOW)
    vice_im.putalpha(m_right)

    combined = Image.alpha_composite(forza_im, vice_im)

    # Discreet razor-thin motorsport drop shadow (no glow, no neon, no extra colors)
    alpha_full = combined.getchannel("A")
    sh_alpha = alpha_full.filter(ImageFilter.GaussianBlur(radius=4.0)).point(lambda v: round(v * 0.65))
    shadow = Image.new("RGBA", combined.size, (8, 9, 12, 0))
    shadow.putalpha(sh_alpha)
    shifted = Image.new("RGBA", combined.size, TRANSP)
    shifted.alpha_composite(shadow, (3, 5))
    final = Image.alpha_composite(shifted, combined)

    crop_box = final.getbbox()
    if crop_box:
        pad = 14
        final = final.crop((
            max(0, crop_box[0] - pad),
            max(0, crop_box[1] - pad),
            min(final.width, crop_box[2] + pad),
            min(final.height, crop_box[3] + pad),
        ))
    out = MARQUE_DIR / "wordmark.png"
    final.save(out, optimize=True)
    return out


def build_forzavice_logo() -> Path:
    """Crisp 320x68 transparent RGBA ForzaVICE logo lockup for the dark-mode Horizon phone header."""
    W_OUT, H_OUT = 320, 68
    SS_L = 4
    W, H = W_OUT * SS_L, H_OUT * SS_L
    canvas = Image.new("RGBA", (W, H), TRANSP)

    font_bold = ImageFont.truetype(str(FONTS_DIR / "Archivo-Bold.ttf"), 50 * SS_L)
    tmp = Image.new("L", (W + 240 * SS_L, H + 40 * SS_L), 0)

    def draw_tracked(text, x, y, tracking):
        layer = Image.new("L", tmp.size, 0)
        ld = ImageDraw.Draw(layer)
        cx = float(x)
        for ch in text:
            ld.text((cx, y), ch, font=font_bold, fill=255)
            cx += font_bold.getlength(ch) + tracking
        return layer, cx

    x_start = 18 * SS_L
    y_start = 4 * SS_L
    m_forza, x_mid = draw_tracked("FORZA", x_start, y_start, -1.2 * SS_L)
    m_vice, _ = draw_tracked("VICE", x_mid + 3.0 * SS_L, y_start, -0.6 * SS_L)

    m_forza = _shear_image(m_forza, 0.19)
    m_vice = _shear_image(m_vice, 0.19)

    cw, ch = m_forza.size
    forza_im = Image.new("RGBA", (cw, ch), FORZA_WHITE)
    forza_im.putalpha(m_forza)
    vice_im = Image.new("RGBA", (cw, ch), FORZA_YELLOW)
    vice_im.putalpha(m_vice)
    lockup = Image.alpha_composite(forza_im, vice_im)

    bbox = lockup.getbbox()
    if bbox:
        lockup = lockup.crop(bbox)
        # Fit cleanly inside 320x68 (no static underline bar: app_phone.luau draws the animated #F6DB12 bar underneath)
        max_w = W - 16 * SS_L
        max_h = H - 10 * SS_L
        scale = min(max_w / max(1, lockup.width), max_h / max(1, lockup.height))
        lw = max(1, round(lockup.width * scale))
        lh = max(1, round(lockup.height * scale))
        lockup = lockup.resize((lw, lh), Image.Resampling.LANCZOS)
        lx = (W - lw) // 2
        ly = (H - lh) // 2

        # Soft charcoal contact shadow for clean legibility on dark animated gradients
        sh_a = lockup.getchannel("A").filter(ImageFilter.GaussianBlur(radius=1.8 * SS_L)).point(lambda v: round(v * 0.55))
        shadow = Image.new("RGBA", (lw, lh), (6, 7, 10, 0))
        shadow.putalpha(sh_a)
        canvas.alpha_composite(shadow, (lx + 1 * SS_L, ly + 2 * SS_L))
        canvas.alpha_composite(lockup, (lx, ly))

    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    out = ICONS_DIR / "forzavice_logo.png"
    canvas.resize((W_OUT, H_OUT), Image.Resampling.LANCZOS).save(out, optimize=True)
    return out


def build_skillsong_fh_icon() -> Path:
    """2-tone Forza Horizon Skill Song emblem (96x96 RGBA, 8x supersampled).

    Matches real FH gameplay: tilted #F6DB12 speaker/vinyl disc with crisp
    #121316 charcoal strokes + 3 sharp sound-burst bolts shooting upper-right.
    """
    S = 768  # 8x supersampling for 96x96 output
    canvas = Image.new("RGBA", (S, S), TRANSP)
    d = ImageDraw.Draw(canvas)

    # Disc center shifted slightly down-left so the 3 upper-right bolts stay balanced
    cx, cy = 0.43 * S, 0.57 * S
    r_outer = 0.255 * S
    outline_w = round(0.028 * S)

    def draw_bolt(pts_norm, width_out=outline_w):
        pts = [(x * S, y * S) for x, y in pts_norm]
        # Crisp charcoal outer stroke via polygon + rounded thick line, then solid yellow fill
        d.line(pts + [pts[0]], fill=FORZA_CHARCOAL, width=width_out * 2, joint="curve")
        d.polygon(pts, fill=FORZA_YELLOW)

    # 3 sharp jagged sound-burst lightning bolts shooting upper-right (matching FH reference!)
    # Bolt 1: top-left / ~11:30
    draw_bolt([
        (0.35, 0.29), (0.37, 0.14), (0.42, 0.20),
        (0.47, 0.08), (0.46, 0.23), (0.41, 0.21), (0.40, 0.30),
    ])
    # Bolt 2: big primary upper-right / ~1:15
    draw_bolt([
        (0.54, 0.34), (0.64, 0.15), (0.66, 0.24),
        (0.79, 0.15), (0.69, 0.33), (0.65, 0.27), (0.58, 0.37),
    ])
    # Bolt 3: lower-right / ~2:45
    draw_bolt([
        (0.66, 0.49), (0.81, 0.41), (0.78, 0.48),
        (0.92, 0.49), (0.74, 0.58), (0.76, 0.51), (0.67, 0.55),
    ])

    # Tilted vinyl/speaker disc — bold charcoal outer silhouette, yellow ring body
    r_bg = r_outer + outline_w * 0.92
    d.ellipse((cx - r_bg, cy - r_bg, cx + r_bg, cy + r_bg), fill=FORZA_CHARCOAL)
    d.ellipse((cx - r_outer, cy - r_outer, cx + r_outer, cy + r_outer), fill=FORZA_YELLOW)

    # Tilted inner speaker/vinyl groove rings (slightly elliptical look via clean arc cuts)
    r_g1 = 0.185 * S
    d.ellipse((cx - r_g1, cy - r_g1, cx + r_g1, cy + r_g1), outline=FORZA_CHARCOAL, width=round(0.030 * S))
    # Break grooves cleanly on two diagonal quadrants like spinning motion
    cut_band = Image.new("RGBA", (S, S), TRANSP)
    cd = ImageDraw.Draw(cut_band)
    cd.arc((cx - r_g1, cy - r_g1, cx + r_g1, cy + r_g1), start=-60, end=25, fill=FORZA_YELLOW, width=round(0.038 * S))
    cd.arc((cx - r_g1, cy - r_g1, cx + r_g1, cy + r_g1), start=120, end=205, fill=FORZA_YELLOW, width=round(0.038 * S))
    canvas.alpha_composite(cut_band)

    # Second crisp inner ring + center spindle dot
    r_mid = 0.118 * S
    d = ImageDraw.Draw(canvas)
    d.ellipse((cx - r_mid, cy - r_mid, cx + r_mid, cy + r_mid), fill=FORZA_CHARCOAL)
    r_in = 0.072 * S
    d.ellipse((cx - r_in, cy - r_in, cx + r_in, cy + r_in), fill=FORZA_YELLOW)
    r_dot = 0.034 * S
    d.ellipse((cx - r_dot, cy - r_dot, cx + r_dot, cy + r_dot), fill=FORZA_CHARCOAL)

    # Subtle glossy tilt slash highlight across upper-left of disc (gives crisp FH sticker look)
    # Slight forward lean for racing momentum
    rotated = canvas.rotate(-10, resample=Image.Resampling.BICUBIC, center=(S / 2.0, S / 2.0))

    # Tight square center crop with small margin so the 44x44 HUD icon fills nicely
    bbox = rotated.getbbox()
    if bbox:
        bx0, by0, bx1, by1 = bbox
        side = int(max(bx1 - bx0, by1 - by0) * 1.08)
        sq = Image.new("RGBA", (side, side), TRANSP)
        sq.paste(rotated, (round(side / 2.0 - (bx0 + bx1) / 2.0), round(side / 2.0 - (by0 + by1) / 2.0)))
    else:
        sq = rotated

    out_96 = ICONS_DIR / "skillsong_fh.png"
    sq.resize((96, 96), Image.Resampling.LANCZOS).save(out_96, optimize=True)
    return out_96


def build_flat_app_icon() -> list[Path]:
    """Clean, flat, minimal native GTA VI smartphone tile icon (#16181E squircle + #F6DB12/#FFFFFF glyph)."""
    S = 1024  # 8x supersampling for silky smooth geometric curves
    canvas = Image.new("RGBA", (S, S), TRANSP)
    d = ImageDraw.Draw(canvas)

    # Smooth squircle background matching modern iOS/GTA VI phone tiles
    pad = 24
    radius = 224
    d.rounded_rectangle([pad, pad, S - pad, S - pad], radius=radius, fill=ICON_BG, outline=ICON_BORDER, width=10)

    # Bold flat minimal speedometer annular arc (White base, Forza Yellow high-speed sector)
    cx, cy = S * 0.50, S * 0.545
    r_mid = S * 0.305
    half_w = S * 0.044
    r_in = r_mid - half_w
    r_out = r_mid + half_w

    def draw_annular_arc(deg0: float, deg1: float, color):
        steps = 96
        outer = [
            (cx + r_out * math.cos(math.radians(deg0 + (deg1 - deg0) * i / steps)),
             cy + r_out * math.sin(math.radians(deg0 + (deg1 - deg0) * i / steps)))
            for i in range(steps + 1)
        ]
        inner = [
            (cx + r_in * math.cos(math.radians(deg1 - (deg1 - deg0) * i / steps)),
             cy + r_in * math.sin(math.radians(deg1 - (deg1 - deg0) * i / steps)))
            for i in range(steps + 1)
        ]
        d.polygon(outer + inner, fill=color)
        for deg in (deg0, deg1):
            a = math.radians(deg)
            px, py = cx + r_mid * math.cos(a), cy + r_mid * math.sin(a)
            d.ellipse((px - half_w, py - half_w, px + half_w, py + half_w), fill=color)

    # Full base arc in Pure White (150° to 286°)
    draw_annular_arc(148.0, 286.0, FORZA_WHITE)
    # Power sector in Forza Motorsport Yellow (304° to 392°)
    draw_annular_arc(304.0, 392.0, FORZA_YELLOW)

    # Minimal skewed horizon speed bar underneath (Forza racing signature)
    by0 = round(S * 0.725)
    by1 = round(S * 0.790)
    d.polygon([
        (round(S * 0.255), by0),
        (round(S * 0.775), by0),
        (round(S * 0.745), by1),
        (round(S * 0.225), by1),
    ], fill=FORZA_YELLOW)

    # Bold crisp flat needle pegged into yellow sector + center hub
    ang = math.radians(338)
    tip = (cx + r_mid * 0.88 * math.cos(ang), cy + r_mid * 0.88 * math.sin(ang))
    perp = ang + math.pi / 2.0
    bw = S * 0.044
    b1 = (cx + bw * math.cos(perp), cy + bw * math.sin(perp))
    b2 = (cx - bw * math.cos(perp), cy - bw * math.sin(perp))
    d.line([(cx, cy), tip], fill=ICON_BG, width=round(S * 0.095))
    d.polygon([tip, b1, b2], fill=FORZA_WHITE)
    hub_r = S * 0.068
    d.ellipse((cx - hub_r, cy - hub_r, cx + hub_r, cy + hub_r), fill=FORZA_WHITE)
    in_r = S * 0.030
    d.ellipse((cx - in_r, cy - in_r, cx + in_r, cy + in_r), fill=ICON_BG)

    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    MARQUE_DIR.mkdir(parents=True, exist_ok=True)
    p128 = ICONS_DIR / "app_icon.png"
    p256 = MARQUE_DIR / "app_icon_256.png"
    pico = MARQUE_DIR / "icon.ico"

    canvas.resize((128, 128), Image.Resampling.LANCZOS).save(p128, optimize=True)
    im256 = canvas.resize((256, 256), Image.Resampling.LANCZOS)
    im256.save(p256, optimize=True)
    im256.save(
        pico,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    return [p128, p256, pico]


# ---------------------------------------------------------------------------
# Native 3D Handset Render-Target Assets (690x1206, RT_FORMAT=28)
# ---------------------------------------------------------------------------

SCRIPTS_LIB_DIR = REPO_ROOT / "mod" / "forzavice" / "scripts" / "lib"


def _collect_phone_charset() -> list[int]:
    """Collect ASCII 32..126 plus every unique Unicode codepoint used in words/config/app_phone."""
    chars: set[str] = {chr(c) for c in range(32, 127)}
    for src_name in ("words.luau", "config.luau", "app_phone.luau"):
        p = SCRIPTS_LIB_DIR / src_name
        if not p.exists():
            continue
        txt = p.read_text(encoding="utf-8", errors="ignore")
        for ch in txt:
            cp = ord(ch)
            if cp >= 0xA0 and cp != 0xFEFF:
                chars.add(ch)
                for variant in (ch.upper(), ch.lower()):
                    if len(variant) == 1:
                        chars.add(variant)
    # Guarantee full multilingual punctuation & diacritics
    for ch in "°·—–×<>%+#•…’‘«»„“İıŞşĞğÇçÖöÜüŁłĄąĆćĘęŃńÓóŚśŹźŻżЁёẞß":
        chars.add(ch)
    return sorted(ord(c) for c in chars if ord(c) >= 32)


def build_phone_px_and_grad() -> tuple[Path, Path]:
    """Build 8x8 opaque white tile + 64x256 linear-light-tuned dark handset gradient."""
    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    # 1) 8x8 opaque white RGBA tile for rectangles/borders/bars/gleams
    px_path = ICONS_DIR / "phone_px.png"
    Image.new("RGBA", (8, 8), (255, 255, 255, 255)).save(px_path, optimize=True)

    # 2) 64x256 dark vertical gradient tuned for 3D handset linear-light brightness
    #    Deep obsidian #0A0B0F -> #0E1016 -> #13151D with faint #F6DB12 top ambient glow
    gw, gh = 64, 256
    yy = np.linspace(0.0, 1.0, gh, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, 1.0, gw, dtype=np.float32)[None, :]
    # Subtle dark obsidian base ramp (kept low so linear-light RT never looks washed-out grey)
    rgb = np.zeros((gh, gw, 3), dtype=np.float32)
    top_c = np.array([10.0, 11.0, 15.0], dtype=np.float32)
    bot_c = np.array([19.0, 21.0, 29.0], dtype=np.float32)
    for c in range(3):
        rgb[..., c] = top_c[c] * (1.0 - yy) + bot_c[c] * yy

    # Subtle radial warm Forza Yellow ambient whisper behind top-center header
    dist2 = ((xx - 0.50) / 0.58) ** 2 + ((yy - 0.14) / 0.24) ** 2
    glow = np.exp(-dist2 * 1.45) * 0.085
    yel = np.array([246.0, 219.0, 18.0], dtype=np.float32)
    for c in range(3):
        rgb[..., c] = rgb[..., c] * (1.0 - glow) + yel[c] * glow

    # Very subtle vignette near sides & bottom
    side_v = 1.0 - 0.14 * ((xx - 0.5) * 2.0) ** 2
    rgb *= side_v[..., None]

    rgba = np.dstack([np.clip(np.round(rgb), 0, 255).astype(np.uint8), np.full((gh, gw), 255, dtype=np.uint8)])
    grad_path = ICONS_DIR / "phone_grad.png"
    Image.fromarray(rgba, mode="RGBA").save(grad_path, optimize=True)
    return px_path, grad_path


def _pack_glyph_atlas(codepoints: list[int], atlas_size: int = 1024):
    """Pack regular (seguisb.ttf) + bold (segoeuib.ttf) glyphs into a 1024x1024 white RGBA atlas."""
    reg_path = Path("C:/Windows/Fonts/seguisb.ttf")
    bold_path = Path("C:/Windows/Fonts/segoeuib.ttf")
    if not reg_path.exists():
        reg_path = FONTS_DIR / "Archivo-SemiBold.ttf"
    if not bold_path.exists():
        bold_path = FONTS_DIR / "Archivo-Bold.ttf"

    pad = 3
    # Find largest font size up to 34px that fits both faces cleanly inside 1024x1024
    chosen = None
    for px_sz in (34, 32, 30, 28, 26, 24):
        f_reg = ImageFont.truetype(str(reg_path), px_sz)
        f_bold = ImageFont.truetype(str(bold_path), px_sz)
        atlas = Image.new("RGBA", (atlas_size, atlas_size), (255, 255, 255, 0))
        x_cur, y_cur, row_h = pad, pad, 0
        faces_data: dict[str, dict] = {}
        ok = True

        for face_name, fnt in (("regular", f_reg), ("bold", f_bold)):
            ascent, descent = fnt.getmetrics()
            line_h = ascent + descent
            glyphs: dict[int, dict] = {}

            for cp in codepoints:
                ch = chr(cp)
                adv = float(fnt.getlength(ch))
                if cp == 32:
                    glyphs[cp] = {"u0": 0.0, "v0": 0.0, "u1": 0.0, "v1": 0.0, "w": 0, "h": 0, "ox": 0, "oy": 0, "adv": round(adv, 2)}
                    continue
                bbox = fnt.getbbox(ch)
                if not bbox:
                    glyphs[cp] = {"u0": 0.0, "v0": 0.0, "u1": 0.0, "v1": 0.0, "w": 0, "h": 0, "ox": 0, "oy": 0, "adv": round(adv, 2)}
                    continue
                bx0, by0, bx1, by1 = bbox
                gw = max(1, bx1 - bx0)
                gh = max(1, by1 - by0)

                if x_cur + gw + pad > atlas_size:
                    x_cur = pad
                    y_cur += row_h + pad
                    row_h = 0
                if y_cur + gh + pad > atlas_size:
                    ok = False
                    break

                # Render glyph alpha only onto white RGB so tinting never picks up dark fringes
                mask = Image.new("L", (gw + 4, gh + 4), 0)
                ImageDraw.Draw(mask).text((2 - bx0, 2 - by0), ch, font=fnt, fill=255)
                mb = mask.getbbox()
                if mb:
                    mx0, my0, mx1, my1 = mb
                    crop_m = mask.crop(mb)
                    cw, ch_px = crop_m.size
                    if x_cur + cw + pad > atlas_size:
                        x_cur = pad
                        y_cur += row_h + pad
                        row_h = 0
                    if y_cur + ch_px + pad > atlas_size:
                        ok = False
                        break
                    tile = Image.new("RGBA", (cw, ch_px), (255, 255, 255, 255))
                    tile.putalpha(crop_m)
                    atlas.alpha_composite(tile, (x_cur, y_cur))
                    glyphs[cp] = {
                        "u0": x_cur / atlas_size,
                        "v0": y_cur / atlas_size,
                        "u1": (x_cur + cw) / atlas_size,
                        "v1": (y_cur + ch_px) / atlas_size,
                        "w": cw,
                        "h": ch_px,
                        "ox": bx0 + (mx0 - 2),
                        "oy": by0 + (my0 - 2),
                        "adv": round(adv, 2),
                    }
                    x_cur += cw + pad
                    if ch_px > row_h:
                        row_h = ch_px
                else:
                    glyphs[cp] = {"u0": 0.0, "v0": 0.0, "u1": 0.0, "v1": 0.0, "w": 0, "h": 0, "ox": 0, "oy": 0, "adv": round(adv, 2)}

            if not ok:
                break
            faces_data[face_name] = {
                "px": px_sz,
                "ascent": ascent,
                "descent": descent,
                "line_h": line_h,
                "glyphs": glyphs,
                "kern": {},
            }

        if ok:
            chosen = (px_sz, atlas, faces_data, y_cur + row_h + pad)
            break

    if chosen is None:
        raise RuntimeError("Could not pack phone glyph atlas into 1024x1024.")
    return chosen


def build_phone_glyph_atlas() -> tuple[Path, Path, int, int, int]:
    """Generate 1024x1024 phone_glyphs.png + Unicode-keyed scripts/lib/phone_glyphs.luau."""
    codepoints = _collect_phone_charset()
    px_sz, atlas, faces_data, used_h = _pack_glyph_atlas(codepoints, atlas_size=1024)

    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    SCRIPTS_LIB_DIR.mkdir(parents=True, exist_ok=True)
    atlas_path = ICONS_DIR / "phone_glyphs.png"
    atlas.save(atlas_path, optimize=True)

    lines = [
        "--!nocheck",
        "-- Auto-generated by D:\\ForzaVICE\\outils\\build_assets.py — do not edit manually.",
        f"-- Covers ASCII 32..126 + all Unicode chars across 10 languages ({len(codepoints)} codepoints, {px_sz}px).",
        "return {",
        "    width = 1024,",
        "    height = 1024,",
        f"    px = {px_sz},",
        "    faces = {",
    ]
    for face_name in ("regular", "bold"):
        fd = faces_data[face_name]
        lines.append(f"        {face_name} = {{")
        lines.append(f"            px = {fd['px']},")
        lines.append(f"            ascent = {fd['ascent']},")
        lines.append(f"            descent = {fd['descent']},")
        lines.append(f"            line_h = {fd['line_h']},")
        lines.append("            glyphs = {")
        for cp in sorted(fd["glyphs"].keys()):
            g = fd["glyphs"][cp]
            lines.append(
                f"                [{cp}] = {{ u0 = {g['u0']:.6f}, v0 = {g['v0']:.6f}, u1 = {g['u1']:.6f}, v1 = {g['v1']:.6f}, "
                f"w = {g['w']}, h = {g['h']}, ox = {g['ox']}, oy = {g['oy']}, adv = {g['adv']:.2f} }},"
            )
        lines.append("            },")
        lines.append("            kern = {},")
        lines.append("        },")
    lines.append("    },")
    lines.append("}")
    lines.append("")

    luau_path = SCRIPTS_LIB_DIR / "phone_glyphs.luau"
    luau_path.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    return atlas_path, luau_path, px_sz, len(codepoints), used_h


# ---------------------------------------------------------------------------
# App icon resize helper (runs once coordinator drops app_icon_raw.png)
# ---------------------------------------------------------------------------

def process_app_icon_if_present() -> list[Path]:
    raw_path = MARQUE_DIR / "app_icon_raw.png"
    if not raw_path.exists():
        return []
    im = Image.open(raw_path).convert("RGBA")
    # Center-crop to square if slightly rectangular
    side = min(im.width, im.height)
    if im.width != im.height:
        x0 = (im.width - side) // 2
        y0 = (im.height - side) // 2
        im = im.crop((x0, y0, x0 + side, y0 + side))

    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    p128 = ICONS_DIR / "app_icon.png"
    p256 = MARQUE_DIR / "app_icon_256.png"
    pico = MARQUE_DIR / "icon.ico"

    im.resize((128, 128), Image.Resampling.LANCZOS).save(p128, optimize=True)
    im256 = im.resize((256, 256), Image.Resampling.LANCZOS)
    im256.save(p256, optimize=True)
    im256.save(
        pico,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    return [p128, p256, pico]


def process_skillsong_if_present() -> list[Path]:
    """Edge-flood-fill alpha extraction preserving the solid glossy black vinyl interior."""
    raw_path = MARQUE_DIR / "skillsong_raw.png"
    if not raw_path.exists():
        return []
    im = Image.open(raw_path).convert("RGB")
    arr = np.array(im, dtype=np.uint8)
    h, w, _ = arr.shape
    lum = arr.max(axis=2)

    bg_mask = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    thresh = 24
    for x in range(w):
        if lum[0, x] <= thresh:
            bg_mask[0, x] = True
            q.append((0, x))
        if lum[h - 1, x] <= thresh:
            bg_mask[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if lum[y, 0] <= thresh:
            bg_mask[y, 0] = True
            q.append((y, 0))
        if lum[y, w - 1] <= thresh:
            bg_mask[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            ny, nx = cy + dy, cx + dx
            if 0 <= ny < h and 0 <= nx < w and not bg_mask[ny, nx] and lum[ny, nx] <= thresh:
                bg_mask[ny, nx] = True
                q.append((ny, nx))

    ys, xs = np.where(~bg_mask)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1

    alpha = np.where(bg_mask, 0, 255).astype(np.float32)
    bg_im = Image.fromarray((bg_mask * 255).astype(np.uint8), mode="L")
    dil1 = np.array(bg_im.filter(ImageFilter.MaxFilter(3))) > 0
    dil2 = np.array(bg_im.filter(ImageFilter.MaxFilter(5))) > 0
    edge1 = dil1 & (~bg_mask)
    edge2 = dil2 & (~dil1) & (~bg_mask)
    lum_f = lum.astype(np.float32)
    alpha[edge1] = np.clip((lum_f[edge1] - 10.0) / 58.0, 0.0, 1.0) * 255.0
    alpha[edge2] = np.clip((lum_f[edge2] + 18.0) / 58.0, 0.35, 1.0) * 255.0

    rgb_f = arr.astype(np.float32)
    a_norm = np.clip(alpha / 255.0, 0.0, 1.0)
    unmult = edge1 & (a_norm > 0.08) & (a_norm < 0.98)
    for c in range(3):
        rgb_f[..., c] = np.where(unmult, np.clip(rgb_f[..., c] / np.maximum(a_norm, 0.25), 0.0, 255.0), rgb_f[..., c])

    rgba = np.dstack([np.clip(rgb_f, 0, 255).astype(np.uint8), np.clip(alpha, 0, 255).astype(np.uint8)])
    out_full = Image.fromarray(rgba, mode="RGBA")
    side = int(max(x1 - x0, y1 - y0) * 1.05)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(out_full, (round(side / 2.0 - (x0 + x1) / 2.0), round(side / 2.0 - (y0 + y1) / 2.0)))

    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    p128 = ICONS_DIR / "skillsong.png"
    p256 = MARQUE_DIR / "skillsong_256.png"
    sq.resize((256, 256), Image.Resampling.LANCZOS).save(p256, optimize=True)
    sq.resize((128, 128), Image.Resampling.LANCZOS).save(p128, optimize=True)
    return [p128, p256]


# ---------------------------------------------------------------------------
# 13 Studio-clean 44.1 kHz 16-bit mono PCM WAV SFX
# ---------------------------------------------------------------------------

def _t(dur: float) -> np.ndarray:
    return np.linspace(0.0, dur, int(round(dur * SR)), endpoint=False, dtype=np.float64)


def _env_ad(t: np.ndarray, atk: float, dec: float, curve: float = 1.0) -> np.ndarray:
    e = np.where(t < atk, np.clip(t / max(atk, 1e-5), 0.0, 1.0), np.exp(-np.maximum(0.0, t - atk) / max(dec, 1e-5) * curve))
    return e


def _fm_bell(t: np.ndarray, freq: float, mod_ratio: float = 2.0, mod_idx: float = 0.9, decay: float = 0.14) -> np.ndarray:
    mod_env = np.exp(-t / max(decay * 0.45, 0.015))
    mod = np.sin(2.0 * np.pi * freq * mod_ratio * t) * mod_idx * mod_env
    sig = np.sin(2.0 * np.pi * freq * t + mod)
    sig += 0.25 * np.sin(2.0 * np.pi * freq * 2.0 * t) * np.exp(-t / max(decay * 0.5, 0.02))
    sig += 0.10 * np.sin(2.0 * np.pi * freq * 3.0 * t) * np.exp(-t / max(decay * 0.3, 0.015))
    return sig * _env_ad(t, 0.003, decay, 1.35)


def _warm_tone(t: np.ndarray, freq: float, detune_cents: float = 5.0) -> np.ndarray:
    d = 2.0 ** (detune_cents / 1200.0)
    return (
        0.5 * np.sin(2.0 * np.pi * freq * t)
        + 0.25 * np.sin(2.0 * np.pi * freq * d * t)
        + 0.25 * np.sin(2.0 * np.pi * freq / d * t)
        + 0.18 * np.sin(2.0 * np.pi * freq * 2.0 * t)
    )


def _lowpass_fft(sig: np.ndarray, cutoff_hz: float) -> np.ndarray:
    freqs = np.fft.rfftfreq(len(sig), d=1.0 / SR)
    spec = np.fft.rfft(sig)
    resp = 1.0 / (1.0 + (freqs / max(cutoff_hz, 20.0)) ** 4)
    return np.fft.irfft(spec * resp, n=len(sig))


def _bandpass_sweep(noise: np.ndarray, f_start: float, f_end: float, bw: float = 0.55) -> np.ndarray:
    # Smooth time-varying resonant filter using biquad bandpass coefficients
    n = len(noise)
    out = np.zeros(n, dtype=np.float64)
    x1 = x2 = y1 = y2 = 0.0
    step = 64
    for i in range(0, n, step):
        end = min(n, i + step)
        frac = i / max(1, n - 1)
        fc = f_start * ((f_end / f_start) ** frac)
        w0 = 2.0 * np.pi * fc / SR
        alpha = math.sin(w0) * math.sinh(math.log(2.0) / 2.0 * bw * w0 / max(math.sin(w0), 1e-4))
        a0 = 1.0 + alpha
        b0 = alpha / a0
        b2 = -alpha / a0
        a1 = (-2.0 * math.cos(w0)) / a0
        a2 = (1.0 - alpha) / a0
        for j in range(i, end):
            x0 = float(noise[j])
            y0 = b0 * x0 + b2 * x2 - a1 * y1 - a2 * y2
            out[j] = y0
            x2, x1 = x1, x0
            y2, y1 = y1, y0
    return out


def _place(buf: np.ndarray, sig: np.ndarray, offset_s: float, gain: float = 1.0) -> None:
    i0 = int(round(offset_s * SR))
    if i0 >= len(buf):
        return
    n = min(len(sig), len(buf) - i0)
    buf[i0:i0 + n] += sig[:n] * gain


def _finalize_pcm(sig: np.ndarray, peak_db: float = -1.2) -> bytes:
    sig = np.nan_to_num(sig, nan=0.0, posinf=0.0, neginf=0.0)
    sig = sig - np.mean(sig)
    # Soft saturation glue
    sig = np.tanh(sig * 1.15)
    # Clean fade-in (2 ms) & fade-out (18 ms) to avoid clicks
    fi = min(len(sig) // 8, int(0.002 * SR))
    fo = min(len(sig) // 4, int(0.018 * SR))
    if fi > 1:
        sig[:fi] *= np.linspace(0.0, 1.0, fi)
    if fo > 1:
        sig[-fo:] *= np.linspace(1.0, 0.0, fo) ** 1.5
    peak = float(np.max(np.abs(sig)))
    target = 10.0 ** (peak_db / 20.0)
    if peak > 1e-6:
        sig = sig * (target / peak)
    pcm = np.clip(np.round(sig * 32767.0), -32767, 32767).astype("<i2")
    return pcm.tobytes()


def _write_wav(path: Path, sig: np.ndarray, peak_db: float = -1.2) -> float:
    data = _finalize_pcm(sig, peak_db=peak_db)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(data)
    return len(sig) / SR


def sfx_tier1() -> np.ndarray:
    buf = np.zeros(int(0.24 * SR))
    _place(buf, _fm_bell(_t(0.22), 1046.50, 2.0, 0.55, 0.09), 0.0, 0.85)  # C6
    _place(buf, _warm_tone(_t(0.20), 523.25) * _env_ad(_t(0.20), 0.004, 0.07), 0.0, 0.25)
    return buf


def sfx_tier2() -> np.ndarray:
    buf = np.zeros(int(0.30 * SR))
    _place(buf, _fm_bell(_t(0.22), 1046.50, 2.0, 0.65, 0.08), 0.0, 0.70)    # C6
    _place(buf, _fm_bell(_t(0.24), 1318.51, 2.0, 0.75, 0.11), 0.055, 0.90)  # E6
    _place(buf, _warm_tone(_t(0.24), 659.25) * _env_ad(_t(0.24), 0.006, 0.09), 0.05, 0.28)
    return buf


def sfx_tier3() -> np.ndarray:
    buf = np.zeros(int(0.38 * SR))
    notes = [(0.0, 1046.50, 0.65), (0.048, 1318.51, 0.75), (0.096, 1567.98, 0.95)]  # C6 E6 G6
    for off, f, g in notes:
        _place(buf, _fm_bell(_t(0.28), f, 2.0, 0.85, 0.13), off, g)
    _place(buf, _warm_tone(_t(0.32), 523.25) * _env_ad(_t(0.32), 0.008, 0.12), 0.0, 0.26)
    return buf


def sfx_tier4() -> np.ndarray:
    buf = np.zeros(int(0.52 * SR))
    notes = [(0.0, 1046.50, 0.65), (0.045, 1318.51, 0.72), (0.090, 1567.98, 0.82), (0.140, 2093.00, 1.0)]
    for off, f, g in notes:
        _place(buf, _fm_bell(_t(0.38), f, 2.0, 0.95, 0.16), off, g)
    # Punchy golden chord bed underneath
    tb = _t(0.42)
    bed = (
        _warm_tone(tb, 523.25, 6.0)
        + 0.7 * _warm_tone(tb, 659.25, 5.0)
        + 0.7 * _warm_tone(tb, 783.99, 7.0)
    ) * _env_ad(tb, 0.010, 0.16)
    _place(buf, _lowpass_fft(bed, 3200.0), 0.08, 0.34)
    return buf


def sfx_nearmiss() -> np.ndarray:
    rng = np.random.default_rng(42)
    dur = 0.26
    t = _t(dur)
    noise = rng.standard_normal(len(t))
    whoosh = _bandpass_sweep(noise, 3400.0, 260.0, bw=0.52)
    # Slight comb delay creates crisp stereo-feel doppler rush even in mono
    delay = int(0.0024 * SR)
    comb = np.copy(whoosh)
    comb[delay:] += 0.42 * whoosh[:-delay]
    # Doppler tonal zip
    f_inst = 920.0 * (0.28 ** (t / dur))
    phase = 2.0 * np.pi * np.cumsum(f_inst) / SR
    zip_tone = np.sin(phase) * np.exp(-((t - 0.09) / 0.055) ** 2) * 0.22
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 1.25
    return (comb * 1.45 + zip_tone) * env


def sfx_mult_up() -> np.ndarray:
    buf = np.zeros(int(0.28 * SR))
    # Bright crystalline ascending double ping
    _place(buf, _fm_bell(_t(0.18), 1174.66, 3.0, 0.55, 0.07), 0.0, 0.72)   # D6
    _place(buf, _fm_bell(_t(0.24), 1760.00, 2.0, 0.80, 0.12), 0.042, 0.98) # A6
    # Subtle crystalline sparkle glint
    ts = _t(0.14)
    spark = np.sin(2.0 * np.pi * 3520.0 * ts) * _env_ad(ts, 0.002, 0.05) * 0.16
    _place(buf, spark, 0.05, 1.0)
    return buf


def sfx_bank() -> np.ndarray:
    buf = np.zeros(int(0.48 * SR))
    # Punchy rewarding lock-in sub thump
    tk = _t(0.16)
    f_k = 145.0 * np.exp(-tk / 0.032) + 52.0
    kick = np.sin(2.0 * np.pi * np.cumsum(f_k) / SR) * _env_ad(tk, 0.002, 0.065)
    _place(buf, kick, 0.0, 0.58)
    # Warm shimmering Fmaj9 / Cmaj9 synth stab
    tc = _t(0.46)
    chord = (
        0.55 * _warm_tone(tc, 261.63, 4.0)
        + 0.45 * _warm_tone(tc, 329.63, 5.0)
        + 0.45 * _warm_tone(tc, 392.00, 6.0)
        + 0.36 * _warm_tone(tc, 493.88, 5.0)
        + 0.34 * _warm_tone(tc, 587.33, 6.0)
    )
    chord = _lowpass_fft(chord, 2800.0) * _env_ad(tc, 0.008, 0.21, 1.2)
    _place(buf, chord, 0.015, 0.72)
    # Crisp celebratory top chime
    _place(buf, _fm_bell(_t(0.32), 1567.98, 2.0, 0.70, 0.14), 0.01, 0.52)
    _place(buf, _fm_bell(_t(0.32), 2093.00, 2.0, 0.65, 0.16), 0.045, 0.48)
    return buf


def sfx_record() -> np.ndarray:
    buf = np.zeros(int(0.58 * SR))
    # Short radiant golden arpeggio: D5 F#5 A5 D6 F#6 A6
    freqs = [587.33, 739.99, 880.00, 1174.66, 1479.98, 1760.00]
    for i, f in enumerate(freqs):
        off = i * 0.052
        _place(buf, _fm_bell(_t(0.32), f, 2.0, 0.78, 0.14), off, 0.55 + i * 0.08)
    tc = _t(0.36)
    glow = (_warm_tone(tc, 587.33, 5.0) + 0.65 * _warm_tone(tc, 880.00, 6.0)) * _env_ad(tc, 0.02, 0.18)
    _place(buf, _lowpass_fft(glow, 2400.0), 0.20, 0.34)
    return buf


def sfx_break() -> np.ndarray:
    rng = np.random.default_rng(7)
    dur = 0.42
    t = _t(dur)
    # Clean muted downward power-down sweep
    f_dn = 320.0 * (0.20 ** (t / dur))
    ph = 2.0 * np.pi * np.cumsum(f_dn) / SR
    drop = (np.sin(ph) + 0.25 * np.sin(2.0 * ph)) * _env_ad(t, 0.005, 0.19, 1.3)
    drop = _lowpass_fft(drop, 900.0)
    # Subtle tasteful glass/ceramic crackle ticks
    crack = np.zeros_like(t)
    raw = rng.standard_normal(len(t))
    hi = _bandpass_sweep(raw, 2800.0, 1100.0, bw=0.9)
    for off, amp in ((0.0, 0.45), (0.032, 0.28), (0.068, 0.18)):
        i0 = int(off * SR)
        m = min(int(0.028 * SR), len(t) - i0)
        crack[i0:i0 + m] += hi[i0:i0 + m] * np.exp(-np.linspace(0, 5.0, m)) * amp
    return drop * 0.85 + crack * 0.55


def sfx_shield_save() -> np.ndarray:
    buf = np.zeros(int(0.44 * SR))
    # Protective low thump
    tl = _t(0.22)
    f_l = 180.0 * np.exp(-tl / 0.04) + 64.0
    thump = np.sin(2.0 * np.pi * np.cumsum(f_l) / SR) * _env_ad(tl, 0.002, 0.09)
    _place(buf, thump, 0.0, 0.55)
    # Resonant metallic shield deflect partials (inharmonic ring)
    tm = _t(0.42)
    ring = np.zeros_like(tm)
    for f, a, d in ((740.0, 0.48, 0.16), (1185.0, 0.40, 0.14), (1920.0, 0.30, 0.11), (2690.0, 0.20, 0.08)):
        ring += a * np.sin(2.0 * np.pi * f * tm) * _env_ad(tm, 0.002, d, 1.4)
    _place(buf, ring, 0.0, 0.85)
    # Sweeping upward energy shimmer confirming survival
    _place(buf, _fm_bell(_t(0.28), 1479.98, 2.5, 0.60, 0.13), 0.08, 0.45)
    return buf


def sfx_skillsong() -> np.ndarray:
    rng = np.random.default_rng(19)
    dur = 0.60
    t = _t(dur)
    # Upbeat synthwave riser sweep (Vice sunset A-minor/C-major shimmer)
    r_env = np.clip(t / 0.46, 0.0, 1.0) ** 1.7
    r_env = np.where(t > 0.46, np.exp(-(t - 0.46) / 0.09), r_env)
    saw = np.zeros_like(t)
    for base in (220.0, 261.63, 329.63, 440.0):
        f_sw = base * (1.0 + 0.08 * (t / dur))
        for k in (1, 2, 3):
            saw += (1.0 / k) * np.sin(2.0 * np.pi * np.cumsum(f_sw * k) / SR)
    saw *= 0.20 * r_env
    # Airy filter-opening noise riser
    n_sw = _bandpass_sweep(rng.standard_normal(len(t)), 380.0, 4600.0, bw=0.65) * 0.22 * r_env
    buf = saw + n_sw
    # Bright landing sparkle at climax
    _place(buf, _fm_bell(_t(0.26), 1760.00, 2.0, 0.85, 0.11), 0.34, 0.55)
    _place(buf, _fm_bell(_t(0.22), 2093.00, 2.0, 0.70, 0.10), 0.39, 0.55)
    return buf


def sfx_toggle_on() -> np.ndarray:
    buf = np.zeros(int(0.20 * SR))
    _place(buf, _fm_bell(_t(0.11), 659.25, 2.0, 0.35, 0.045), 0.0, 0.65)   # E5
    _place(buf, _fm_bell(_t(0.14), 1046.50, 2.0, 0.45, 0.065), 0.055, 0.85) # C6
    return buf


def sfx_toggle_off() -> np.ndarray:
    buf = np.zeros(int(0.20 * SR))
    _place(buf, _fm_bell(_t(0.11), 880.00, 2.0, 0.30, 0.045), 0.0, 0.70)   # A5
    _place(buf, _fm_bell(_t(0.14), 523.25, 2.0, 0.25, 0.065), 0.055, 0.65) # C5
    return buf


SFX_BUILDERS: dict[str, Callable[[], np.ndarray]] = {
    "tier1": sfx_tier1,
    "tier2": sfx_tier2,
    "tier3": sfx_tier3,
    "tier4": sfx_tier4,
    "nearmiss": sfx_nearmiss,
    "mult_up": sfx_mult_up,
    "bank": sfx_bank,
    "record": sfx_record,
    "break": sfx_break,
    "shield_save": sfx_shield_save,
    "skillsong": sfx_skillsong,
    "toggle_on": sfx_toggle_on,
    "toggle_off": sfx_toggle_off,
}


def build_sfx() -> list[tuple[Path, float]]:
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    results = []
    for name, fn in SFX_BUILDERS.items():
        path = SFX_DIR / f"{name}.wav"
        dur = _write_wav(path, fn())
        results.append((path, dur))
    return results


def main() -> None:
    parser = argparse.ArgumentParser(description="Build ForzaVICE visual assets (and optional fallback SFX).")
    parser.add_argument("--synth-fallback", action="store_true", help="Overwrite assets/sfx/*.wav with Python synth fallback (default preserves Lumina WAVs).")
    args = parser.parse_args()

    icons = build_icons()
    print(f"[ok] Generated {len(icons)} skill icons (64x64 RGBA) in {ICONS_DIR}")
    sheet = build_icons_contact_sheet()
    print(f"[ok] Icons contact sheet -> {sheet} ({sheet.stat().st_size:,} B)")
    wm = build_wordmark()
    print(f"[ok] Wordmark -> {wm} ({wm.stat().st_size:,} B)")
    logo = build_forzavice_logo()
    print(f"[ok] Phone header logo -> {logo} ({logo.stat().st_size:,} B)")
    ss_fh = build_skillsong_fh_icon()
    print(f"[ok] Forza Horizon Skill Song icon -> {ss_fh} ({ss_fh.stat().st_size:,} B)")
    app_out = build_flat_app_icon()
    print("[ok] Flat native phone tile icons:", ", ".join(f"{p.name} ({p.stat().st_size:,} B)" for p in app_out))
    px_p, grad_p = build_phone_px_and_grad()
    print(f"[ok] Handset RT base tiles -> {px_p.name} ({px_p.stat().st_size:,} B), {grad_p.name} ({grad_p.stat().st_size:,} B)")
    gl_png, gl_luau, gl_px, gl_cnt, gl_h = build_phone_glyph_atlas()
    print(f"[ok] Handset glyph atlas -> {gl_png.name} ({gl_png.stat().st_size:,} B, {gl_px}px, {gl_cnt} glyphs/face, used {gl_h}/1024 px height) + {gl_luau.name} ({gl_luau.stat().st_size:,} B)")

    if args.synth_fallback:
        sfx = build_sfx()
        max_dur = max(d for _, d in sfx)
        print(f"[ok] Synthesized {len(sfx)} fallback WAV SFX in {SFX_DIR} (max duration: {max_dur:.3f}s)")
    else:
        existing_wavs = list(SFX_DIR.glob("*.wav"))
        print(f"[ok] Preserved {len(existing_wavs)} Lumina SFX WAVs in {SFX_DIR} (pass --synth-fallback to overwrite).")


if __name__ == "__main__":
    main()
