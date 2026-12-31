FORZAVICE v2.1.2
Forza Horizon-style Skill Chain & Multiplier HUD mod for GTA VI (offline story mode).

WHAT'S NEW IN v2.1.2
- Fixed skill-trigger stutters: strictly fixed font sizes in hud.luau (eliminates mid-gameplay ImGui/DX12 TTF font-atlas rebuilds during pop-in animations).
- RingCanvas optimization: pre-partitioned pixel lists (border-only ~8x lighter, 20 Hz cadence); inner yellow fill repainted only when the urgent blink state changes.

WHAT'S NEW IN v2.1.1
- Fully isolated "Horizon" phone app: dedicated 3-arg custom tile (no Messages stock clone, zero collision with any native phone app) + open input debounce.
- New always-visible VIP rival on the leaderboard: Pink Rabbit (alongside t12lve, Vakco, Sw3tch, Octet).

WHAT'S NEW IN v2.1.0
- Fixed the "Horizon" phone icon / tile: real GTA VI 1.0.2.1 stock IDs (Settings 2768156407 as last resort), dynamic home_apps/unlocked_apps learning, reliable opening via ACTION_OPEN and app_poll.
- New 2-wheel & ATV skills: Wheelie, Stoppie, Backflip, Frontflip, 360° Spin; new plane & helicopter aerial skills: Loop, Vortex, Power Dive (plus Barrel Roll).
- Audio preload: all 20 Lumina SFX WAV cues are warmed at load to remove first-play stutter.

WHAT'S NEW IN v2.0.0
- 10 idiomatic languages (FR, EN, ES, DE, IT, PT, NL, PL, TR, RU), selectable via stepped control in Horizon -> Settings.
- Default toggle key changed from F3 to O (conflict-free), rebindable in-phone: O, U, Y, NUM 7, NUM 8, NUM 9, PAUSE, NONE (gamepad: RB + Down).
- Spoiler-free leaderboard: real GTA VI campaign characters dynamically gated by story chapter (strictly read-only once at boot, zero save writes) + 5 always-visible VIPs: t12lve, Vakco, Sw3tch, Pink Rabbit, Octet.
- 6 demanding Perks (dual AND gate: total banked AND best chain): Cool Head (150k / 25k), Overdrive ×6 (450k / 50k), Slide Master (1M / 85k), Second Chance (2M / 130k), Skill Song ×2 (3.5M / 180k), Vice Legend (6M / 250k).
- Native "Horizon" app drawn directly on the real 3D smartphone screen (690×1206 render target, zero 2D overlay, More App Slots compatible via phone_clone_pool, native bottom-right prompts), always in dark mode (#121317) with subtle animated gradient and animated ForzaVICE logo.
- Lumina SFX (MIT): default volume 16% (7 steps), 7 subtle tactile UI cues toggleable in Settings.
- Authentic Forza Horizon Skill HUD: floating Forza Yellow (#F6DB12) score, skewed multiplier badge (×1.0 to ×5.0 / ×6.0, ×10.0 / ×12.0 during Skill Song ×2), strictly sequential single skill capsule, and heartbeat Skill Song icon.
- Zero physics changes, zero save-file edits, no companion desktop app required.

INSTALL
Recommended (standalone wizard with smart VISE dependency detection):
  Run ForzaVICE-Setup-v2.1.2.exe.
  It auto-detects both your launcher (tequila.exe) and your GTA VI game folder,
  pre-checks only missing VISE dependencies, and leaves existing configs intact.

Portable option:
  1. Close the game.
  2. Double-click Installer.cmd (requires VISE already installed in your Tequila launcher).
     Advanced PowerShell flags:
       installer.ps1 [-Lanceur <folder>] [-Jeu <folder>] [-InstallVise] [-EnableOverlay] [-InstallMnk] [-InstallVfs] [-Retirer]
  3. Launch the game with your launcher's PLAY button.

IN THE GAME
O (or RB + Down)        Toggle ForzaVICE ON/OFF (rebindable in Horizon -> Settings)
Up Arrow (phone)        Open the in-game smartphone -> "Horizon" tile
Q / E (or LB / RB)      Switch tabs inside Horizon
Arrows / Enter          Navigate, step controls, and toggle perks or settings
Backspace (or B)        Close the app and return to the phone home screen

GOOD TO KNOW
- ForzaVICE never writes to your game saves; scores, perks and settings live separately in scripts\.data\forzavice.json.
- Story chapter detection is strictly read-only (zero .sav writes).
- The HUD requires enable_overlay = true in vise.ini (offered automatically by the installer if missing).

REMOVE
Close the game, then double-click Uninstall.cmd (or uninstall ForzaVICE from Windows Settings if installed via Setup).
Uninstalling ForzaVICE never removes VISE or any other mod.

License: GPL-3.0-or-later (LICENSE.txt).
In-handset 3D render-target pattern inspired by Grosskeks (VIPhoneApp).
Lumina SFX (LuminaBench/lumina-sfx) under the MIT License (LICENSE-Lumina-SFX.txt).
Archivo font under SIL OFL (OFL-Archivo.txt).
VISE runtime (https://github.com/letilav0/VISE) under the MIT License.
