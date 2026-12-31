# ForzaVICE v2.1.2

---

## English

ForzaVICE v2.1.2 is a performance hotfix that eliminates the stutters previously triggered when skills popped up on screen. Verified smooth in-game on GTA VI `1.0.2.1` (VISE `1.2+`).

### Fixed
- **Skill-trigger stutters (`hud.luau`)**: font sizes are now strictly fixed (`14`, `15`, `23/25`, `34`, `52`) instead of multiplying by animated pop-in scales. This stops ImGui/DX12 from rebuilding the TTF font atlas and stalling the render thread every time a skill capsule, multiplier bounce, or banner appears.
- **Multiplier badge optimization (`ring_canvas.luau`)**: pixels are pre-partitioned at boot so only the ~1,400 perimeter border pixels update during the countdown (~8× lighter than scanning all 10,752 pixels), cadence adjusted to 20 Hz, and the inner yellow fill is repainted only when the urgent blink state changes.

### Download & install
- **Installer**: `ForzaVICE-Setup-v2.1.2.exe` (also available as `ForzaVICE-v2.1.2-Installer.zip`)
- **Portable pack**: `ForzaVICE.zip`
- Close the game, run the installer, then start the game with **PLAY**. Requires VISE 1.2 or newer.
- Full guide: https://t12lve.github.io/ForzaVICE/GUIDE.html

---

## Français

ForzaVICE v2.1.2 est un correctif de performance qui supprime totalement les stutters déclenchés à l'apparition des prouesses à l'écran. Vérifié fluide en jeu sur GTA VI `1.0.2.1` (VISE `1.2+`).

### Corrigé
- **Stutters au déclenchement des prouesses (`hud.luau`)** : les tailles de police sont désormais strictement fixes (`14`, `15`, `23/25`, `34`, `52`) au lieu d'être multipliées par le facteur d'animation pop-in. Cela élimine les reconstructions d'atlas TTF ImGui/DX12 sur le thread de rendu à chaque capsule de prouesse, rebond du multiplicateur ou bannière.
- **Optimisation du badge multiplicateur (`ring_canvas.luau`)** : pré-partition des pixels au boot pour ne mettre à jour que les ~1 400 pixels de la bordure (~8× plus léger que les 10 752 pixels), cadence ajustée à 20 Hz, et fond jaune repeint uniquement quand l'état clignotant d'urgence change.

### Téléchargement & installation
- **Installeur** : `ForzaVICE-Setup-v2.1.2.exe` (aussi disponible en `ForzaVICE-v2.1.2-Installer.zip`)
- **Pack portable** : `ForzaVICE.zip`
- Fermez le jeu, lancez l'installeur, puis démarrez le jeu avec **JOUER**. VISE 1.2 ou plus récent requis.
- Guide complet : https://t12lve.github.io/ForzaVICE/fr/GUIDE.html
