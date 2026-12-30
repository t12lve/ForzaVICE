# ForzaVICE v2.1.0

---

## English

ForzaVICE v2.1.0 is a maintenance and content update for the Forza Horizon-style skill chain mod on GTA VI 1.0.2.1 (offline story mode, powered by VISE 1.2+).

### Fixed
- **Horizon phone app (critical)**: `phone_clone_pool.luau` now uses the real GTA VI 1.0.2.1 stock app IDs. The Horizon tile appears correctly in the 3D phone home grid.
- **UIEVENTS event offset**: fixed from `+16` to `+8`, so opening the Horizon app and returning from it are reliable.

### New skills
- **2 wheels & ATV/quads**:
  - *Wheelie* (rear wheel)
  - *Stoppie* (front wheel under braking)
  - *Backflip*
  - *Frontflip*
  - *360° Spin*
- **Aircraft (planes & helicopters)**:
  - *Looping* — 2,000 pts
  - *Barrel Roll* — 2,500 pts
  - *Vortex* — 2,500 pts
  - *Power Dive* — 1,500 pts
- Flying vehicles no longer trigger false *Air* jumps.

### Improved
- **Audio preload (`Juice.preload()`)**: all 20 Lumina WAV cues (16-bit mono PCM, 44.1 kHz) are warmed at mod load to remove stuttering on the first sound.

### Preserved
- Existing HTML/CSS styles, all 10 languages (FR, EN, ES, DE, IT, PT, NL, PL, TR, RU), the 6 perks with strict AND thresholds, the spoiler-free read-only leaderboard, and credits: VISE by letilav0, Grosskeks (VIPhoneApp), Lumina SFX (MIT), Archivo (OFL).

### Download & install
- **Installer**: `ForzaVICE-Setup-v2.1.0.exe` (also available as `ForzaVICE-v2.1.0-Installer.zip`)
- **Portable pack**: `ForzaVICE.zip`
- Close the game, run the installer, then start the game with **PLAY**. Requires VISE 1.2 or newer.
- Full guide: https://t12lve.github.io/ForzaVICE/GUIDE.html

---

## Français

ForzaVICE v2.1.0 est une mise à jour de correctifs et de contenu pour le mod de chaîne de prouesses style Forza Horizon sur GTA VI 1.0.2.1 (solo hors ligne, propulsé par VISE 1.2+).

### Corrigé
- **Application téléphone Horizon (critique)** : `phone_clone_pool.luau` utilise maintenant les vrais IDs d'apps stock GTA VI 1.0.2.1. La tuile Horizon apparaît correctement dans la grille du téléphone 3D.
- **Offset d'événement UIEVENTS** : corrigé de `+16` à `+8`, pour une ouverture de l'application Horizon et un retour fiables.

### Nouvelles prouesses
- **2 roues & ATV/quads** :
  - *Wheelie* (roue arrière)
  - *Stoppie* (roue avant au freinage)
  - *Backflip*
  - *Frontflip*
  - *360° Spin*
- **Aériennes (avions & hélicos)** :
  - *Looping* — 2 000 pts
  - *Barrel Roll / Vrille* — 2 500 pts
  - *Vortex* — 2 500 pts
  - *Piqué vertigineux / Power Dive* — 1 500 pts
- Les véhicules volants ne déclenchent plus de faux sauts *Air*.

### Amélioré
- **Préchargement audio (`Juice.preload()`)** : les 20 WAV Lumina (PCM 16-bit mono, 44,1 kHz) sont amorcés dès le chargement du mod pour éliminer tout stuttering au premier son.

### Préservé
- Les styles HTML/CSS existants, les 10 langues (FR, EN, ES, DE, IT, PT, NL, PL, TR, RU), les 6 atouts à double condition `ET`, le classement sans spoiler en lecture seule, et les crédits : VISE par letilav0, Grosskeks (VIPhoneApp), Lumina SFX (MIT), Archivo (OFL).

### Téléchargement & installation
- **Installeur** : `ForzaVICE-Setup-v2.1.0.exe` (aussi disponible en `ForzaVICE-v2.1.0-Installer.zip`)
- **Pack portable** : `ForzaVICE.zip`
- Fermez le jeu, lancez l'installeur, puis démarrez le jeu avec **JOUER**. VISE 1.2 ou plus récent requis.
- Guide complet : https://t12lve.github.io/ForzaVICE/fr/GUIDE.html
