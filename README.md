# ForzaVICE v2.2.0

Mod **Chaîne de prouesses & HUD multiplicateur** fidèle à *Forza Horizon* pour **GTA VI** (solo hors ligne, via [VISE](https://github.com/letilav0/VISE)).

*[English version → README.en.md](README.en.md)*

## Nouveautés v2.2.0

- **Mode Poursuite Police (HUD gyrophare Rouge & Bleu + Multiplicateur `×1.5`)** : dès que vous avez un niveau de recherche, tout le HUD bascule du jaune Forza vers un **stroboscope LED Rouge/Bleu en contre-phase** (badge multiplicateur, liseré de décompte opposé, score flottant, capsules et bannières — zéro stutter, zéro reconstruction de police) avec un **bonus multiplicateur `×1.5`** (jusqu'à `×7.5` / `×9.0` et `×18.0` en Chanson de Prouesse !).
- **Classement saisonnier Top 100 en ligne (100 % opt-in)** : application optionnelle **`ForzaVICE-Companion.exe`** en **Rust natif** (zéro WebView, design Horizon identique au téléphone en jeu) — reset global mensuel le 1er à `00:00 UTC`, **2 onglets** (*Score total* et *Meilleure chaîne*), **`#101 Kushamne (12)`** toujours dernier sans réduire le Top 100 réel, et sceau d'intégrité SHA-256 anti-édition manuelle.
- **2 nouveaux VIP locaux** : **`Amnesia`** et **`Kushamne`** (toujours dernier avec `12` quoi qu'il arrive).
- **Saisons mensuelles sans perte de progression** : les 6 Atouts et records All-Time restent intacts ; les compteurs mensuels repartent automatiquement à zéro au 1er du mois UTC.
- **Conformité RGPD & contact confidentiel** : opt-in désactivé par défaut (18+), export JSON, renommage et suppression en 1 clic dans le Companion, pages [Confidentialité](https://t12lve.github.io/ForzaVICE/fr/PRIVACY.html), [CGU](https://t12lve.github.io/ForzaVICE/fr/TERMS.html) et [Contact](https://t12lve.github.io/ForzaVICE/fr/contact.html).

## Nouveautés v2.1.2

- **Correctif stutters au déclenchement des prouesses** : tailles de police strictement fixes dans `hud.luau` (supprime les reconstructions d'atlas TTF ImGui/DX12 en plein jeu lors des animations pop-in).
- **Optimisation `RingCanvas`** : pré-partition des pixels au boot — la bordure seule est mise à jour (~8× plus légère, 20 Hz) et le fond jaune n'est repeint qu'au changement d'état clignotant.

## Nouveautés v2.1.1

- **Tuile téléphone Horizon 100 % isolée** : utilisation d'une tuile custom VISE dédiée (3 arguments `app_add`, sans cloner d'appli stock comme Messages), zéro conflit avec les applis natives du téléphone et délai anti-rebond à l'ouverture.
- **Nouveau pilote VIP dans le classement** : **`Pink Rabbit`** rejoint les VIP toujours visibles (**`t12lve`**, **`Vakco`**, **`Sw3tch`**, **`Pink Rabbit`**, **`Octet`**).

## Nouveautés v2.1.0

- **Correctif critique téléphone Horizon** : vrais IDs d'apps stock GTA VI 1.0.2.1 dans `phone_clone_pool.luau` (la tuile Horizon apparaît maintenant correctement dans la grille du téléphone 3D) et correction de l'offset d'événement UIEVENTS (`+8`) pour une ouverture et un retour fiables.
- **Prouesses 2 roues & ATV/quads** : *Wheelie* (roue arrière), *Stoppie* (roue avant au freinage), *Backflip*, *Frontflip*, *360° Spin*.
- **Prouesses aériennes (avions & hélicos)** : *Looping* (`2 000 pts`), *Barrel Roll / Vrille* (`2 500 pts`), *Vortex* (`2 500 pts`), *Piqué vertigineux / Power Dive* (`1 500 pts`). Les véhicules volants ne déclenchent plus de faux sauts *Air*.
- **Préchargement audio (`Juice.preload()`)** : les 20 WAV Lumina (PCM 16-bit mono 44,1 kHz) sont amorcés dès le chargement du mod pour éliminer tout stuttering au premier son.

## Fonctionnalités

- **HUD Prouesses style Forza Horizon** : score flottant jaune Forza (`#F6DB12`), badge multiplicateur incliné (`×1.0 → ×5.0` / `×6.0`, jusqu'à `×10.0` / `×12.0` en *Chanson de Prouesse ×2*) avec liseré de décompte, **une seule capsule de prouesse affichée séquentiellement**, et icône *Chanson de Prouesse* animée en battement de cœur.
- **10 langues idiomatiques** : `FR`, `EN`, `ES`, `DE`, `IT`, `PT`, `NL`, `PL`, `TR`, `RU` — sélectionnables directement via le menu cranté dans **Horizon → Réglages**.
- **10 prouesses de base** : *Dérapage*, *Dérapage au frein à main*, *Frôlement*, *Carambolage*, *Saut*, *Vitesse*, *Aspiration*, *Pilotage propre*, *Dépassement*, *Vrille*.
- **Prouesses 2 roues & ATV/quads (v2.1.0)** : *Wheelie*, *Stoppie*, *Backflip*, *Frontflip*, *360° Spin*.
- **Prouesses aériennes (v2.1.0)** : *Looping* (`2 000 pts`), *Barrel Roll / Vrille* (`2 500 pts`), *Vortex* (`2 500 pts`), *Piqué vertigineux / Power Dive* (`1 500 pts`).
- **6 combos composés** : *Coup de chance*, *Coup de côté*, *Casse-cou*, *Trou de souris*, *Kangourou*, *Burnout*.
- **6 Atouts exigeants (double condition `ET` : total encaissé ET meilleure chaîne)** :
  | Atout | Total encaissé | Meilleure chaîne |
  | --- | ---: | ---: |
  | Sang-froid | `150 000` | `25 000` |
  | Surcharge ×6 | `450 000` | `50 000` |
  | Maître de glisse | `1 000 000` | `85 000` |
  | 2e Chance *(1 crash absorbé / chaîne)* | `2 000 000` | `130 000` |
  | Chanson de Prouesse ×2 | `3 500 000` | `180 000` |
  | Légende de Vice | `6 000 000` | `250 000` |
- **Classement sans spoiler (lecture seule stricte)** : vrais personnages de la campagne GTA VI débloqués dynamiquement selon votre chapitre (lu **une seule fois au démarrage, zéro écriture dans vos sauvegardes**) + 7 pilotes VIP toujours visibles (**`t12lve`**, **`Vakco`**, **`Sw3tch`**, **`Pink Rabbit`**, **`Amnesia`**, **`Octet`**, et **`Kushamne`** toujours dernier à `12`).
- **2 onglets Pilotes + Companion Rust natif optionnel** : bascule *Score total* / *Meilleure chaîne* dans le téléphone Horizon et dans `ForzaVICE-Companion.exe` (Top 100 saisonnier opt-in, zéro modification de la physique, zéro écriture dans vos sauvegardes `.sav` — les scores vivent dans `scripts\.data\forzavice.json`).
  - *Chap. 1* : Lucia Caminos, Jason Duval, Brian Heder, Cal Hampton
  - *Chap. 2* : Dre'Quan Priest, Lori Heder
  - *Chap. 3* : Boobie Ike, Bae-Luxe, Roxy, Raul Bautista
  - *Chap. 4* : Shanese
- **Application native « Horizon » sur le véritable écran 3D du smartphone (`690×1206` render target)** : rendu directement sur la vitre 3D du téléphone (aucun overlay 2D !), compatibilité `More App Slots` via `phone_clone_pool`, **invites de navigation natives en bas à droite**, mode sombre permanent (`#121317`) avec dégradé sombre animé, **logo `ForzaVICE` animé**, 4 onglets (*Résumé*, *Atouts*, *Pilotes*, *Réglages*) et sélecteurs crantés (*menu cranté*) pour la touche du mod, la langue et le volume SFX.
- **Audio Lumina SFX (MIT)** : 13 effets de score + **7 micro-sons tactiles d'interface** (désactivables dans *Réglages*), volume par défaut réglé à **`16 %`** (7 crans : `0 / 8 / 16 / 30 / 50 / 75 / 100 %`).
- **Hors-ligne par défaut, zéro modification de la physique, zéro écriture dans vos sauvegardes `.sav`** (les scores vivent dans `scripts\.data\forzavice.json` ; le Companion en ligne est strictement optionnel et opt-in).

## Installation

### Option 1 — Installeur autonome (recommandé)
1. Fermez le jeu.
2. Lancez **`ForzaVICE-Setup-v2.1.2.exe`** (ou décompressez **`ForzaVICE-v2.1.2-Installer.zip`** depuis la [release v2.1.2](https://github.com/t12lve/ForzaVICE/releases/tag/v2.1.2)).
3. L'installeur détecte automatiquement :
   - le **dossier de votre lanceur** (`tequila.exe`),
   - la **zone d'installation de GTA VI** (`data\ttdb` / `game_scarlett_master.exe`), modifiable si besoin.
4. Sur la page des composants, **les dépendances VISE déjà installées sont décochées automatiquement** ; seules les manquantes sont pré-cochées :
   - `VISE Runtime & Luau` (coché si absent, décoché si déjà installé),
   - `Activer l'overlay HUD VISE (enable_overlay = true)` (patch sécurisé de `vise.ini`, préserve vos réglages),
   - `vise-mnk.asi` & `vise-vfs.asi` (optionnels).
5. Lancez le jeu avec le bouton **JOUER**.

### Option 2 — Pack portable (`ForzaVICE.zip`)
1. Extrayez `ForzaVICE.zip` et fermez le jeu.
2. Double-cliquez sur **`Installer.cmd`** (ou exécutez `installer.ps1` avec PowerShell : `-Lanceur`, `-Jeu`, `-InstallVise`, `-EnableOverlay`, `-InstallMnk`, `-InstallVfs`, `-Retirer`).

## Contrôles en jeu

| Action | Clavier | Manette |
| --- | --- | --- |
| Activer / désactiver ForzaVICE | `O` *(défaut, reconfigurable)* | `RB + Bas` |
| Reconfigurer la touche (*menu cranté*) | `O`, `U`, `Y`, `NUM 7`, `NUM 8`, `NUM 9`, `PAUSE`, `AUCUNE` | *Horizon → Réglages* |
| Ouvrir l'application **Horizon** | Téléphone (`Flèche Haut`) → tuile *Horizon* | Ouvrir le téléphone → *Horizon* |
| Changer d'onglet | `Q` / `E` | `LB` / `RB` |
| Naviguer / régler un cran / valider / fermer | Flèches / `Entrée` / `Retour` | Croix / `A` / `B` |

## Désinstallation

Fermez le jeu puis :
- via Windows (**Applications installées → ForzaVICE**), ou
- via **`Retirer.cmd`** (pack portable).

La désinstallation ne supprime **jamais** VISE, `vise.ini`, `game-dir.txt`, ni vos autres mods.

## Licences & Crédits

- **ForzaVICE** : GPL-3.0-or-later ([`LICENSE`](LICENSE)).
- **Architecture smartphone 3D (render target `690×1206`)** : inspirée de **Grosskeks (`VIPhoneApp`)**.
- **Lumina SFX** (`LuminaBench/lumina-sfx`) : licence MIT (`LICENSE-Lumina-SFX.txt`).
- **Police Archivo** : SIL Open Font License (`OFL-Archivo.txt`).
- **VISE Runtime** : licence MIT — Copyright (c) 2026 letilav0 (`github.com/letilav0/VISE`).
