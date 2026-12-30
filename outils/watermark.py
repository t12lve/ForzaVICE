# SPDX-License-Identifier: GPL-3.0-or-later
"""Automatic 1:1 promo watermark & contact-sheet exporter for ForzaVICE screenshots.

Modeled on D:\\Kiffeur\\outils\\watermark.py with ForzaVICE branding:
  - Single image (1:1 1200x1200 < 1.5 MB JPG):
      python outils/watermark.py shot.png promo/1x1/01_drift.jpg --style both
  - Smart crop focus point (0..1 x,y) or mode:
      python outils/watermark.py shot.png out.jpg --ratio 1:1 --focus 0.5,0.45
  - Preserve aspect ratio (max-width 1600):
      python outils/watermark.py shot.png out.jpg --ratio keep --max-width 1600
  - Batch folder:
      python outils/watermark.py essai/raw promo/1x1 --style both
  - Contact sheet JPG:
      python outils/watermark.py promo/1x1 promo/1x1/planche_1x1.jpg --sheet
"""

from __future__ import annotations

import argparse
import io
import math
import time
from pathlib import Path
from typing import Sequence

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
APP_ICON = REPO_ROOT / "mod" / "forzavice" / "assets" / "icons" / "app_icon.png"
APP_ICON_256 = REPO_ROOT / "marque" / "app_icon_256.png"
WORDMARK_LOGO = REPO_ROOT / "marque" / "wordmark.png"
SEAL_BADGE = REPO_ROOT / "marque" / "badge_nano.png"
FONT_BOLD = REPO_ROOT / "mod" / "forzavice" / "assets" / "fonts" / "Archivo-Bold.ttf"
FONT_SEMI = REPO_ROOT / "mod" / "forzavice" / "assets" / "fonts" / "Archivo-SemiBold.ttf"
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp"}


def _load_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [FONT_BOLD if bold else FONT_SEMI, Path("C:/Windows/Fonts/arialbd.ttf")]
    for c in candidates:
        if c.exists():
            return ImageFont.truetype(str(c), max(8, size))
    return ImageFont.load_default()


