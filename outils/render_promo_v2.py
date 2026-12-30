# SPDX-License-Identifier: GPL-3.0-or-later
"""ForzaVICE v2.0 1:1 Promo Screenshot Compositor & English Promo Video Renderer.

Renders strictly authentic Forza Horizon palette (#F6DB12 / #FFFFFF / #121316 / rgba(20,22,26,0.72)):
  - Single sequential FIFO two-tone skill capsule (NO clutter stacks!)
  - Skewed 11-deg Forza Yellow multiplier badge with clockwise perimeter countdown trace
  - Tilted 2-tone skillsong_fh.png with cardiac lub-dub heartbeat (~108 BPM)
  - Discreet single bottom-left FORZAVICE wordmark signature (via watermark.py)
  - Short 1:1 English-only promo video:
      D:\\ForzaVICE\\promo\\1x1\\forzavice_promo_1x1_en.mp4 (1080x1080, 6.5 s, 60 fps, H.264 < 1.9 MB)
      muxed with Lumina SFX at 16% volume (0.16 gain)!

Usage:
  python outils/render_promo_v2.py --plates-dir promo/plates --out-dir promo/1x1
  python outils/render_promo_v2.py --plates-dir promo/plates --out-dir promo/1x1 --video-only
"""

from __future__ import annotations

import argparse
import math
import shutil
import subprocess
import tempfile
import wave
from pathlib import Path
from typing import Sequence

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

import watermark

REPO_ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = REPO_ROOT / "mod" / "forzavice" / "assets"
FONTS_DIR = ASSETS_DIR / "fonts"
ICONS_DIR = ASSETS_DIR / "icons"
SFX_DIR = ASSETS_DIR / "sfx"
MARQUE_DIR = REPO_ROOT / "marque"

# Unified authentic Forza Motorsport palette (zero pink/cyan/blue/purple)
YELLOW = (246, 219, 18, 255)    # #F6DB12
WHITE = (255, 255, 255, 255)    # #FFFFFF
CHARCOAL = (18, 19, 22, 255)    # #121316
SMOKED = (20, 22, 26, 184)      # rgba(20,22,26,0.72)
SR = 44100


def _font(px: int, bold: bool = True) -> ImageFont.FreeTypeFont:
    p = FONTS_DIR / ("Archivo-Bold.ttf" if bold else "Archivo-SemiBold.ttf")
    if p.exists():
        return ImageFont.truetype(str(p), max(8, int(round(px))))
    return ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", max(8, int(round(px))))


def _shear_rgba(im: Image.Image, skew: float = 0.19438) -> Image.Image:
    w, h = im.size
    dx = abs(skew) * h
    nw = int(math.ceil(w + dx))
    return im.transform(
        (nw, h),
        Image.Transform.AFFINE,
        (1, skew, -dx * 0.55, 0, 1, 0),
        resample=Image.Resampling.BICUBIC,
    )


def _heartbeat(t_s: float, bpm: float = 108.0) -> float:
    period = 60.0 / bpm
    p = (t_s % period) / period
    if p < 0.14:
        return math.sin((p / 0.14) * math.pi)
    if p < 0.24:
        return 0.16 * (1.0 - (p - 0.14) / 0.10)
    if p < 0.39:
        return math.sin(((p - 0.24) / 0.15) * math.pi) * 0.72
    return 0.0


def _format_pts(n: int) -> str:
    return f"{int(round(n)):,}".replace(",", " ")


def _format_mmss(sec: float) -> str:
    tot = max(0, int(round(sec)))
    return f"{tot // 60:02d}:{tot % 60:02d}"


def _load_tinted_icon(name: str, size: int, color=CHARCOAL) -> Image.Image:
    path = ICONS_DIR / f"{name}.png"
    if not path.exists():
        return Image.new("RGBA", (size, size), (0, 0, 0, 0))
    im = Image.open(path).convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    a = im.getchannel("A")
    out = Image.new("RGBA", (size, size), (*color[:3], 255))
    out.putalpha(a)
    return out


