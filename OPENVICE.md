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

`scripts/play-openvice.ps1` (profil visuel) : le lanceur de la base (`play-foxhound.ps1`) avec
`VICTORY_TEXTURE_NO_WAIT=0`, `VICTORY_CARD_STEPS=1`, `VICTORY_TREE_FIX=1` (rapports d'autres joueurs) et
`VICTORY_D3D12_BACKGROUND=0` (mesuré ici, essai D).

`scripts/play-openvice-vitesse.ps1` (profil vitesse) : la meilleure configuration mesurée (essai D) :
`VICTORY_D3D12_BACKGROUND=0`, `VICTORY_STORE_BESIDE=1`, `VICTORY_COPY_BESIDE=1`, `VICTORY_WRITE_SITES` (une liste
apprise par chaque joueur dans `VICTORY_HOME\write-sites.txt`, jamais dans le dépôt), avec les réglages de
vitesse de la base. Chaque réglage est justifié dans l'en-tête du script.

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

| Essai | Réglages | Médiane | ms par image | Préparation (CPU) |
|---|---|---|---|---|
| A | `play-openvice.ps1`, build release, upscaling du jeu 1080p vers 1440p | 3,7 fps | 265 | 166 ms |
| B | `play-openvice-vitesse.ps1`, build release, DLSS Performance | 4,9 fps | 204 | 158 ms |
| C | profil vitesse, build diagnostics, DLSS Performance, essai automatique | 5,2 fps | 193 | 142 ms |
| D | comme C, plus `VICTORY_D3D12_BACKGROUND=0`, `STORE_BESIDE`, `COPY_BESIDE`, `WRITE_SITES` | **6,6 fps** | 151 | 115 ms |

Médianes de sessions entières (A : 138 mesures de 5 s dans le monde, B : 44, C : 36, D : 41), calculées par
`scripts/measure-openvice.ps1 -AnalyzeOnly`. Les scènes ne sont pas identiques : ordres de grandeur.

Ce qui a fait le gain de D : `STORE_BESIDE` et `COPY_BESIDE` seuls divisaient par deux l'attente des gardes
(136 à 68 ms) sans changer la fluidité (4,8 fps) ; avec `WRITE_SITES` en plus, 5,5 fps. C'est
`VICTORY_D3D12_BACKGROUND=0` qui a apporté l'essentiel : la chronologie (`VICTORY_TIMELINE`) montrait quatre
threads « D3D Background Thread » du pilote, qui recompilaient les shaders, occupés environ 61 % d'un cœur
chacun, sur un processeur bridé par le mode silencieux.

- La frame est limitée par **un seul thread**, celui qui prépare les soumissions : en mode silencieux le
  processeur reste vers 2,2 GHz (fréquence de base), un cœur à ~90 %, le GPU à ~6 %.
- Les accélérations existantes des rafraîchissements (`WIDE_REFRESH`, `REFRESH_FRONT`, `REFRESH_AHEAD`) sont
  déjà actives par défaut.
- Quatre sessions (dont une automatique), aucune perte de GPU, aucun plantage. Avec DLSS sans génération
  d'images, Streamline signale une fois que `presentCommon()` n'est pas appelé (sans effet visible constaté).

### Diagnostic : où part le temps (essai C, `VICTORY_REFRESH_KINDS=1`)

Par image, tous threads, médianes :

- Rafraîchissements des copies par type de mémoire du jeu : *write-combined* (mémoire d'envoi) 12,7 Mo en
  15 ms ; **autre** : 207 rafraîchissements, 163 qui copient 21 Mo, en **202 ms**.
- Dans ces 202 ms, copier les octets est petit (copies simples 22 ms ; lecture et comparaison des copies sur
  la carte sous 0,1 ms). Le reste est la question « qu'est-ce que le jeu a écrit ? » (`crate::watch::writes`).
- Suivi d'écritures : 219 demandes au noyau (`GetWriteWatch`) sur 1,3 Go en 7,5 ms seulement ; **123 ms
  d'attente du verrou des gardes** et **49 ms de changements de protection** (environ 360 blocs remis en
  lecture seule par image).
- Conclusion : le coût principal est le cycle des gardes (le jeu écrit dans un bloc gardé, faute, ouverture,
  copie, nouvelle protection), pas la copie des octets ni les appels `GetWriteWatch`.

## Prochain essai (à faire, par n'importe qui)

Deux réglages de la base visent exactement ce cycle et sont désactivés par défaut : `VICTORY_STORE_BESIDE=1`
(une écriture du jeu qui fait faute est faite à côté de la garde : le bloc reste en lecture seule) et
`VICTORY_COPY_BESIDE=1` (de même pour les `memcpy` et `memset` du jeu). Ils faisaient partie de la recette
mesurée à 32 fps sur une RTX 4080 de bureau (fxceless/victory-fork#1268).

```powershell
$env:VICTORY_HOME = 'D:\Open Vice\home'     # avec une sauvegarde dans data\7952987A\saves
$exe = 'D:\MaCopie\GTA6.Xbox.v1.0.2.1\game_scarlett_master.exe'
.\scripts\measure-openvice.ps1 -Exe $exe -Label reference
.\scripts\measure-openvice.ps1 -Exe $exe -Label beside -More 'VICTORY_STORE_BESIDE=1,VICTORY_COPY_BESIDE=1'
```

Chaque essai dure 6 à 15 minutes, sans personne au clavier : touches simulées, fermeture automatique (après
3 minutes dans le monde, ou à la moindre perte du GPU). Il lance le jeu : seulement avec l'accord du
propriétaire du PC. Garder le même mode d'alimentation pour les deux essais. Comparer les deux résumés
(`VICTORY_HOME\measures`) : fps, préparation, attente des gardes, changements de protection ; les rapporter
(des chiffres seulement) dans une issue, avec le GPU, le processeur et le mode d'alimentation.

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
