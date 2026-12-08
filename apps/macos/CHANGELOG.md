# Changelog

Each version's section becomes the notes of its GitHub release (`macos-v…`) and of the update
feed, which the app shows before installing an update (`release.sh`, which stops when the version
has no section). A section starts with `## X.Y.Z`, the version in `Config/version`, and holds one
`#### English` block (New, Improvements, Fixes, Removed) and one `#### Français` block
(Nouveautés, Améliorations, Corrections, Retiré), written in Markdown, with no `## ` line and no
`]]>` inside; the app shows the block of its language. The history before the first version is in `CHANGELOG-PRERELEASE.md`.

## 0.9.0

#### English

### New
- First release of AI Usage Radar for macOS, adapted from Melvynx's Agent Burn for macOS: a native app for macOS 14 or newer on Apple Silicon, with the pages, cards, charts and colours of the Windows app.
- Usage and cost of Claude Code, Codex, Cursor and the other harnesses the CLI reads on this Mac: an Overview, a page per harness, the models table with each model's pricing, the spend chart and the token breakdown, for the period you choose.
- Claude Code and Codex quotas: the session and weekly gauges (monthly for Codex Free), their forecast, past cycles and daily use charts, and a warning before a sign-in ends. A background agent can keep collecting them every minute after the app quits: Settings › Background, off by default.
- Other devices, as in the Windows app 0.10.0: the usage and cost of a Windows PC running AI Usage Radar, or of a Hermes server, from copies of their files put in a folder. This Mac keeps its own figures in the Windows app's format.
- The menu bar shows the quota you choose, and its popover has an Overview and a tab per harness. The app can live in the menu bar only and open at login.
- English and French, a System, Dark or Light theme, and the six colour themes of the Windows app.
- Offline mode: only the files on this Mac are read; no quota reading and no update check.
- Updates: the app checks this repository's releases and installs a new version itself once its signature is checked (Settings › Updates).
- To install it, unzip AI-Usage-Radar-macOS.zip and move AI Usage Radar.app to Applications. The app is not notarized by Apple: at its first launch, open System Settings › Privacy & Security and click Open Anyway.

#### Français

### Nouveautés
- Première version d'AI Usage Radar pour macOS, adaptée de l'app macOS d'Agent Burn de Melvynx : une app native pour macOS 14 ou plus récent sur Apple Silicon, avec les pages, les cartes, les graphiques et les couleurs de l'app Windows.
- Usage et coût de Claude Code, Codex, Cursor et des autres harness que le CLI lit sur ce Mac : une Vue d'ensemble, une page par harness, le tableau des modèles avec le tarif de chacun, le graphique des dépenses et la répartition des tokens, sur la période choisie.
- Quotas de Claude Code et Codex : les jauges de session et hebdomadaire (mensuelle pour Codex gratuit), leur prévision, les cycles passés et les graphiques d'utilisation quotidienne, et une alerte avant la fin d'une connexion. Un agent en arrière-plan peut continuer à les relever chaque minute après la fermeture de l'app : Réglages › Arrière-plan, désactivé par défaut.
- Autres appareils, comme dans l'app Windows 0.10.0 : l'usage et le coût d'un PC Windows avec AI Usage Radar, ou d'un serveur Hermes, à partir de copies de leurs fichiers déposées dans un dossier. Ce Mac garde ses propres chiffres au format de l'app Windows.
- La barre des menus affiche le quota de votre choix, et sa fenêtre a une Vue d'ensemble et un onglet par harness. L'app peut rester dans la barre des menus seulement et s'ouvrir à la connexion.
- Français et anglais, un thème Système, Sombre ou Clair, et les six thèmes de couleur de l'app Windows.
- Mode hors ligne : seuls les fichiers de ce Mac sont lus ; ni lecture des quotas ni recherche de mise à jour.
- Mises à jour : l'app consulte les versions publiées de ce dépôt et installe elle-même une nouvelle version une fois sa signature vérifiée (Réglages › Mises à jour).
- Pour l'installer, décompressez AI-Usage-Radar-macOS.zip et placez AI Usage Radar.app dans Applications. L'app n'est pas notarisée par Apple : à son premier lancement, ouvrez Réglages Système › Confidentialité et sécurité et cliquez sur Ouvrir quand même.