def _draw_shadow_text(
    canvas: Image.Image,
    xy: tuple[float, float],
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: tuple[int, int, int, int],
    *,
    anchor: str = "la",
    shadow_alpha: float = 0.72,
    italic_skew: float = 0.0,
) -> tuple[int, int]:
    tmp = Image.new("RGBA", (int(font.getlength(text)) + 48, int(font.size * 1.6)), (0, 0, 0, 0))
    td = ImageDraw.Draw(tmp)
    td.text((20, int(font.size * 0.18)), text, font=font, fill=fill)
    bbox = tmp.getbbox()
    if bbox:
        tmp = tmp.crop(bbox)
    if abs(italic_skew) > 0.001:
        tmp = _shear_rgba(tmp, italic_skew)
        b2 = tmp.getbbox()
        if b2:
            tmp = tmp.crop(b2)
    tw, th = tmp.size

    x, y = xy
    if anchor[0] == "m":
        x -= tw * 0.5
    elif anchor[0] == "r":
        x -= tw
    if anchor[1] == "m":
        y -= th * 0.5
    elif anchor[1] == "b":
        y -= th

    xi, yi = int(round(x)), int(round(y))
    sh_a = tmp.getchannel("A").filter(ImageFilter.GaussianBlur(radius=max(1.5, font.size * 0.045))).point(
        lambda v: int(round(v * shadow_alpha))
    )
    sh = Image.new("RGBA", (tw, th), (8, 9, 12, 0))
    sh.putalpha(sh_a)
    canvas.alpha_composite(sh, (xi + 2, yi + 3))
    canvas.alpha_composite(tmp, (xi, yi))
    return tw, th


def _draw_mult_badge(
    canvas: Image.Image,
    cx: float,
    cy: float,
    h: float,
    label: str,
    timer_ratio: float,
    scale: float = 1.0,
) -> None:
    bh = max(24, int(round(h * scale)))
    bw = int(round(bh * 2.55))
    pad = int(round(bh * 0.35))
    tw, th = bw + pad * 2, bh + pad * 2
    box = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    d = ImageDraw.Draw(box)

    x0, y0 = pad, pad
    x1, y1 = pad + bw, pad + bh
    # Smoked outer perimeter countdown track
    d.rounded_rectangle([x0 - 3, y0 - 3, x1 + 3, y1 + 3], radius=5, fill=(18, 19, 22, 160))
    # Solid Forza Yellow body
    d.rounded_rectangle([x0, y0, x1, y1], radius=4, fill=YELLOW)

    # Clockwise perimeter countdown trace (#FFFFFF tip + #F6DB12 stroke)
    ratio = max(0.0, min(1.0, timer_ratio))
    if ratio > 0.01:
        pts = [
            (x0 - 2, y0 - 2),
            (x1 + 2, y0 - 2),
            (x1 + 2, y1 + 2),
            (x0 - 2, y1 + 2),
            (x0 - 2, y0 - 2),
        ]
        seg_lens = [math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(4)]
        rem = sum(seg_lens) * ratio
        for i in range(4):
            if rem <= 0:
                break
            p0, p1 = pts[i], pts[i + 1]
            sl = seg_lens[i]
            if rem >= sl:
                d.line([p0, p1], fill=YELLOW, width=4)
                rem -= sl
            else:
                f = rem / sl
                ex = p0[0] + (p1[0] - p0[0]) * f
                ey = p0[1] + (p1[1] - p0[1]) * f
                d.line([p0, (ex, ey)], fill=YELLOW, width=4)
                d.ellipse((ex - 3.5, ey - 3.5, ex + 3.5, ey + 3.5), fill=WHITE)
                break

    fnt = _font(int(round(bh * 0.64)), bold=True)
    d.text((tw * 0.5, th * 0.52), label, font=fnt, fill=CHARCOAL, anchor="mm")
    sheared = _shear_rgba(box, 0.19438)
    sw, sh = sheared.size
    canvas.alpha_composite(sheared, (int(round(cx - sw * 0.5)), int(round(cy - sh * 0.5))))


