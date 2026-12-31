# Third-party notices

ForzaVICE itself is GPL-3.0-or-later (see `LICENSE`). It builds on, and its installer redistributes, the following.

| Component | Author | License | Use |
| --- | --- | --- | --- |
| VISE runtime (`vise_core.dll`, `vise-luau.asi`, `vise-mnk.asi`, `vise-vfs.asi`, ViceHook, Luau libs) | letilav0 (https://github.com/letilav0/VISE) | MIT | Scripting runtime, bundled in the installer only (never in `ForzaVICE.zip`) |
| VIPhoneApp | Grosskeks | n/a (design credit) | The in-handset render-target approach for phone apps. ForzaVICE contains clean-room code, no copied source |
| Lumina SFX | LuminaBench (https://github.com/LuminaBench/lumina-sfx) | MIT (code), Lumina Open Game Audio License (recipes) | Procedural UI and scoring sounds. Notice in `mod/forzavice/assets/sfx/LICENSE-Lumina-SFX.txt` |
| Archivo | Omnibus-Type | SIL OFL 1.1 | HUD and Companion font. Notice in `mod/forzavice/assets/fonts/OFL-Archivo.txt` |
| Rust Companion crates (`eframe`, `egui`, `ureq`, `rustls`, `image`, `serde`, `chrono`, `sysinfo`, `directories`, `open`, `windows-sys`) | Respective Rust crate authors | MIT / Apache-2.0 / ISC | Optional native Windows Companion (`ForzaVICE-Companion.exe`, zero WebView) |

ForzaVICE is a fan project, not affiliated with or endorsed by Rockstar Games, Take-Two Interactive or Playground Games. "Forza Horizon" is a trademark of Microsoft.
