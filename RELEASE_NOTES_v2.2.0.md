# ForzaVICE v2.2.0

---

## English

ForzaVICE v2.2.0 introduces **Police Pursuit Mode** (red & blue flashing HUD with a live `×1.5` multiplier bonus), an **optional native Rust Companion app** for the **monthly Top 100 online leaderboard**, **2-tab Drivers rankings** (*Total Score* & *Best Chain*), and two new VIP drivers (**Amnesia** and **Kushamne**, forever pinned last at `12`).

### Added
- **Police Pursuit Mode (`telemetry.luau`, `scoring.luau`, `ring_canvas.luau`, `hud.luau`)**: while wanted (`GET_PLAYER_WANTED_LEVEL` / `LAW::GET_WANTED_SCORE` polled read-only at 4 Hz), the entire in-game HUD switches from Forza Yellow to a counter-flashing **Red & Blue LED siren strobe** (fixed font sizes, zero stutter, zero extra VRAM) and applies a **`×1.5` multiplier bonus** (up to `×7.5` / `×9.0`, and `×18.0` during Skill Song ×2).
- **2-tab Drivers Leaderboard (Phone & Companion)**: switch between **Total Score** and **Best Chain** directly inside the 3D Horizon phone app and the Companion app.
- **2 new VIP drivers**: **Amnesia** (`1,520,000`) and **Kushamne** (permanently pinned last at `12` — `#101` online so all 100 real Top 100 slots remain open).
- **Optional Native Rust Companion (`ForzaVICE-Companion.exe`, zero WebView)**:
  - Mirrors the Horizon dark theme (`Archivo` fonts & logo embedded).
  - Strictly **opt-in** (disabled by default, 18+ confirmation, GDPR export/rename/delete in 1 click, Windows DPAPI token protection).
  - Monthly seasons with global UTC reset on the 1st at `00:00 UTC` — **all 6 Perks and All-Time records stay intact**.
  - SHA-256 anti-tamper integrity seal (`season_sig`) blocking manual JSON editing, plus installer auto-wiring (`companion-config.json`) and manual path override in Settings.
- **Redesigned website & live pages**: GitHub Pages refreshed with live Top 100 leaderboard, GDPR Privacy Policy, Terms of Use, and a private Contact Form.

### Download & install
- **Installer**: `ForzaVICE-Setup-v2.2.0.exe` (also available as `ForzaVICE-v2.2.0-Installer.zip` — offers optional `ForzaVICE Companion`)
- **Portable pack**: `ForzaVICE.zip` (`< 1 MB`, mod only)
- **Standalone Companion**: `ForzaVICE-Companion.exe` (optional)
- Full guide & live Top 100: https://t12lve.github.io/ForzaVICE/

---

## Français

ForzaVICE v2.2.0 introduit le **Mode Poursuite Police** (HUD gyrophare rouge & bleu avec bonus multiplicateur `×1.5` en direct), une application **Companion en Rust natif (optionnelle)** pour le **Top 100 mensuel en ligne**, un classement **Pilotes à 2 onglets** (*Score total* & *Meilleure chaîne*), et deux nouveaux pilotes VIP (**Amnesia** et **Kushamne**, toujours dernier à `12`).

### Ajouts
- **Mode Poursuite Police (`telemetry.luau`, `scoring.luau`, `ring_canvas.luau`, `hud.luau`)** : dès que vous avez un niveau de recherche (`GET_PLAYER_WANTED_LEVEL` / `LAW::GET_WANTED_SCORE` lu à 4 Hz en lecture seule), tout le HUD bascule du jaune Forza vers un **stroboscope LED Rouge & Bleu en contre-phase** (tailles de police fixes, zéro stutter, zéro VRAM supplémentaire) avec un **multiplicateur `×1.5`** (jusqu'à `×7.5` / `×9.0`, et `×18.0` en Chanson de Prouesse ×2).
- **Classement Pilotes à 2 onglets (Téléphone 3D & Companion)** : basculez entre **Score total** et **Meilleure chaîne** dans l'appli Horizon et dans le Companion.
- **2 nouveaux VIP** : **Amnesia** (`1 520 000`) et **Kushamne** (toujours dernier avec `12` — `#101` en ligne pour préserver les 100 places réelles du Top 100).
- **Application Companion optionnelle en Rust natif (`ForzaVICE-Companion.exe`, zéro WebView)** :
  - Même esthétique Horizon que le téléphone en jeu (polices `Archivo` et logo embarqués).
  - **100 % opt-in** (désactivé par défaut, 18+, export JSON / renommage / suppression RGPD en 1 clic, token chiffré Windows DPAPI).
  - Saisons mensuelles avec reset global le 1er de chaque mois à `00:00 UTC` — **les 6 Atouts et records All-Time restent intacts**.
  - Sceau d'intégrité SHA-256 (`season_sig`) bloquant l'édition manuelle de `forzavice.json`, chemin transmis automatiquement par l'installeur (`companion-config.json`) et modifiable à la main dans Réglages.
- **Site & pages publiques** : nouvelle page GitHub Pages, Top 100 en direct, Politique de confidentialité RGPD, CGU et formulaire de contact confidentiel.

### Téléchargement & installation
- **Installeur** : `ForzaVICE-Setup-v2.2.0.exe` (aussi en `ForzaVICE-v2.2.0-Installer.zip` — propose `ForzaVICE Companion` en option)
- **Pack portable** : `ForzaVICE.zip` (`< 1 Mo`, mod seul)
- **Companion seul** : `ForzaVICE-Companion.exe` (optionnel)
- Guide complet & Top 100 : https://t12lve.github.io/ForzaVICE/fr/
