"""Fabrique les images de l'assistant d'installation (installeur/images) pour ForzaVICE.
Palette authentique Forza Motorsport : fond charbon (#121317), jaune Forza (#F6DB12) et blanc pur (#FFFFFF).
Utilise marque/app_icon_256.png, marque/wordmark.png et marque/icon.ico si presents."""
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

R = Path(__file__).resolve().parent.parent
M = R / "marque"
MOD_ICON = R / "mod/forzavice/assets/icons/app_icon.png"
D = R / "installeur/images"
D.mkdir(parents=True, exist_ok=True)

FORZA_YELLOW = (246, 219, 18, 255)
CHARCOAL_BG = (18, 19, 23)


def make_motorsport_bg(w: int, h: int, stripes: bool = True) -> Image.Image:
    im = Image.new("RGBA", (w, h))
    px = im.load()
    for y in range(h):
        t = y / max(1, h - 1)
        # Clean matte motorsport charcoal gradient (#121317 -> #1A1C22)
        base_r = int(CHARCOAL_BG[0] + 10 * t)
        base_g = int(CHARCOAL_BG[1] + 10 * t)
        base_b = int(CHARCOAL_BG[2] + 12 * t)
        for x in range(w):
            # Very subtle warm top-center spotlight (no neon purple/pink)
            dx = (x / max(1, w - 1)) - 0.50
            dy = t - 0.36
            glow = max(0.0, 1.0 - math.hypot(dx * 1.4, dy * 1.15) * 1.25)
            rr = min(255, int(base_r + glow * 14))
            gg = min(255, int(base_g + glow * 14))
            bb = min(255, int(base_b + glow * 12))
            px[x, y] = (rr, gg, bb, 255)
    if stripes:
        # 2x supersampled crisp angled Forza motorsport stripes (#F6DB12 + subtle #FFFFFF)
        sw, sh = w * 2, h * 2
        ov = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
        d = ImageDraw.Draw(ov, "RGBA")
        d.polygon([(0, int(sh * 0.892)), (sw, int(sh * 0.805)), (sw, int(sh * 0.823)), (0, int(sh * 0.910))], fill=(246, 219, 18, 225))
        d.polygon([(0, int(sh * 0.922)), (sw, int(sh * 0.835)), (sw, int(sh * 0.842)), (0, int(sh * 0.929))], fill=(255, 255, 255, 110))
        im.alpha_composite(ov.resize((w, h), Image.LANCZOS))
    return im


def round_icon(im: Image.Image, size: int, radius_frac: float = 0.22) -> Image.Image:
    s4 = size * 4
    src = im.resize((s4, s4), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (s4, s4), 0)
    md = ImageDraw.Draw(mask)
    rad = int(s4 * radius_frac)
    md.rounded_rectangle((0, 0, s4 - 1, s4 - 1), radius=rad, fill=255)
    out = Image.new("RGBA", (s4, s4), (0, 0, 0, 0))
    out.paste(src, (0, 0), mask)
    rd = ImageDraw.Draw(out, "RGBA")
    rd.rounded_rectangle((2, 2, s4 - 3, s4 - 3), radius=rad, outline=(246, 219, 18, 120), width=max(4, s4 // 128))
    return out.resize((size, size), Image.LANCZOS)


def fallback_icon(size: int) -> Image.Image:
    im = Image.new("RGBA", (size, size), (22, 24, 30, 255))
    d = ImageDraw.Draw(im, "RGBA")
    cx, cy = size * 0.5, size * 0.54
    w = max(8, size // 12)
    box = (int(size * 0.18), int(size * 0.20), int(size * 0.82), int(size * 0.84))
    d.arc(box, start=180, end=360, fill=(255, 255, 255, 255), width=w)
    d.arc(box, start=295, end=360, fill=FORZA_YELLOW, width=w)
    d.line([(cx, cy), (cx + size * 0.20, cy - size * 0.20)], fill=FORZA_YELLOW, width=max(6, size // 16))
    return im


def load_icon() -> Image.Image:
    for p in (M / "app_icon_256.png", M / "app_icon.png", MOD_ICON):
        if p.is_file():
            return Image.open(p).convert("RGBA")
    return fallback_icon(256)


def make_wordmark(target_w: int) -> Image.Image:
    wm = M / "wordmark.png"
    if wm.is_file():
        im = Image.open(wm).convert("RGBA")
        h = max(1, round(im.height * target_w / im.width))
        return im.resize((target_w, h), Image.LANCZOS)
    im = Image.new("RGBA", (target_w * 2, 120), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    font = None
    for fp in (
        R / "mod/forzavice/assets/fonts/Archivo-Bold.ttf",
        Path(r"C:\Windows\Fonts\segoeuib.ttf"),
        Path(r"C:\Windows\Fonts\arialbd.ttf"),
    ):
        if fp.is_file():
            try:
                font = ImageFont.truetype(str(fp), 74)
                break
            except Exception:
                pass
    if font is None:
        font = ImageFont.load_default()
    tw = d.textlength("FORZA", font=font)
    vw = d.textlength("VICE", font=font)
    x0 = (im.width - (tw + vw)) / 2
    d.text((x0, 18), "FORZA", font=font, fill=(255, 255, 255, 255))
    d.text((x0 + tw, 18), "VICE", font=font, fill=FORZA_YELLOW)
    h = max(1, round(im.height * target_w / im.width))
    return im.resize((target_w, h), Image.LANCZOS)


def main() -> None:
    icon = load_icon()

    # Side wizard image: 328x628 (@2x) and 164x314 (1x)
    cote = make_motorsport_bg(328, 628, stripes=True)
    ic_big = icon.resize((184, 184), Image.LANCZOS)
    cote.alpha_composite(ic_big, ((cote.width - ic_big.width) // 2, 152))

    wm = make_wordmark(274)
    cote.alpha_composite(wm, ((cote.width - wm.width) // 2, 378))

    # Small header image: 110x116 (@2x) and 55x58 (1x)
    petit = make_motorsport_bg(110, 116, stripes=False)
    ic_sm = icon.resize((92, 92), Image.LANCZOS)
    petit.alpha_composite(ic_sm, ((petit.width - ic_sm.width) // 2, (petit.height - ic_sm.height) // 2))

    for nom, im in (("cote", cote), ("petit", petit)):
        rgb = im.convert("RGB")
        rgb.save(D / f"{nom}@2x.bmp")
        rgb.resize((rgb.width // 2, rgb.height // 2), Image.LANCZOS).save(D / f"{nom}.bmp")

    ico_out = D / "ForzaVICE.ico"
    brand_ico = M / "icon.ico"
    if brand_ico.is_file():
        ico_out.write_bytes(brand_ico.read_bytes())
    else:
        icon.save(ico_out, format="ICO", sizes=[(256, 256), (128, 128), (64, 64), (48, 48), (32, 32), (16, 16)])

    print(f"ok {D}")


if __name__ == "__main__":
    main()
