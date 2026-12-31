"""Empaquete ForzaVICE v2.1.2 dans dist/ :
  - dist/ForzaVICE.zip              (pack mod portable < 1,95 Mo, SANS binaires VISE)
  - dist/ForzaVICE-Setup-v<V>.exe   (installeur Inno Setup 6 autonome avec deps VISE propres)
  - dist/ForzaVICE-v<V>-Installer.zip (pour les hebergeurs)
  - dist/SHA256SUMS.txt

Usage:
  python outils/empaqueter.py [--dry-run] [--version 2.1.2] [--vise-dir <chemin>]
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_VERSION = "2.2.0"
DEFAULT_VISE_DIR = Path(os.environ.get("VISE_RUNTIME_DIR", r"D:\Kiffeur\runtime\native"))
ISCC_FALLBACK = Path(r"C:\Users\t12lve\AppData\Local\Programs\Inno Setup 6\ISCC.exe")

# Strict MIT-only VISE runtime allowlist (NEVER bundles third-party mods, logs, or game files!)
VISE_ROOT_FILES = (
    "xinput1_4.dll",
    "vise_core.dll",
    "ViceHook.dll",
    "ViceHook.ini",
    "vise-bundle.json",
)
VISE_PLUGINS = (
    "vise-luau.asi",
    "vise-mnk.asi",
    "vise-vfs.asi",
)
VISE_PROFILES = (
    "1.0.2.1.json",
    "natives.1.0.2.1.json",
)
FORBIDDEN_MARKERS = ("kiffeurs", "shuttersix", "nativequit", "kiffeurs_feet")
PORTABLE_ZIP_LIMIT = 1_950_000  # 2 MiB Antigravity proxy safety ceiling
REQUIRED_V2_ASSETS = (
    "assets/icons/forzavice_logo.png",
    "assets/icons/skillsong_fh.png",
    "assets/icons/app_icon.png",
    "assets/icons/phone_px.png",
    "assets/icons/phone_grad.png",
    "assets/icons/phone_glyphs.png",
    "assets/sfx/LICENSE-Lumina-SFX.txt",
    "scripts/lib/phone_glyphs.luau",
    "scripts/lib/phone_clone_pool.luau",
)


def stage_clean_vise(vise_dir: Path, dst: Path) -> int:
    if not vise_dir.is_dir():
        raise FileNotFoundError(f"VISE runtime directory not found: {vise_dir}")
    if dst.exists():
        shutil.rmtree(dst)
    dst.mkdir(parents=True, exist_ok=True)
    count = 0

    for name in VISE_ROOT_FILES:
        src = vise_dir / name
        if not src.is_file():
            raise FileNotFoundError(f"Missing VISE root file: {src}")
        shutil.copy2(src, dst / name)
        count += 1

    plugins_dst = dst / "plugins"
    plugins_dst.mkdir(parents=True, exist_ok=True)
    for name in VISE_PLUGINS:
        src = vise_dir / "plugins" / name
        if not src.is_file():
            raise FileNotFoundError(f"Missing VISE plugin: {src}")
        shutil.copy2(src, plugins_dst / name)
        count += 1

    profiles_dst = dst / "profiles"
    profiles_dst.mkdir(parents=True, exist_ok=True)
    for name in VISE_PROFILES:
        src = vise_dir / "profiles" / name
        if not src.is_file():
            raise FileNotFoundError(f"Missing VISE profile: {src}")
        shutil.copy2(src, profiles_dst / name)
        count += 1

    lib_src = vise_dir / "scripts" / "lib"
    lib_dst = dst / "scripts" / "lib"
    lib_dst.mkdir(parents=True, exist_ok=True)
    for f in sorted(lib_src.iterdir()):
        if not f.is_file():
            continue
        if f.suffix.lower() not in (".luau", ".png"):
            continue
        low = f.name.lower()
        if any(m in low for m in FORBIDDEN_MARKERS):
            raise RuntimeError(f"Forbidden file detected in VISE scripts/lib: {f.name}")
        shutil.copy2(f, lib_dst / f.name)
        count += 1

    for f in dst.rglob("*"):
        if f.is_file():
            low = str(f.relative_to(dst)).lower()
            if any(m in low for m in FORBIDDEN_MARKERS):
                raise RuntimeError(f"Forbidden third-party file staged: {low}")

    return count


def make_zip(src_dir: Path, zip_path: Path, root_name: str) -> int:
    if zip_path.exists():
        zip_path.unlink()
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for f in sorted(src_dir.rglob("*")):
            if f.is_file():
                arc = Path(root_name) / f.relative_to(src_dir)
                zf.write(f, arc.as_posix())
    return zip_path.stat().st_size


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def check_v2_assets(mod_dir: Path, dry_run: bool) -> None:
    missing = [rel for rel in REQUIRED_V2_ASSETS if not (mod_dir / rel).is_file()]
    if missing:
        msg = f"Missing v2.0 assets in {mod_dir}: {missing}"
        if dry_run:
            print(f"[dry-run] WARNING: {msg}")
        else:
            raise FileNotFoundError(msg)


def print_zip_breakdown(zip_path: Path) -> None:
    buckets: dict[str, int] = {}
    with zipfile.ZipFile(zip_path) as zf:
        for info in zf.infolist():
            parts = info.filename.split("/")
            key = "/".join(parts[:4]) if len(parts) > 4 else "/".join(parts[:-1]) or "root"
            buckets[key] = buckets.get(key, 0) + info.compress_size
    for k, v in sorted(buckets.items(), key=lambda kv: -kv[1])[:8]:
        print(f"    {k}: {v:,} B compressed")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true", help="Stage deps & images without requiring ISCC/mod completion")
    ap.add_argument("--version", default=DEFAULT_VERSION, help="Release version string (default: 2.1.2)")
    ap.add_argument("--vise-dir", type=Path, default=DEFAULT_VISE_DIR)
    args = ap.parse_args()

    mod_dir = ROOT / "mod" / "forzavice"
    manifest = mod_dir / "vise.mod.json"
    version = args.version
    if manifest.is_file():
        m_ver = json.loads(manifest.read_text(encoding="utf-8")).get("version")
        if m_ver and m_ver != version:
            print(f"[info] vise.mod.json version={m_ver}, packaging release version={version}")
    elif not args.dry_run:
        raise FileNotFoundError(f"Missing mod manifest: {manifest}")

    # 1. Generate installer BMPs & icon
    subprocess.run([sys.executable, str(ROOT / "outils" / "images_installeur.py")], check=True)

    # 2. Stage clean MIT VISE deps into installeur/_deps_vise
    deps_dir = ROOT / "installeur" / "_deps_vise"
    n_deps = stage_clean_vise(args.vise_dir, deps_dir)
    deps_bytes = sum(f.stat().st_size for f in deps_dir.rglob("*") if f.is_file())
    print(f"Staged {n_deps} clean VISE files ({deps_bytes / (1024 * 1024):.2f} MB) -> {deps_dir}")

    if args.dry_run and not manifest.is_file():
        print("[dry-run] Done (mod package not yet present).")
        return

    # 3. Verify mandatory v2.0 assets (animated logo, skillsong_fh, app_icon, Lumina MIT license)
    check_v2_assets(mod_dir, args.dry_run)

    # 4. Stage portable dist/ForzaVICE (NO VISE binaries inside -> stays strictly < 1,950,000 B)
    dist_root = ROOT / "dist"
    stage_dir = dist_root / "ForzaVICE"
    if stage_dir.exists():
        shutil.rmtree(stage_dir)
    shutil.copytree(ROOT / "paquet", stage_dir)
    shutil.copytree(
        mod_dir,
        stage_dir / "mod" / "forzavice",
        ignore=shutil.ignore_patterns("tests", "__pycache__", "*.pyc", "*.bak", "skillsong.png"),
    )
    shutil.copy2(ROOT / "LICENSE", stage_dir / "LICENSE.txt")
    shutil.copy2(ROOT / "README.md", stage_dir / "README.md")
    shutil.copy2(ROOT / "README.en.md", stage_dir / "README.en.md")
    ofl = mod_dir / "assets" / "fonts" / "OFL-Archivo.txt"
    if ofl.is_file():
        shutil.copy2(ofl, stage_dir / "OFL-Archivo.txt")
    lumina_lic = mod_dir / "assets" / "sfx" / "LICENSE-Lumina-SFX.txt"
    if lumina_lic.is_file():
        shutil.copy2(lumina_lic, stage_dir / "LICENSE-Lumina-SFX.txt")

    portable_zip = dist_root / "ForzaVICE.zip"
    pz_size = make_zip(stage_dir, portable_zip, "ForzaVICE")
    print(f"Built {portable_zip} ({pz_size:,} bytes / ceiling {PORTABLE_ZIP_LIMIT:,} bytes)")
    print_zip_breakdown(portable_zip)
    if pz_size > PORTABLE_ZIP_LIMIT:
        raise RuntimeError(f"Portable ZIP exceeds 1,950,000 B safety ceiling: {pz_size:,} bytes")

    if args.dry_run:
        print("[dry-run] Skipping Inno Setup compilation.")
        return

    # 5. Compile Inno Setup 6 standalone installer
    iscc = shutil.which("ISCC") or str(ISCC_FALLBACK)
    if not Path(iscc).is_file():
        raise FileNotFoundError(f"ISCC.exe not found: {iscc}")
    iss_path = ROOT / "installeur" / "ForzaVICE.iss"
    subprocess.run([iscc, "/Qp", f"/DVersion={version}", str(iss_path)], check=True)

    setup_name = f"ForzaVICE-Setup-v{version}.exe"
    setup_path = dist_root / setup_name
    if not setup_path.is_file():
        raise FileNotFoundError(f"Expected installer not produced: {setup_path}")

    # 6. Build host-ready installer ZIP
    inst_zip_name = f"ForzaVICE-v{version}-Installer.zip"
    inst_zip_path = dist_root / inst_zip_name
    with zipfile.ZipFile(inst_zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        zf.write(setup_path, setup_name)
        for extra in ("LISEZMOI.txt", "README.txt", "LICENSE.txt", "LICENSE-Lumina-SFX.txt"):
            ep = stage_dir / extra
            if ep.is_file():
                zf.write(ep, extra)

    # 7. Copy standalone Companion binary (optional) and write SHA256SUMS.txt
    comp_src = ROOT / "companion" / "target" / "release" / "ForzaVICE-Companion.exe"
    targets = [setup_name, inst_zip_name, "ForzaVICE.zip"]
    if comp_src.is_file():
        comp_dst = dist_root / "ForzaVICE-Companion.exe"
        shutil.copy2(comp_src, comp_dst)
        targets.append("ForzaVICE-Companion.exe")
    lines = []
    for n in targets:
        p = dist_root / n
        digest = sha256_file(p)
        lines.append(f"{digest}  {n}")
        print(f"  {n}: {p.stat().st_size:,} bytes  sha256={digest}")
    sums_path = dist_root / "SHA256SUMS.txt"
    sums_path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"Wrote {sums_path}")


if __name__ == "__main__":
    main()