def _draw_skill_capsule(
    canvas: Image.Image,
    cx: float,
    cy: float,
    s: float,
    icon_name: str,
    label: str,
    right_text: str,
    *,
    alpha: float = 1.0,
    scale: float = 1.0,
) -> None:
    if alpha <= 0.02:
        return
    ch = max(20, int(round(36 * s * scale)))
    f_left = _font(int(round(19 * s * scale)), bold=True)
    f_right = _font(int(round(19 * s * scale)), bold=True)
    ic_sz = int(round(20 * s * scale))
    pad_x = int(round(13 * s * scale))
    gap = int(round(7 * s * scale))

    txt_l = label.upper()
    lw = pad_x + ic_sz + gap + int(round(f_left.getlength(txt_l))) + pad_x
    rw = pad_x + int(round(f_right.getlength(right_text))) + pad_x
    tot_w = lw + rw

    cap = Image.new("RGBA", (tot_w + 16, ch + 8), (0, 0, 0, 0))
    d = ImageDraw.Draw(cap)
    # Left solid #F6DB12 Forza Yellow half
    d.rectangle([8, 4, 8 + lw, 4 + ch], fill=YELLOW)
    # Right smoked dark glass half
    d.rectangle([8 + lw, 4, 8 + tot_w, 4 + ch], fill=SMOKED)

    ic = _load_tinted_icon(icon_name, ic_sz, CHARCOAL)
    cap.alpha_composite(ic, (8 + pad_x, 4 + (ch - ic_sz) // 2))
    d.text((8 + pad_x + ic_sz + gap, 4 + ch * 0.52), txt_l, font=f_left, fill=CHARCOAL, anchor="lm")
    d.text((8 + lw + rw * 0.5, 4 + ch * 0.52), right_text, font=f_right, fill=WHITE, anchor="mm")

    sheared = _shear_rgba(cap, 0.19438)
    if alpha < 0.999:
        a = sheared.getchannel("A").point(lambda v: int(round(v * max(0.0, alpha))))
        sheared.putalpha(a)
    sw, sh = sheared.size
    canvas.alpha_composite(sheared, (int(round(cx - sw * 0.5)), int(round(cy - sh * 0.5))))


def compose_forza_hud(
    base_im: Image.Image,
    *,
    score: int | None = None,
    mult_label: str | None = None,
    timer_ratio: float = 0.78,
    badge_scale: float = 1.0,
    skill: tuple[str, str, str] | None = None,
    skill_alpha: float = 1.0,
    skill_dy: float = 0.0,
    skill_scale: float = 1.0,
    skill_song_sec: float | None = None,
    heartbeat_t: float = 0.0,
    banked_score: int | None = None,
    banked_subtitle: str = "SKILL CHAIN BANKED",
    banked_alpha: float = 1.0,
    add_watermark: bool = True,
) -> Image.Image:
    """Overlay the authentic ForzaVICE English HUD onto a square RGBA canvas."""
    canvas = base_im.convert("RGBA").copy()
    w, h = canvas.size
    s = h / 1080.0
    cx = w * 0.5

    # Soft subtle top vignette so yellow/white typography pops cleanly over daylight sky
    if score is not None or banked_score is not None or skill_song_sec is not None:
        vig_h = int(round(290 * s))
        grad = np.linspace(1.0, 0.0, vig_h, dtype=np.float32)[:, None] ** 1.7
        vig_a = np.clip(grad * 115.0, 0, 255).astype(np.uint8)
        vig_rgba = np.zeros((vig_h, w, 4), dtype=np.uint8)
        vig_rgba[..., 0:3] = (12, 13, 16)
        vig_rgba[..., 3] = vig_a
        canvas.alpha_composite(Image.fromarray(vig_rgba, mode="RGBA"), (0, 0))

    cur_y = 38.0 * s

    # Line 1: Skill Song icon with cardiac lub-dub heartbeat + timer
    if skill_song_sec is not None:
        beat = _heartbeat(heartbeat_t, 108.0)
        ss_path = ICONS_DIR / "skillsong_fh.png"
        if ss_path.exists():
            ic_base = 56.0 * s
            ic_sz = int(round(ic_base * (1.0 + 0.18 * beat)))
            ic_im = Image.open(ss_path).convert("RGBA").resize((ic_sz, ic_sz), Image.Resampling.LANCZOS)
            # Subtle single yellow ripple ring on strong lub beat
            if beat > 0.25:
                ring_r = ic_base * (0.52 + 0.30 * (1.0 - beat))
                ring_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
                rd = ImageDraw.Draw(ring_layer)
                rcy = cur_y + ic_base * 0.5
                rd.ellipse(
                    (cx - ring_r, rcy - ring_r, cx + ring_r, rcy + ring_r),
                    outline=(246, 219, 18, int(round(beat * 125))),
                    width=max(2, int(round(2.4 * s))),
                )
                canvas.alpha_composite(ring_layer)
            canvas.alpha_composite(ic_im, (int(round(cx - ic_sz * 0.5)), int(round(cur_y + (ic_base - ic_sz) * 0.5))))
            cur_y += ic_base + 8.0 * s

        f_song = _font(int(round(21 * s)), bold=True)
        lbl_a = "SKILL SONG  "
        lbl_b = _format_mmss(skill_song_sec)
        wa = f_song.getlength(lbl_a)
        wb = f_song.getlength(lbl_b)
        tot = wa + wb
        _draw_shadow_text(canvas, (cx - tot * 0.5, cur_y), lbl_a, f_song, WHITE, anchor="lt")
        _draw_shadow_text(canvas, (cx - tot * 0.5 + wa, cur_y), lbl_b, f_song, YELLOW, anchor="lt")
        cur_y += 30.0 * s

    # Banked state (replaces active chain lines cleanly)
    if banked_score is not None and banked_alpha > 0.02:
        f_big = _font(int(round(78 * s)), bold=True)
        f_sub = _font(int(round(23 * s)), bold=True)
        b_col = (246, 219, 18, int(round(255 * banked_alpha)))
        w_col = (255, 255, 255, int(round(255 * banked_alpha)))
        _draw_shadow_text(
            canvas, (cx, cur_y + 6 * s), _format_pts(banked_score), f_big, b_col,
            anchor="mt", shadow_alpha=0.72 * banked_alpha, italic_skew=0.19438,
        )
        _draw_shadow_text(
            canvas, (cx, cur_y + 84 * s), banked_subtitle.upper(), f_sub, w_col,
            anchor="mt", shadow_alpha=0.72 * banked_alpha,
        )
    elif score is not None and mult_label is not None:
        # Line 2: Big floating #F6DB12 score + skewed [xN.0] multiplier badge side-by-side
        f_sc = _font(int(round(62 * s)), bold=True)
        sc_txt = _format_pts(score)
        sc_w = f_sc.getlength(sc_txt) + 14 * s
        badge_h = 48.0 * s
        badge_w = badge_h * 2.55 * badge_scale
        gap = 12.0 * s
        total_w = sc_w + gap + badge_w
        row_cy = cur_y + 34.0 * s

        _draw_shadow_text(
            canvas, (cx - total_w * 0.5 + sc_w * 0.5, row_cy), sc_txt, f_sc, YELLOW,
            anchor="mm", shadow_alpha=0.78, italic_skew=0.19438,
        )
        _draw_mult_badge(
            canvas, cx + total_w * 0.5 - badge_w * 0.5, row_cy, badge_h,
            mult_label, timer_ratio, scale=badge_scale,
        )
        cur_y += 74.0 * s

        # Line 3: STRICTLY ONE sequential FIFO two-tone skill capsule
        if skill is not None:
            icon_name, sk_label, sk_right = skill
            _draw_skill_capsule(
                canvas, cx, cur_y + 18.0 * s + skill_dy * s, s,
                icon_name, sk_label, sk_right,
                alpha=skill_alpha, scale=skill_scale,
            )

    if add_watermark:
        sig = watermark.build_signature_overlay(canvas.size, position="bottom-left", tagline="", include_icon=False)
        canvas = Image.alpha_composite(canvas, sig)

    return canvas


def _find_plate(plates_dir: Path, tokens: Sequence[str]) -> Path | None:
    if not plates_dir.exists():
        return None
    files = [
        p for p in sorted(plates_dir.iterdir())
        if p.is_file() and p.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp"}
    ]
    # Exact prefix match first, then substring fallback (handles nano_01_* .. nano_04_*)
    for p in files:
        low = p.stem.lower()
        if any(low.startswith(tok) for tok in tokens):
            return p
    for p in files:
        low = p.stem.lower()
        if any(tok in low for tok in tokens):
            return p
    return None


def _save_jpg(im: Image.Image, dst: Path, quality: int = 92, max_bytes: int = 1_500_000) -> int:
    dst.parent.mkdir(parents=True, exist_ok=True)
    rgb = im.convert("RGB")
    q = quality
    while q >= 70:
        import io
        buf = io.BytesIO()
        rgb.save(buf, format="JPEG", quality=q, subsampling=0 if q >= 86 else 2, optimize=True)
        data = buf.getvalue()
        if len(data) <= max_bytes or q == 70:
            dst.write_bytes(data)
            return len(data)
        q -= 4
    return dst.stat().st_size


def render_stills(plates_dir: Path, out_dir: Path) -> list[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []

    specs = [
        (
            ("01_drift", "nano_01", "drift"), "01_forza_drift_chain.jpg",
            dict(score=40795, mult_label="x10.0", timer_ratio=0.82, skill=("drift", "ULTIMATE DRIFT", "2 500"),
                 skill_song_sec=148.0, heartbeat_t=0.06),
        ),
        (
            ("02_nearmiss", "nano_02", "nearmiss"), "02_forza_nearmiss_speed.jpg",
            dict(score=18450, mult_label="x4.0", timer_ratio=0.71, skill=("nearmiss", "AWESOME NEAR MISS", "700")),
        ),
        (
            ("03_air", "nano_03", "air", "jump"), "03_forza_jump_air.jpg",
            dict(score=26900, mult_label="x5.0", timer_ratio=0.66, skill=("air", "ULTIMATE AIR", "1 200")),
        ),
        (
            ("04_speed", "nano_04", "speed", "coast"), "04_forza_coastal_speed.jpg",
            dict(banked_score=46456, banked_subtitle="SKILL CHAIN BANKED", skill_song_sec=112.0, heartbeat_t=0.18),
        ),
    ]

    for prefixes, out_name, hud_kwargs in specs:
        src = _find_plate(plates_dir, prefixes)
        if src is None:
            print(f"[skip] No plate matching {prefixes} in {plates_dir}")
            continue
        sq = watermark.smart_crop_square(Image.open(src).convert("RGBA"), out_size=1200, crop_mode="center")
        comp = compose_forza_hud(sq, **hud_kwargs)
        dst = out_dir / out_name
        sz = _save_jpg(comp, dst)
        print(f"[ok] Still -> {dst} ({sz:,} B)")
        written.append(dst)

    # Pass through real 3D phone captures (avoid double-watermarking if already 1:1 exported!)
    for prefixes, out_name in (
        (("05_phone", "05_native", "phone_perks"), "05_native_phone_perks.jpg"),
        (("06_phone", "06_native", "phone_board", "phone_pilotes"), "06_native_phone_pilotes.jpg"),
    ):
        src = _find_plate(plates_dir, prefixes)
        if src is None:
            continue
        dst = out_dir / out_name
        with Image.open(src) as pim:
            already_sq = (pim.width == 1200 and pim.height == 1200 and src.suffix.lower() in (".jpg", ".jpeg"))
        if already_sq:
            shutil.copy2(src, dst)
            print(f"[ok] Phone (passthrough, already 1:1 watermarked) -> {dst} ({dst.stat().st_size:,} B)")
        else:
            watermark.watermark_image(src, dst, style="signature", ratio="1:1", size=1200, crop_mode="center", max_bytes=1_500_000)
            print(f"[ok] Phone (cropped + watermarked) -> {dst} ({dst.stat().st_size:,} B)")
        written.append(dst)

    if written:
        sheet = out_dir / "planche_1x1.jpg"
        watermark.build_contact_sheet(written, sheet, cols=3, title="FORZAVICE v2.0 — 1:1 PROMO PACK")
        print(f"[ok] Sheet -> {sheet} ({sheet.stat().st_size:,} B)")
    return written


def _mix_wav_events(duration_s: float, events: Sequence[tuple[float, str, float]], out_wav: Path, master_vol: float = 0.16) -> None:
    """Mix Lumina SFX WAVs onto a mono 44.1 kHz track at exact master volume (default 16%)."""
    n_samples = int(round(duration_s * SR))
    buf = np.zeros(n_samples, dtype=np.float64)
    for t_s, name, gain in events:
        wp = SFX_DIR / f"{name}.wav"
        if not wp.exists():
            continue
        with wave.open(str(wp), "rb") as wf:
            ch = wf.getnchannels()
            data = np.frombuffer(wf.readframes(wf.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
            if ch > 1:
                data = data.reshape(-1, ch).mean(axis=1)
        i0 = int(round(t_s * SR))
        if i0 >= n_samples:
            continue
        m = min(len(data), n_samples - i0)
        buf[i0:i0 + m] += data[:m] * gain * master_vol

    buf = np.clip(buf, -0.98, 0.98)
    pcm = (buf * 32767.0).astype("<i2").tobytes()
    with wave.open(str(out_wav), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm)


def render_promo_video(plates_dir: Path, out_mp4: Path, *, fps: int = 60, duration_s: float = 6.5, size: int = 1080) -> Path:
    """Render the short 1:1 English-only ForzaVICE promo MP4 (< 1.9 MB) with Lumina SFX at 16%."""
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise RuntimeError("ffmpeg not found in PATH — required to encode H.264 MP4.")

    p_drift = _find_plate(plates_dir, ("01_drift", "nano_01", "drift"))
    p_near = _find_plate(plates_dir, ("02_nearmiss", "nano_02", "nearmiss"))
    p_air = _find_plate(plates_dir, ("03_air", "nano_03", "air", "jump"))
    p_speed = _find_plate(plates_dir, ("04_speed", "nano_04", "speed", "coast"))
    available = [p for p in (p_drift, p_near, p_air, p_speed) if p is not None]
    if not available:
        raise FileNotFoundError(f"No in-motion promo plates found in {plates_dir}")

    def load_plate(p: Path | None) -> Image.Image:
        src = p if p is not None else available[0]
        # Slightly oversized so smooth Ken Burns push/drift zoom never exposes borders
        return watermark.smart_crop_square(Image.open(src).convert("RGBA"), out_size=int(size * 1.08), crop_mode="center")

    plates = [load_plate(p_near), load_plate(p_drift), load_plate(p_air), load_plate(p_speed)]

    # Deterministic English-only sequential skill showcase (0.0 -> 6.5 s)
    # (start_s, end_s, icon, label, right_text, mult_str, target_score)
    timeline = [
        (0.18, 1.32, "nearmiss", "NEAR MISS", "350", "x2.0", 2450),
        (1.32, 2.52, "overtake", "GREAT OVERTAKE", "650", "x4.0", 9800),
        (2.52, 3.82, "drift", "ULTIMATE DRIFT", "2 500", "x8.0", 24600),
        (3.82, 5.05, "air", "ULTIMATE AIR", "1 200", "x12.0", 48200),
    ]
    audio_events = [
        (0.18, "nearmiss", 0.95),
        (1.22, "mult_up", 0.95),
        (1.32, "tier2", 0.90),
        (2.42, "skillsong", 1.10),
        (2.52, "tier4", 1.00),
        (3.74, "mult_up", 1.00),
        (3.82, "tier4", 1.00),
        (5.10, "bank", 1.12),
        (5.18, "record", 0.95),
    ]

    total_frames = int(round(duration_s * fps))
    wm_sig = watermark.build_signature_overlay((size, size), position="bottom-left", tagline="", include_icon=False)

    with tempfile.TemporaryDirectory(prefix="forzavice_promo_") as td:
        tmp = Path(td)
        audio_wav = tmp / "sfx_16pct.wav"
        _mix_wav_events(duration_s, audio_events, audio_wav, master_vol=0.16)

        frames_dir = tmp / "frames"
        frames_dir.mkdir()

        for fi in range(total_frames):
            t = fi / float(fps)
            # Pick plate with smooth crossfade between cuts (0..1.32, 1.32..3.82, 3.82..5.05, 5.05..6.5)
            cuts = [(0.0, 1.32, 0), (1.32, 3.82, 1), (3.82, 5.05, 2), (5.05, duration_s + 0.1, 3)]
            plate_idx = 0
            local_u = 0.0
            for c0, c1, idx in cuts:
                if c0 <= t < c1:
                    plate_idx = idx
                    local_u = (t - c0) / max(0.01, c1 - c0)
                    break

            def frame_crop(idx: int, u: float) -> Image.Image:
                im = plates[idx]
                zoom = 1.0 + 0.065 * u
                cw = int(round(im.width / zoom))
                ch = int(round(im.height / zoom))
                x0 = int(round((im.width - cw) * (0.5 + 0.08 * (u - 0.5))))
                y0 = int(round((im.height - ch) * 0.5))
                return im.crop((x0, y0, x0 + cw, y0 + ch)).resize((size, size), Image.Resampling.BILINEAR)

            bg = frame_crop(plate_idx, local_u)
            # 0.18 s crossfade after each cut
            for c_cut, prev_idx in ((1.32, 0), (3.82, 1), (5.05, 2)):
                if c_cut <= t < c_cut + 0.18:
                    mix_a = (t - c_cut) / 0.18
                    prev_bg = frame_crop(prev_idx, 1.0)
                    bg = Image.blend(prev_bg.convert("RGB"), bg.convert("RGB"), mix_a).convert("RGBA")

            if t < 5.08:
                # Climbing score with smooth ease toward active step target
                score = int(round(48200 * (max(0.0, t / 5.05) ** 1.35)))
                active_sk = None
                sk_alpha = 0.0
                sk_dy = 0.0
                sk_sc = 1.0
                mult_lbl = "x1.0"
                badge_sc = 1.0
                for s0, s1, icon, lbl, rtxt, ml, _ in timeline:
                    if s0 <= t < s1:
                        active_sk = (icon, lbl, rtxt)
                        mult_lbl = ml
                        age = t - s0
                        rem = s1 - t
                        # Pop-in (0.14s) + slide-down fade-out (0.18s)
                        if age < 0.14:
                            p = age / 0.14
                            sk_alpha = p
                            sk_sc = 0.92 + 0.11 * math.sin(p * math.pi * 0.8)
                        elif rem < 0.18:
                            p = 1.0 - rem / 0.18
                            sk_alpha = max(0.0, 1.0 - p)
                            sk_dy = 20.0 * p
                        else:
                            sk_alpha = 1.0
                        if age < 0.24:
                            badge_sc = 1.0 + 0.14 * math.sin((age / 0.24) * math.pi)
                        break

                song_sec = (148.0 - (t - 2.42)) if t >= 2.42 else None
                ratio = max(0.18, 0.94 - 0.14 * ((t % 1.25) / 1.25))
                frame = compose_forza_hud(
                    bg,
                    score=score,
                    mult_label=mult_lbl,
                    timer_ratio=ratio,
                    badge_scale=badge_sc,
                    skill=active_sk,
                    skill_alpha=sk_alpha,
                    skill_dy=sk_dy,
                    skill_scale=sk_sc,
                    skill_song_sec=song_sec,
                    heartbeat_t=t,
                    add_watermark=False,
                )
            else:
                age_b = t - 5.08
                b_alpha = min(1.0, age_b / 0.22)
                if t > duration_s - 0.35:
                    b_alpha *= max(0.0, (duration_s - t) / 0.35)
                frame = compose_forza_hud(
                    bg,
                    banked_score=48200,
                    banked_subtitle="SKILL CHAIN BANKED",
                    banked_alpha=b_alpha,
                    skill_song_sec=145.3 - age_b,
                    heartbeat_t=t,
                    add_watermark=False,
                )

            frame.alpha_composite(wm_sig)
            frame.convert("RGB").save(frames_dir / f"f_{fi:04d}.jpg", quality=92)

        # Encode strictly under 1.9 MB (retry higher CRF if needed)
        out_mp4.parent.mkdir(parents=True, exist_ok=True)
        for crf in (23, 26, 29, 32):
            cmd = [
                ffmpeg, "-y",
                "-framerate", str(fps),
                "-i", str(frames_dir / "f_%04d.jpg"),
                "-i", str(audio_wav),
                "-c:v", "libx264",
                "-preset", "medium",
                "-crf", str(crf),
                "-pix_fmt", "yuv420p",
                "-c:a", "aac",
                "-b:a", "128k",
                "-movflags", "+faststart",
                "-shortest",
                str(out_mp4),
            ]
            subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if out_mp4.stat().st_size <= 1_900_000:
                print(f"[ok] Promo video -> {out_mp4} ({out_mp4.stat().st_size:,} B, CRF={crf}, {fps}fps, {duration_s:.1f}s)")
                return out_mp4
        print(f"[warn] Promo video slightly over 1.9 MB: {out_mp4.stat().st_size:,} B")
        return out_mp4


def main() -> None:
    parser = argparse.ArgumentParser(description="ForzaVICE v2.0 1:1 promo still & English video compositor.")
    parser.add_argument("--plates-dir", type=Path, required=True, help="Directory holding 1:1 base plates (01_drift*, 02_nearmiss*, 03_air*, 04_speed*, optional 05/06 phone shots)")
    parser.add_argument("--out-dir", type=Path, default=REPO_ROOT / "promo" / "1x1", help="Output directory")
    parser.add_argument("--stills-only", action="store_true")
    parser.add_argument("--video-only", action="store_true")
    parser.add_argument("--fps", type=int, default=60)
    args = parser.parse_args()

    if not args.video_only:
        render_stills(args.plates_dir, args.out_dir)
    if not args.stills_only:
        render_promo_video(args.plates_dir, args.out_dir / "forzavice_promo_1x1_en.mp4", fps=args.fps)


if __name__ == "__main__":
    main()
