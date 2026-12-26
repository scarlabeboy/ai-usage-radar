# Changelog

Each version's section becomes the notes of its GitHub release (`macos-v…`) and of the update
feed, which the app shows before installing an update (the "macOS release" workflow, which stops
when the version has no section). A section starts with `## X.Y.Z`, the version in `Config/version`, and holds one
`#### English` block (New, Improvements, Fixes, Removed) and one `#### Français` block
(Nouveautés, Améliorations, Corrections, Retiré), written in Markdown, with no `## ` line and no
`]]>` inside; the app shows the block of its language. The history before the first version is in `CHANGELOG-PRERELEASE.md`.

## 0.10.1

#### English

### Fixes
- If a Claude Code quota refresh fails, the last successful reading stays visible for up to five minutes after it was taken. After that, the app hides the old quota, projections and subscription price. The Subscription card shows “plan not read”, and usage history and spend remain visible.
- The “Claude Code quota not read” message now explains that an inactive Claude subscription can also make the quota unavailable.

#### Français

### Corrections
- Si la lecture du quota Claude Code échoue, le dernier relevé reste visible jusqu’à cinq minutes après sa collecte. Passé ce délai, l’app masque l’ancien quota, les projections et le prix de l’abonnement. La carte Abonnement affiche « forfait non lu », et l’historique d’utilisation et les dépenses restent visibles.
- Le message « Quota Claude Code non lu » précise désormais que le quota peut aussi être indisponible si l’abonnement Claude n’est plus actif.

## 0.10.0

#### English

### New
- Settings in the six tabs of the Windows app: General, Sources, Accounts, Devices, Updates and About. Each section is a card that folds, and stays folded at the next launch.
- Other devices: a Mac running AI Usage Radar can be added, apart from a Windows PC and a Hermes server, each kind with its own icon. A device saved under the wrong kind shows nothing and must be added again under its own.
- Updates as in the Windows app: the app checks 20 seconds after launch, then every 6 hours. Settings › Updates says when it last checked and when it checks next, a new version shows as "Version X available · See" at the bottom of the window, and a Version history card shows each version's notes in the app's language.
- A "Built-in prices" tag at the bottom of the window when the current model prices could not be downloaded.

### Improvements
- The CLI of each release carries the model prices of its release day, used offline and when they cannot be downloaded.
- Downloaded model prices are kept for the next launch, offline mode included.
- The devices in the side bar are aligned cards, as in the Windows app, and this Mac has the laptop icon.
- Claude's model limits (Fable) say their reset, the age of their reading and the end of their cycle, with the Windows colours.

### Fixes
- Codex Free: the Codex page no longer shows the 5-hour session left from a Plus subscription, and the menu bar window says "Free" with no monthly price.
- A Claude weekly limit reset before its day keeps the week before it in the charts.
- Another device's copy is flagged as in the Windows app, a Hermes server's on its own pages only.
- This Mac's name is saved as it is typed, and a name refused keeps the one before.

#### Français

### Nouveautés
- Réglages dans les six onglets de l'app Windows : Général, Sources, Comptes, Appareils, Mises à jour et À propos. Chaque section est une carte repliable, qui reste repliée au lancement suivant.
- Autres appareils : un Mac avec AI Usage Radar peut être ajouté, à part d'un PC Windows et d'un serveur Hermes, chaque type avec son icône. Un appareil enregistré sous le mauvais type n'affiche rien et doit être ajouté de nouveau sous le sien.
- Mises à jour comme dans l'app Windows : l'app vérifie 20 secondes après son lancement, puis toutes les 6 heures. Réglages › Mises à jour indique la dernière et la prochaine vérification, une nouvelle version s'affiche en « Version X disponible · Voir » en bas de la fenêtre, et une carte Historique des versions montre les notes de chaque version dans la langue de l'app.
- Une étiquette « Tarifs intégrés » en bas de la fenêtre quand les tarifs actuels des modèles n'ont pas pu être téléchargés.

### Améliorations
- Le CLI de chaque version embarque les tarifs des modèles du jour de sa publication, utilisés hors ligne et quand ils ne peuvent pas être téléchargés.
- Les tarifs téléchargés sont gardés pour le lancement suivant, mode hors ligne compris.
- Les appareils de la barre latérale sont des cartes alignées, comme dans l'app Windows, et ce Mac a l'icône d'ordinateur portable.
- Les limites par modèle de Claude (Fable) indiquent leur reset, l'âge de leur relevé et la fin de leur cycle, avec les couleurs de Windows.

### Corrections
- Codex gratuit : la page Codex n'affiche plus la session de 5 heures restée d'un abonnement Plus, et la fenêtre de la barre des menus indique « Free » sans prix mensuel.
- Une limite hebdomadaire de Claude remise à zéro avant son jour garde la semaine d'avant dans les graphiques.
- La copie d'un autre appareil est signalée comme dans l'app Windows, celle d'un serveur Hermes sur ses propres pages seulement.
- Le nom de ce Mac est enregistré pendant la saisie, et un nom refusé garde le précédent.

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
