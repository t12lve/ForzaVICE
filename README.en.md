# ForzaVICE v2.1.2

Authentic **Forza Horizon-style Skill Chain & Multiplier HUD** mod for **GTA VI** (offline story mode, powered by [VISE](https://github.com/letilav0/VISE)).

*[Version française → README.md](README.md)*

## What's New in v2.1.2

- **Fixed skill-trigger stutters**: strictly fixed font sizes in `hud.luau` (eliminates mid-gameplay ImGui/DX12 TTF font-atlas rebuilds during pop-in animations).
- **`RingCanvas` optimization**: pre-partitioned pixel lists at boot — border-only updates (~8× lighter, 20 Hz cadence) and inner yellow fill repainted only when the urgent blink state changes.

## What's New in v2.1.1

- **Fully isolated Horizon phone tile**: uses a dedicated 3-arg VISE custom tile (`app_add`, no stock app cloning such as Messages), zero collision with any native phone app, plus open input debounce.
- **New VIP leaderboard rival**: **`Pink Rabbit`** joins the always-visible VIP drivers (**`t12lve`**, **`Vakco`**, **`Sw3tch`**, **`Pink Rabbit`**, **`Octet`**).

## What's New in v2.1.0

- **Horizon phone critical fix**: real GTA VI 1.0.2.1 stock app IDs in `phone_clone_pool.luau` (the Horizon tile now shows correctly in the 3D phone home grid) and UIEVENTS event offset fix (`+8`) for reliable open and back.
- **2-wheel & ATV/quad skills**: *Wheelie* (rear wheel), *Stoppie* (front wheel under braking), *Backflip*, *Frontflip*, *360° Spin*.
- **Aerial skills (planes & helicopters)**: *Looping* (`2,000 pts`), *Barrel Roll* (`2,500 pts`), *Vortex* (`2,500 pts`), *Power Dive* (`1,500 pts`). Flying vehicles no longer trigger false *Air* jumps.
- **Audio preload (`Juice.preload()`)**: all 20 Lumina WAV cues (16-bit mono PCM 44.1 kHz) are warmed at mod load to remove first-sound stuttering.

## Features

- **Authentic Forza Horizon Skill HUD**: floating Forza Yellow (`#F6DB12`) score, skewed multiplier badge (`×1.0 → ×5.0` / `×6.0`, up to `×10.0` / `×12.0` during *Skill Song ×2*) with draining countdown edge, **strictly sequential single skill capsule**, and heartbeat *Skill Song* emblem.
- **10 idiomatic languages**: `FR`, `EN`, `ES`, `DE`, `IT`, `PT`, `NL`, `PL`, `TR`, `RU` — selectable via stepped selector in **Horizon → Settings**.
- **10 core skills**: *Drift*, *E-Drift*, *Near Miss*, *Wreckage*, *Air*, *Speed*, *Drafting*, *Clean Racing*, *Overtake*, *Barrel Roll*.
- **2-wheel & ATV/quad skills (v2.1.0)**: *Wheelie*, *Stoppie*, *Backflip*, *Frontflip*, *360° Spin*.
- **Aerial skills (v2.1.0)**: *Looping* (`2,000 pts`), *Barrel Roll* (`2,500 pts`), *Vortex* (`2,500 pts`), *Power Dive* (`1,500 pts`).
- **6 compound combos**: *Lucky Escape*, *Sideswipe*, *Daredevil*, *Threading the Needle*, *Kangaroo*, *Burnout*.
- **6 demanding Perks (strict `AND` gate: total banked AND best chain required)**:
  | Perk | Total banked | Best chain |
  | --- | ---: | ---: |
  | Cool Head | `150,000` | `25,000` |
  | Overdrive ×6 | `450,000` | `50,000` |
  | Slide Master | `1,000,000` | `85,000` |
  | Second Chance *(absorbs 1 crash / chain)* | `2,000,000` | `130,000` |
  | Skill Song ×2 | `3,500,000` | `180,000` |
  | Vice Legend | `6,000,000` | `250,000` |
- **Spoiler-free leaderboard (strictly read-only)**: real GTA VI campaign characters dynamically unlocked by chapter (read **once at boot, zero save writes**) plus 5 always-visible VIP drivers (**`t12lve`**, **`Vakco`**, **`Sw3tch`**, **`Pink Rabbit`**, **`Octet`**).
  - *Ch. 1*: Lucia Caminos, Jason Duval, Brian Heder, Cal Hampton
  - *Ch. 2*: Dre'Quan Priest, Lori Heder
  - *Ch. 3*: Boobie Ike, Bae-Luxe, Roxy, Raul Bautista
  - *Ch. 4*: Shanese
- **Native "Horizon" app rendered on the real 3D handset screen (`690×1206` render target)**: drawn directly onto the 3D phone glass (no 2D overlay!), `More App Slots`-compatible via `phone_clone_pool`, **native bottom-right navigation prompts**, permanent dark mode (`#121317`) with subtle animated dark gradient, **animated `ForzaVICE` logo**, 4 tabs (*Overview*, *Perks*, *Drivers*, *Settings*), and stepped (*menu cranté*) controls for toggle key, language, and SFX volume.
- **Lumina SFX (MIT)**: 13 scoring cues + **7 subtle tactile UI cues** (toggleable in *Settings*), default volume **`16%`** (7 steps: `0 / 8 / 16 / 30 / 50 / 75 / 100%`).
- **No companion desktop app, zero physics edits, zero save-file edits** (scores live separately in `scripts\.data\forzavice.json`).

## Installation

### Option 1 — Standalone Installer (Recommended)
1. Close the game.
2. Run **`ForzaVICE-Setup-v2.1.2.exe`** (or extract **`ForzaVICE-v2.1.2-Installer.zip`** from the [v2.1.2 release](https://github.com/t12lve/ForzaVICE/releases/tag/v2.1.2)).
3. The wizard auto-detects both:
   - your **launcher folder** (`tequila.exe`),
   - your **GTA VI game installation folder** (`data\ttdb` / `game_scarlett_master.exe`), editable if needed.
4. On the components page, **already-installed VISE dependencies are unchecked automatically**; only missing required ones are pre-checked:
   - `VISE Runtime & Luau` (checked if missing, unchecked if present),
   - `Enable VISE HUD Overlay (enable_overlay = true)` (safely patches `vise.ini`, preserving other keys),
   - `vise-mnk.asi` & `vise-vfs.asi` (optional).
5. Start the game with the **PLAY** button.

### Option 2 — Portable Pack (`ForzaVICE.zip`)
1. Extract `ForzaVICE.zip` and close the game.
2. Double-click **`Installer.cmd`** (or invoke `installer.ps1` directly: `-Lanceur`, `-Jeu`, `-InstallVise`, `-EnableOverlay`, `-InstallMnk`, `-InstallVfs`, `-Retirer`).

## In-Game Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Toggle ForzaVICE ON/OFF | `O` *(default, rebindable)* | `RB + Down` |
| Rebind toggle key (stepped) | `O`, `U`, `Y`, `NUM 7`, `NUM 8`, `NUM 9`, `PAUSE`, `NONE` | *Horizon → Settings* |
| Open **Horizon** phone app | Phone (`Up Arrow`) → *Horizon* tile | Open phone → *Horizon* |
| Switch tabs | `Q` / `E` | `LB` / `RB` |
| Navigate / step / select / back | Arrows / `Enter` / `Backspace` | D-Pad / `A` / `B` |

## Uninstallation

Close the game, then either:
- uninstall **ForzaVICE** from Windows **Installed Apps**, or
- run **`Uninstall.cmd`** (portable pack).

Uninstalling ForzaVICE **never** removes VISE, `vise.ini`, `game-dir.txt`, or any other mod.

## Licenses & Credits

- **ForzaVICE**: GPL-3.0-or-later ([`LICENSE`](LICENSE)).
- **In-handset 3D render-target pattern (`690×1206`)**: inspired by **Grosskeks (`VIPhoneApp`)**.
- **Lumina SFX** (`LuminaBench/lumina-sfx`): MIT License (`LICENSE-Lumina-SFX.txt`).
- **Archivo font**: SIL Open Font License (`OFL-Archivo.txt`).
- **VISE Runtime**: MIT License — Copyright (c) 2026 letilav0 (`github.com/letilav0/VISE`).