def extract_seal_rgba(badge_path: Path, size: int, backing_alpha: int = 165) -> Image.Image:
    """Load the Nano Banana black-background circular emblem/seal and convert to clean centered RGBA."""
    raw = Image.open(badge_path).convert("RGBA")
    gray = np.array(raw.convert("L"))
    # Robust row/col density bbox ignores faint corner artifacts (e.g. tiny JPG sparkle specks)
    min_px = max(6, round(min(raw.size) * 0.012))
    row_ok = np.where((gray > 35).sum(axis=1) >= min_px)[0]
    col_ok = np.where((gray > 35).sum(axis=0) >= min_px)[0]
    if len(row_ok) > 0 and len(col_ok) > 0:
        pad = max(2, round(min(raw.size) * 0.01))
        x0 = max(0, int(col_ok[0]) - pad)
        y0 = max(0, int(row_ok[0]) - pad)
        x1 = min(raw.width, int(col_ok[-1]) + 1 + pad)
        y1 = min(raw.height, int(row_ok[-1]) + 1 + pad)
        raw = raw.crop((x0, y0, x1, y1))

    # Ensure square before resize so circular border stays crisp
    side = max(raw.width, raw.height)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(raw, ((side - raw.width) // 2, (side - raw.height) // 2))
    raw = sq.resize((size, size), Image.Resampling.LANCZOS)

    r, g, b, _ = raw.split()
    max_rgb = ImageChops.lighter(ImageChops.lighter(r, g), b)
    # Keep dark emblem interior opaque inside the outer ring while making exterior transparent
    circ_mask = Image.new("L", (size, size), 0)
    inset = max(1, round(size * 0.018))
    ImageDraw.Draw(circ_mask).ellipse((inset, inset, size - 1 - inset, size - 1 - inset), fill=255)
    circ_mask = circ_mask.filter(ImageFilter.GaussianBlur(radius=max(0.6, size * 0.008)))

    stroke_alpha = max_rgb.point(lambda v: 0 if v < 18 else min(255, round((v - 18) * 1.55)))
    alpha = ImageChops.multiply(stroke_alpha, circ_mask)
    seal = Image.merge("RGBA", (r, g, b, alpha))

    if backing_alpha > 0:
        disc = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        draw = ImageDraw.Draw(disc)
        d_in = max(2, round(size * 0.025))
        draw.ellipse((d_in, d_in, size - 1 - d_in, size - 1 - d_in), fill=(10, 8, 16, backing_alpha))
        disc = disc.filter(ImageFilter.GaussianBlur(radius=max(0.8, size * 0.012)))
        seal = Image.alpha_composite(disc, seal)
    return seal


def _trim_black_borders(im: Image.Image, thresh: int = 8) -> Image.Image:
    """Trim accidental thin black DPI capture borders if present."""
    rgb = np.array(im.convert("RGB"))
    lum = rgb.max(axis=2)
    row_ok = (lum > thresh).mean(axis=1) > 0.04
    col_ok = (lum > thresh).mean(axis=0) > 0.04
    if not row_ok.any() or not col_ok.any():
        return im
    ys = np.where(row_ok)[0]
    xs = np.where(col_ok)[0]
    # Only crop if trimming actually removes thin margins (< 25% per side)
    if ys[0] > 0 or xs[0] > 0 or ys[-1] < im.height - 1 or xs[-1] < im.width - 1:
        y0, y1 = int(ys[0]), int(ys[-1]) + 1
        x0, x1 = int(xs[0]), int(xs[-1]) + 1
        if (y1 - y0) > im.height * 0.55 and (x1 - x0) > im.width * 0.55:
            return im.crop((x0, y0, x1, y1))
    return im


def _saliency_center(im: Image.Image) -> tuple[float, float]:
    """Compute a lightweight visual-energy centroid biased slightly upward for HUD/car framing."""
    small = im.convert("RGB").resize((128, 72), Image.Resampling.BILINEAR)
    arr = np.array(small, dtype=np.float32)
    gx = np.abs(np.diff(arr, axis=1, prepend=arr[:, :1, :])).mean(axis=2)
    gy = np.abs(np.diff(arr, axis=0, prepend=arr[:1, :, :])).mean(axis=2)
    # Saturation highlights vibrant ForzaVICE HUD/cars against neutral tarmac
    cmax = arr.max(axis=2)
    cmin = arr.min(axis=2)
    sat = (cmax - cmin)
    energy = gx + gy + sat * 0.45
    total = float(energy.sum())
    if total < 1e-3:
        return (0.5, 0.48)
    xs = np.linspace(0.0, 1.0, energy.shape[1])[None, :]
    ys = np.linspace(0.0, 1.0, energy.shape[0])[:, None]
    cx = float((energy * xs).sum() / total)
    cy = float((energy * ys).sum() / total)
    # Clamp so smart crop stays safely near the action core
    return (max(0.28, min(0.72, cx)), max(0.25, min(0.70, cy)))


def smart_crop_square(
    im: Image.Image,
    out_size: int = 1200,
    *,
    crop_mode: str = "auto",
    focus: tuple[float, float] | None = None,
) -> Image.Image:
    """Smart-crop an image to a crisp 1:1 square (default 1200x1200)."""
    im = _trim_black_borders(im)
    w, h = im.size
    side = min(w, h)
    if w != h:
        if focus is not None:
            fx, fy = focus
        elif crop_mode == "center":
            fx, fy = (0.5, 0.5)
        elif crop_mode == "top":
            fx, fy = (0.5, 0.0)
        elif crop_mode == "bottom":
            fx, fy = (0.5, 1.0)
        elif crop_mode == "left":
            fx, fy = (0.0, 0.5)
        elif crop_mode == "right":
            fx, fy = (1.0, 0.5)
        else:
            fx, fy = _saliency_center(im)

        x0 = round(w * fx - side / 2.0)
        y0 = round(h * fy - side / 2.0)
        x0 = max(0, min(w - side, x0))
        y0 = max(0, min(h - side, y0))
        im = im.crop((x0, y0, x0 + side, y0 + side))

    if im.width != out_size or im.height != out_size:
        im = im.resize((out_size, out_size), Image.Resampling.LANCZOS)
    return im


def build_signature_overlay(
    canvas_size: tuple[int, int],
    *,
    position: str = "bottom-left",
    tagline: str = "",
    icon_path: Path | None = None,
    wordmark_path: Path = WORDMARK_LOGO,
    include_icon: bool = False,
) -> Image.Image:
    """Render the discreet ForzaVICE wordmark signature with soft drop shadow."""
    w, h = canvas_size
    short = min(w, h)
    wm_h = max(24, round(short * 0.032))
    margin_x = max(20, round(short * 0.030))
    margin_y = max(18, round(short * 0.028))

    icon_im: Image.Image | None = None
    icon_w = icon_h = 0
    gap = max(8, round(wm_h * 0.28))
    if include_icon:
        chosen_icon = icon_path or (APP_ICON_256 if APP_ICON_256.exists() else APP_ICON)
        if chosen_icon is not None and chosen_icon.exists():
            icon_h = round(wm_h * 1.25)
            icon_w = icon_h
            raw_ic = Image.open(chosen_icon).convert("RGBA")
            icon_im = raw_ic.resize((icon_w, icon_h), Image.Resampling.LANCZOS)

    wm_im: Image.Image | None = None
    wm_w = 0
    if wordmark_path.exists():
        raw_wm = Image.open(wordmark_path).convert("RGBA")
        wm_w = max(1, round(raw_wm.width * (wm_h / float(raw_wm.height))))
        wm_im = raw_wm.resize((wm_w, wm_h), Image.Resampling.LANCZOS)

    total_w = (icon_w + (gap if wm_im else 0) + wm_w) if icon_im else wm_w
    block_h = max(icon_h, wm_h)

    if position == "bottom-right":
        x0 = w - margin_x - total_w
        y0 = h - margin_y - block_h
    elif position == "top-left":
        x0 = margin_x
        y0 = margin_y
    elif position == "top-right":
        x0 = w - margin_x - total_w
        y0 = margin_y
    else:
        x0 = margin_x
        y0 = h - margin_y - block_h

    fg = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    tx = x0
    if icon_im is not None:
        fg.alpha_composite(icon_im, (tx, y0 + (block_h - icon_h) // 2))
        tx += icon_w + gap
    if wm_im is not None:
        wm_y = y0 + (block_h - wm_h) // 2 - (round(wm_h * 0.22) if tagline else 0)
        fg.alpha_composite(wm_im, (tx, wm_y))
        if tagline:
            draw = ImageDraw.Draw(fg)
            font_px = max(11, round(wm_h * 0.36))
            font = _load_font(font_px, bold=False)
            lx = float(tx + 2)
            ly = wm_y + wm_h + max(3, round(wm_h * 0.08))
            tracking = max(1.0, font_px * 0.14)
            for ch in tagline.upper():
                draw.text((round(lx), ly), ch, font=font, fill=(244, 244, 248, 224))
                lx += font.getlength(ch) + tracking

    # Subtle ambient drop shadow for readability on bright sky/asphalt
    a = fg.getchannel("A")
    shadow_a = a.point(lambda v: round(v * 0.58))
    black = Image.new("L", (w, h), 0)
    shadow = Image.merge("RGBA", (black, black, black, shadow_a))
    off = max(1, round(wm_h * 0.05))
    shifted = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shifted.alpha_composite(shadow, (off, off))
    shifted = shifted.filter(ImageFilter.GaussianBlur(radius=max(1.6, wm_h * 0.08)))
    return Image.alpha_composite(shifted, fg)


def _save_jpeg_under_cap(im: Image.Image, dst: Path, quality: int, max_bytes: int) -> None:
    rgb = im.convert("RGB")
    q = quality
    while q >= 68:
        buf = io.BytesIO()
        rgb.save(buf, format="JPEG", quality=q, subsampling=0 if q >= 86 else 2, optimize=True)
        data = buf.getvalue()
        if max_bytes <= 0 or len(data) <= max_bytes or q == 68:
            dst.write_bytes(data)
            return
        q -= 4


def watermark_image(
    src_path: str | Path,
    dst_path: str | Path,
    *,
    style: str = "signature",
    position: str = "bottom-left",
    tagline: str = "",
    ratio: str = "1:1",
    size: int = 1200,
    crop_mode: str = "auto",
    focus: tuple[float, float] | None = None,
    max_width: int = 1600,
    quality: int = 92,
    max_bytes: int = 1_500_000,
) -> Path:
    src = Path(src_path)
    dst = Path(dst_path)
    dst.parent.mkdir(parents=True, exist_ok=True)

    im = Image.open(src).convert("RGBA")
    if ratio == "1:1":
        im = smart_crop_square(im, out_size=size, crop_mode=crop_mode, focus=focus)
    elif max_width > 0 and im.width > max_width:
        scale = max_width / float(im.width)
        im = im.resize((max_width, max(1, round(im.height * scale))), Image.Resampling.LANCZOS)

    w, h = im.size
    short = min(w, h)

    if style in ("signature", "both"):
        sig_pos = "bottom-left" if style == "both" else position
        sig_layer = build_signature_overlay((w, h), position=sig_pos, tagline=tagline)
        im = Image.alpha_composite(im, sig_layer)

    if style in ("seal", "both") and SEAL_BADGE.exists():
        seal_size = max(72, round(short * (0.118 if style == "both" else 0.145)))
        seal = extract_seal_rgba(SEAL_BADGE, seal_size)
        margin_x = max(18, round(short * 0.028))
        margin_y = max(16, round(short * 0.026))
        seal_pos = "bottom-right" if style == "both" else position
        if seal_pos == "bottom-left":
            sx, sy = margin_x, h - margin_y - seal_size
        elif seal_pos == "top-left":
            sx, sy = margin_x, margin_y
        elif seal_pos == "top-right":
            sx, sy = w - margin_x - seal_size, margin_y
        else:
            sx, sy = w - margin_x - seal_size, h - margin_y - seal_size
        seal_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        seal_layer.alpha_composite(seal, (sx, sy))
        im = Image.alpha_composite(im, seal_layer)

    if dst.suffix.lower() in (".jpg", ".jpeg"):
        _save_jpeg_under_cap(im, dst, quality=quality, max_bytes=max_bytes)
    else:
        im.save(dst, optimize=True)
    return dst


def build_contact_sheet(
    images: Sequence[Path],
    dst_path: str | Path,
    *,
    cols: int = 3,
    tile_size: int = 560,
    max_bytes: int = 1_900_000,
    title: str = "FORZAVICE — 1:1 PROMO CONTACT SHEET",
) -> Path:
    dst = Path(dst_path)
    dst.parent.mkdir(parents=True, exist_ok=True)
    imgs = [p for p in images if p.is_file() and p.suffix.lower() in IMAGE_EXTS and p.resolve() != dst.resolve()]
    if not imgs:
        raise ValueError("No images found to build contact sheet.")

    cols = max(1, min(cols, len(imgs)))
    rows = math.ceil(len(imgs) / cols)
    pad = 26
    gap = 18
    header_h = 74
    label_h = 34
    cw = pad * 2 + cols * tile_size + (cols - 1) * gap
    ch = pad * 2 + header_h + rows * (tile_size + label_h) + (rows - 1) * gap

    canvas = Image.new("RGBA", (cw, ch), (18, 19, 22, 255))
    draw = ImageDraw.Draw(canvas)
    # Clean Forza Motorsport Yellow top accent bar (zero pink/cyan!)
    draw.rectangle([0, 0, cw, 6], fill=(246, 219, 18, 255))

    title_font = _load_font(30, bold=True)
    lbl_font = _load_font(18, bold=False)
    draw.text((pad, 24), title, font=title_font, fill=(246, 219, 18, 255))

    for i, path in enumerate(imgs):
        r, c = divmod(i, cols)
        x0 = pad + c * (tile_size + gap)
        y0 = pad + header_h + r * (tile_size + label_h + gap)
        tile = smart_crop_square(Image.open(path).convert("RGBA"), out_size=tile_size, crop_mode="center")
        draw.rounded_rectangle([x0 - 1, y0 - 1, x0 + tile_size + 1, y0 + tile_size + 1], radius=6, outline=(52, 54, 62, 255), width=2)
        canvas.alpha_composite(tile, (x0, y0))
        lbl = path.stem
        tw = draw.textlength(lbl, font=lbl_font)
        draw.text((x0 + (tile_size - tw) / 2, y0 + tile_size + 8), lbl, font=lbl_font, fill=(235, 236, 240, 255))

    _save_jpeg_under_cap(canvas, dst, quality=90, max_bytes=max_bytes)
    return dst


def _parse_focus(val: str | None) -> tuple[float, float] | None:
    if not val:
        return None
    parts = [float(p.strip()) for p in val.split(",")]
    if len(parts) != 2:
        raise argparse.ArgumentTypeError("--focus must be 'x,y' in 0..1 (e.g. 0.5,0.45)")
    return (max(0.0, min(1.0, parts[0])), max(0.0, min(1.0, parts[1])))


def process_batch(
    in_dir: Path,
    out_dir: Path,
    *,
    seen: set[tuple[Path, int, int]] | None = None,
    **kwargs,
) -> list[Path]:
    out_files: list[Path] = []
    for item in sorted(in_dir.iterdir()):
        if not item.is_file() or item.suffix.lower() not in IMAGE_EXTS:
            continue
        if item.stem.startswith("planche"):
            continue
        stat = item.stat()
        sig = (item.resolve(), stat.st_mtime_ns, stat.st_size)
        if seen is not None and sig in seen:
            continue
        out_file = out_dir / f"{item.stem}.jpg"
        watermark_image(item, out_file, **kwargs)
        print(f"[ok] {item.name} -> {out_file} ({out_file.stat().st_size:,} B)")
        if seen is not None:
            seen.add(sig)
        out_files.append(out_file)
    return out_files


def main() -> None:
    parser = argparse.ArgumentParser(description="ForzaVICE 1:1 promo watermark & contact-sheet tool.")
    parser.add_argument("input", help="Source image file OR folder of screenshots")
    parser.add_argument("output", help="Destination image file OR output folder")
    parser.add_argument("--style", choices=["signature", "seal", "both"], default="signature", help="Watermark style (default: single clean wordmark)")
    parser.add_argument(
        "--position",
        choices=["bottom-left", "bottom-right", "top-left", "top-right"],
        default="bottom-left",
        help="Corner placement (ignored when --style both)",
    )
    parser.add_argument("--tagline", default="", help="Optional micro-tagline under wordmark")
    parser.add_argument("--ratio", choices=["1:1", "keep"], default="1:1", help="Crop ratio (default 1:1 square)")
    parser.add_argument("--size", type=int, default=1200, help="Square output size for --ratio 1:1 (default 1200)")
    parser.add_argument("--crop-mode", choices=["auto", "center", "top", "bottom", "left", "right"], default="auto")
    parser.add_argument("--focus", type=_parse_focus, default=None, help="Optional normalized focus 'x,y' (e.g. 0.5,0.45)")
    parser.add_argument("--max-width", type=int, default=1600, help="Max width for --ratio keep")
    parser.add_argument("--quality", type=int, default=92, help="Initial JPEG quality (default 92)")
    parser.add_argument("--max-bytes", type=int, default=1_500_000, help="Cap JPEG bytes (default 1.5 MB)")
    parser.add_argument("--sheet", action="store_true", help="Assemble a contact sheet JPG from input folder")
    parser.add_argument("--cols", type=int, default=3, help="Columns for --sheet (default 3)")
    parser.add_argument("--watch", action="store_true", help="Watch input folder for new screenshots")
    parser.add_argument("--interval", type=float, default=2.0, help="Watch poll interval in seconds")
    args = parser.parse_args()

    src = Path(args.input)
    dst = Path(args.output)

    if args.sheet:
        if not src.is_dir():
            raise SystemExit("--sheet expects an input directory of images.")
        imgs = sorted(p for p in src.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXTS and not p.stem.startswith("planche"))
        sheet_out = dst if dst.suffix.lower() in (".jpg", ".jpeg") else (dst / "planche_1x1.jpg")
        build_contact_sheet(imgs, sheet_out, cols=args.cols, max_bytes=max(args.max_bytes, 1_850_000))
        print(f"[ok] Contact sheet ({len(imgs)} images) -> {sheet_out} ({sheet_out.stat().st_size:,} B)")
        return

    wm_kwargs = dict(
        style=args.style,
        position=args.position,
        tagline=args.tagline,
        ratio=args.ratio,
        size=args.size,
        crop_mode=args.crop_mode,
        focus=args.focus,
        max_width=args.max_width,
        quality=args.quality,
        max_bytes=args.max_bytes,
    )

    if src.is_dir():
        seen: set[tuple[Path, int, int]] = set()
        files = process_batch(src, dst, seen=seen, **wm_kwargs)
        print(f"Batch complete: {len(files)} screenshot(s) watermarked in {dst}")
        if args.watch:
            print(f"Watching {src} for new captures (Ctrl+C to stop)...")
            try:
                while True:
                    time.sleep(args.interval)
                    process_batch(src, dst, seen=seen, **wm_kwargs)
            except KeyboardInterrupt:
                print("Stopped watching.")
    else:
        out = watermark_image(src, dst, **wm_kwargs)
        print(f"[ok] Watermarked -> {out} ({out.stat().st_size:,} B)")


if __name__ == "__main__":
    main()
