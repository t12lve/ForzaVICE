# ForzaVICE v2.1.1

---

## English

ForzaVICE v2.1.1 fixes the Horizon phone app isolation bug on GTA VI 1.0.2.1 (offline story mode, powered by VISE 1.2+) and adds a new VIP driver to the dynamic leaderboard.

### Fixed
- **Isolated Horizon phone tile**: `app_phone.luau` now registers a dedicated 3-argument VISE custom tile (`vise.gameui.phone.app_add(name, label, icon_key)`) instead of cloning stock Messages (`3729526791`). Opening Messages (or any other native phone app) never opens ForzaVICE, and opening Horizon never launches Messages behind it.
- **Open input debounce**: added a 4-tick guard on app open so pressing `Enter` / `A` on the Horizon tile cannot accidentally toggle row 1.

### Added
- **New VIP leaderboard driver**: **Pink Rabbit** joins the always-visible VIP rivals alongside **t12lve**, **Vakco**, **Sw3tch**, and **Octet** (17 total leaderboard slots with chapter-gated GTA VI story characters).

### Included from v2.1.0
- 2-wheel & ATV skills (*Wheelie*, *Stoppie*, *Backflip*, *Frontflip*, *360° Spin*).
- Aircraft aerobatics (*Looping*, *Barrel Roll*, *Vortex*, *Power Dive*; flying vehicles skip ground-jump *Air*).
- `Juice.preload()` audio warmup for all 20 Lumina WAV cues.

### Download & install
- **Installer**: `ForzaVICE-Setup-v2.1.1.exe` (also available as `ForzaVICE-v2.1.1-Installer.zip`)
- **Portable pack**: `ForzaVICE.zip`
- Close the game, run the installer, then start the game with **PLAY**. Requires VISE 1.2 or newer.
- Full guide: https://t12lve.github.io/ForzaVICE/GUIDE.html

---

## Français

ForzaVICE v2.1.1 corrige définitivement l'isolation de l'application téléphone Horizon sur GTA VI 1.0.2.1 (solo hors ligne, propulsé par VISE 1.2+) et ajoute un nouveau pilote VIP au classement dynamique.

### Corrigé
- **Tuile téléphone Horizon 100 % isolée** : `app_phone.luau` enregistre désormais une tuile custom VISE dédiée à 3 arguments (`vise.gameui.phone.app_add(name, label, icon_key)`) au lieu de cloner l'appli stock Messages (`3729526791`). Ouvrir Messages (ou toute autre appli native du téléphone) n'ouvre plus jamais ForzaVICE, et ouvrir Horizon ne lance plus Messages en arrière-plan.
- **Anti-rebond à l'ouverture** : garde de 4 ticks à l'ouverture d'Horizon pour éviter que la touche `Entrée` / `A` n'active la 1re ligne par erreur.

### Ajouté
- **Nouveau pilote VIP dans le classement** : **Pink Rabbit** rejoint les VIP toujours visibles aux côtés de **t12lve**, **Vakco**, **Sw3tch** et **Octet** (17 pilotes au total avec les personnages de la campagne GTA VI débloqués par chapitre).

### Inclus depuis la v2.1.0
- Prouesses 2 roues & ATV (*Wheelie*, *Stoppie*, *Backflip*, *Frontflip*, *360° Spin*).
- Prouesses aériennes avions & hélicos (*Looping*, *Vrille / Barrel Roll*, *Vortex*, *Piqué vertigineux / Power Dive* ; plus de faux sauts *Air* en vol).
- Préchargement audio `Juice.preload()` des 20 sons WAV Lumina.

### Téléchargement & installation
- **Installeur** : `ForzaVICE-Setup-v2.1.1.exe` (aussi disponible en `ForzaVICE-v2.1.1-Installer.zip`)
- **Pack portable** : `ForzaVICE.zip`
- Fermez le jeu, lancez l'installeur, puis démarrez le jeu avec **JOUER**. VISE 1.2 ou plus récent requis.
- Guide complet : https://t12lve.github.io/ForzaVICE/fr/GUIDE.html
