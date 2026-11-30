# Open Vice : instructions pour Claude

@OPENVICE.md

Lis aussi `AGENTS.md` (règles et carte du code de la base, VIctory-NVIDIA) avant de modifier quoi que ce
soit.

## Règles absolues

- **Aucune donnée du jeu dans le dépôt** : ni shaders (désassemblage compris), ni code du jeu désassemblé ou
  décompilé, ni textures, audio, captures, ni journaux qui les citent, ni listes de hashs de shaders. Ces
  sorties restent dans le dossier de données de l'utilisateur (`VICTORY_HOME`) ou dans un dossier de travail
  hors du dépôt.
- Aucune clé, aucun déchiffrement, aucun contournement de protection. Rien en ligne côté jeu.
- **Ne lance jamais le jeu sans l'accord explicite de l'utilisateur** : une perte du pilote graphique (écran
  noir un instant) est possible. Compiler et lancer les tests sans GPU ne demande pas d'accord.
- Toute reprise d'un autre fork nomme sa source et son auteur (`git cherry-pick -x`, ou mention dans le
  message de commit).

## Pour lancer le jeu chez un nouvel utilisateur

Suis la section « Démarrage rapide » de `OPENVICE.md`. Demande à l'utilisateur le chemin de **sa** copie du
jeu, et un dossier de données hors du dépôt pour `VICTORY_HOME`. Le premier lancement se fait avec
`-Preload`.

## Mesurer, et la prochaine étape

`scripts/measure-openvice.ps1` fait un essai sans personne au clavier (touches simulées, surveillant qui ferme
le jeu) et écrit les médianes dans `VICTORY_HOME\measures` ; `-AnalyzeOnly <journal>` les calcule pour une
session déjà faite. La prochaine étape du projet est l'essai décrit dans la section « Prochain essai »
d'`OPENVICE.md` (`STORE_BESIDE` et `COPY_BESIDE` contre la référence). Demande l'accord de l'utilisateur avant
de le lancer, puisqu'il ouvre le jeu.

## Avant de valider un changement

```powershell
cargo check -p victory-gpu --tests --locked
cargo build --release --locked -p victory
```

Une mesure dans le jeu se lit dans le journal `VICTORY_HOME\logs\victory-nvidia-*.log` : les lignes
`... fps, ... ms/frame (... preparing ...)` toutes les 5 s, et `preparing per frame, the submitting thread`
pour le détail du processeur.
