# Open Vice

Arbre de fusion de la famille VIctory (couche de compatibilité qui fait tourner la version Xbox Series
du jeu sur PC, à partir de la copie du joueur), réglé pour **une RTX 4080 Laptop 12 Go**
(i9-12900HX, 64 Go de RAM, Windows 11). Licence GPL-3.0-or-later, comme la base.

**Ce dépôt ne contient aucune donnée du jeu.** Le joueur fournit sa copie.

> Succède à la branche `open-vice-fx` (l'ancien Open Vice, bâti sur fxceless/victory-gta6), conservée telle quelle.
> Cette branche est un arbre distinct : base `VIctory-NVIDIA`, sources fusionnées une à une.

## Base

`trustno1-coder/VIctory-NVIDIA` au commit `41adb551` (2026-11-29), branche `base`.

## Règles (reprises de l'ancien Open-Vice)

- Aucune donnée du jeu dans le dépôt : ni shaders (désassemblage compris), ni textures, ni audio, ni
  captures, ni journaux qui les citent. Les listes de hashs de shaders restent hors dépôt.
- Aucune clé, aucun déchiffrement, aucun contournement de protection.
- Rien en ligne côté jeu. Les seuls téléchargements permis sont ceux des scripts officiels de la base
  (NVIDIA Streamline, Agility SDK de Microsoft, FidelityFX d'AMD), contrôlés par hash et signature.
- Chaque commit repris nomme sa source et son auteur (`cherry-pick -x` ou mention explicite).

## Branches

| Branche | Rôle |
|---|---|
| `base` | VIctory-NVIDIA `41adb551`, intacte |
| `merge/01-fox` | + 19 commits de `foxhelperfriend/VIctory-Fox` (vitesse CPU, barrières D3D12, textures) |
| `merge/02-tree-fix` | + correctif des arbres qui clignotent |
| `openvice` | branche d'intégration (reçoit tout) |

## Ce qui a été repris

| Source | Quoi | Interrupteur |
|---|---|---|
| `PastiiJay/klbf-lab` `0873f226`, d'après `trustno1-coder/VIctory-NVIDIA` `96fc904` (exotiquee) | budget d'indirect des listes à 2^30 : arbres et plantes qui clignotent | `VICTORY_TREE_FIX=1` (sans lui : 2^27, comme la base) |
| `foxhelperfriend/VIctory-Fox` (19 commits) | balayages de textures, barrières D3D12 illégales, bitmap d'atterrissage sans verrou, mémo de pages, décodage BCPack AVX-512 (détecté à l'exécution), plans near/far du DLSS | voir chaque commit |

**Écartés volontairement** : 2 commits « ci » de VIctory-Fox qui désactivent des tests existants et son
commit « Revert » (raison inconnue) ; `KLBF_FACE_FIX` (défaut propre à AMD sous Proton) ; le chargeur
automatique de DLL (`load_mods`) et le mod MFG Unlocker (code tiers non signé) ; `cdacce26` de foxhound
(barrière d'aliasing réservée aux textures de pool) : la base a déjà l'équivalent (`pool::is_pooled`,
utilisé dans `host.rs` avant la barrière).

## Lanceur

`scripts/play-openvice.ps1` : le lanceur de la base (`play-foxhound.ps1`) avec trois réglages posés par
Open Vice (`VICTORY_TEXTURE_NO_WAIT=0`, `VICTORY_CARD_STEPS=1`, `VICTORY_TREE_FIX=1`). Chacun est justifié
dans l'en-tête du script ; ce sont des rapports d'autres joueurs, pas des mesures faites ici.

## Démarrage rapide (autre PC, autre personne ou autre agent)

Prérequis : Windows 11, un GPU NVIDIA RTX récent, 32 Go de RAM au minimum (64 conseillés), Rust (version
épinglée dans `rust-toolchain.toml`), les Visual Studio Build Tools (C++), Git, et **sa propre copie** du
jeu (version Xbox Series 1.0.2.1 : le dossier qui contient `game_scarlett_master.exe`).

```powershell
# 1. Compiler, depuis ce dossier (le lanceur cherche target\release\victory.exe ici)
cargo build --release --locked -p victory

# 2. Données, caches, journaux et sauvegardes hors du dépôt
$env:VICTORY_HOME = 'D:\Open Vice\home'
$env:VICTORY_GAME_DIR = 'D:\MaCopie\GTA6.Xbox.v1.0.2.1'
target\release\victory.exe config                  # vérifie les chemins

# 3. Facultatif : DLSS et génération d'images (fichiers officiels de NVIDIA, signatures vérifiées, ~70 Mo)
target\release\victory.exe get-dlss
target\release\victory.exe upscaler-check --device # dit si DLSS et la génération d'images marchent ici

# 4. Premier lancement : préchargement des shaders (~8 min), puis le jeu s'ouvre
.\scripts\play-openvice-vitesse.ps1 -Exe "$env:VICTORY_GAME_DIR\game_scarlett_master.exe" -Dlss performance -Preload -NoPreloadWindow
```

Ensuite, même commande sans `-Preload` (une minute jusqu'au jeu). Profil visuel : `play-openvice.ps1`.
Pour reprendre une partie, copier un dossier `saves` existant dans `$env:VICTORY_HOME\data\7952987A\saves`.
Sur un écran 16:10, garder `VICTORY_NATIVE_SIZE=2560x1440` (posé par le profil vitesse).

## Mesures sur la machine de référence

RTX 4080 Laptop 12 Go, i9-12900HX, 64 Go, Windows 11, mode **silencieux** de MSI Center, sauvegarde du
prologue (2026-11-30). Médiane des mesures de 5 s en jeu.

| Essai | Réglages | Médiane | Préparation (CPU) | GPU |
|---|---|---|---|---|
| A | `play-openvice.ps1`, upscaling du jeu, scène 1080p vers 1440p | 3,7 fps | 166 ms par image | 8,5 ms |
| B | `play-openvice-vitesse.ps1`, DLSS Performance | 3,5 fps | 183 ms par image | 7,8 ms |

- La frame est limitée par **un seul thread**, celui qui prépare les soumissions : en mode silencieux le
  processeur reste vers 2,2 GHz (fréquence de base), un cœur à ~90 %, le GPU à ~6 %.
- Dans ce thread : rafraîchissements des copies 30 à 44 ms par image (5 800 à 8 000, dont 85 % ne copient
  rien), copies 14-15 ms, copies dans la mémoire de la carte 11-15 ms, interrogation du suivi d'écritures
  8-10 ms. Les accélérations existantes (`WIDE_REFRESH`, `REFRESH_FRONT`, `REFRESH_AHEAD`) sont déjà actives.
- Trois sessions, aucune perte de GPU, aucun plantage. Avec DLSS sans génération d'images, Streamline signale
  une fois que `presentCommon()` n'est pas appelé (sans effet visible constaté).

## État (honnête)

- Vérifié : le crate `victory-gpu` et ses tests compilent (`cargo check`) ; le test unitaire du correctif
  d'arbres passe ; les avertissements du compilateur (2 dans `victory-shader`, 18 dans `victory-gpu`) sont
  **identiques à ceux de la base** : les fusions n'en ajoutent aucun.
- Pas encore fait : compilation release du programme complet, `clippy -D warnings` sur l'ensemble du
  workspace, `cargo test --workspace`.
- **Rien n'a été lancé dans le jeu** : les correctifs d'arbres et de visages reposent sur l'analyse de
  leurs auteurs et doivent être confirmés à l'écran.
- Ray tracing : **désactivé** (aucune source n'en a une version qui éclaire). Les ombres noires et les
  intérieurs sombres viennent de là.
- Visages : `VICTORY_TEXTURE_NO_WAIT=0` est rapporté par d'autres utilisateurs comme correctif des
  visages manquants ; à valider ici.
